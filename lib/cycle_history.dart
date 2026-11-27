import 'calc.dart';
import 'models.dart';

/// A cycle is [start, end): a reading exactly at end closes this cycle and
/// starts the next. We never pull in readings outside those boundaries or
/// interpolate missing readings, which would invent usage across cycles.
class CycleSummary {
  CycleSummary({
    required this.start,
    required this.end,
    required this.isCurrent,
    required this.entries,
    required this.readings,
  });

  final DateTime start;
  final DateTime end;
  final bool isCurrent;
  final List<UsageEntry> entries;
  final List<MeterReading> readings;

  double get estimatedKwh => entries.fold(0.0, (sum, e) => sum + e.kwh);
  double get estimatedCost => entries.fold(0.0, (sum, e) => sum + e.cost);
  bool get meterDecreased {
    for (var i = 1; i < readings.length; i++) {
      if (readings[i].kwh < readings[i - 1].kwh) return true;
    }
    return false;
  }

  double? get meteredKwh => readings.length < 2 || meterDecreased
      ? null
      : readings.last.kwh - readings.first.kwh;

  bool get usesMeter => meteredKwh != null;
  bool get fullMeterCoverage =>
      usesMeter && readings.first.time == start && readings.last.time == end;
  double? get kwh => meteredKwh ?? (entries.isEmpty ? null : estimatedKwh);

  // Old device logs keep their recorded rates. Meter readings do not have
  // historical rates, so their cost is explicitly a current-rate estimate.
  double? cost(double currentRate) => usesMeter
      ? (currentRate > 0 ? meteredKwh! * currentRate : null)
      : (entries.isEmpty ? null : estimatedCost);

  /// Compare only finished, adjacent cycles measured the same way. A partial
  /// meter interval is not comparable to a full cycle or device estimate.
  double? differenceFrom(CycleSummary previous) {
    if (isCurrent ||
        previous.end != start ||
        kwh == null ||
        previous.kwh == null ||
        usesMeter != previous.usesMeter) {
      return null;
    }
    if (usesMeter && (!fullMeterCoverage || !previous.fullMeterCoverage)) {
      return null;
    }
    return kwh! - previous.kwh!;
  }
}

List<CycleSummary> cycleHistory(
  Iterable<UsageEntry> entries,
  Iterable<MeterReading> readings,
  DateTime now, {
  required int resetDay,
}) {
  final current = billingCycleStart(now, resetDay);
  var earliest = current;
  final usageByStart = <DateTime, List<UsageEntry>>{};
  final readingsByStart = <DateTime, List<MeterReading>>{};
  for (final entry in entries) {
    if (entry.time.isAfter(now)) continue;
    final start = billingCycleStart(entry.time, resetDay);
    if (start.isBefore(earliest)) earliest = start;
    usageByStart.putIfAbsent(start, () => []).add(entry);
  }
  final sorted = readings.where((r) => !r.time.isAfter(now)).toList()
    ..sort((a, b) => a.time.compareTo(b.time));
  for (final reading in sorted) {
    final start = billingCycleStart(reading.time, resetDay);
    if (start.isBefore(earliest)) earliest = start;
    readingsByStart.putIfAbsent(start, () => []).add(reading);
  }
  if (usageByStart.isEmpty && readingsByStart.isEmpty) return [];

  final cycles = <CycleSummary>[];
  for (var start = earliest; !start.isAfter(current);) {
    final end = billingCycleEnd(start, resetDay);
    final cycleReadings = [...?readingsByStart[start]];
    // Boundary readings are intentionally shared as adjacent endpoints.
    final next = readingsByStart[end];
    if (next != null && next.first.time == end) cycleReadings.add(next.first);
    cycles.add(
      CycleSummary(
        start: start,
        end: end,
        isCurrent: start == current,
        entries: usageByStart[start] ?? const [],
        readings: cycleReadings,
      ),
    );
    start = end;
  }
  return cycles.reversed.toList();
}

/// The billing cycle before the current one, measured the same way as the
/// Cycles screen (meter readings if it has them, otherwise device logs).
/// Null if there is nothing logged in it.
CycleSummary? previousCycle(
  Iterable<UsageEntry> entries,
  Iterable<MeterReading> readings,
  DateTime now, {
  required int resetDay,
}) {
  final current = billingCycleStart(now, resetDay);
  final start = billingBoundary(current.year, current.month - 1, resetDay);
  // Look from just after the cycle ends, so a reading exactly at its end
  // still closes it, and keep only what could belong to it.
  final cycles = cycleHistory(
    entries.where((e) => !e.time.isBefore(start) && e.time.isBefore(current)),
    readings.where((r) => !r.time.isBefore(start) && !r.time.isAfter(current)),
    current.add(const Duration(seconds: 1)),
    resetDay: resetDay,
  );
  for (final cycle in cycles) {
    if (cycle.start == start) return cycle;
  }
  return null;
}

/// How this period's pace compares with the last cycle's.
class UsageChange {
  const UsageChange({required this.perDayNow, required this.perDayBefore});

  /// Average kWh per day so far this period, and over the whole last cycle.
  final double perDayNow;
  final double perDayBefore;

  /// Positive when usage is up, negative when it is down.
  double get percent => (perDayNow - perDayBefore) / perDayBefore * 100;
}

/// Compares usage so far in a period (a week or a cycle that began at
/// [periodStart]) with the last cycle, per day, so a half-finished week isn't
/// held against a whole month. Null when there is nothing fair to compare:
/// under a day has passed, or the last cycle has no usage to measure against.
UsageChange? usageChange({
  required double kwhSoFar,
  required DateTime periodStart,
  required DateTime now,
  required CycleSummary? previous,
}) {
  final before = previous?.kwh;
  if (previous == null || before == null || before <= 0) return null;
  final elapsedDays = now.difference(periodStart).inMinutes / (24 * 60);
  if (elapsedDays < 1) return null;
  final previousDays = calendarDaysBetween(previous.start, previous.end);
  return UsageChange(
    perDayNow: kwhSoFar / elapsedDays,
    perDayBefore: before / previousDays,
  );
}

/// One week of a cycle, counted from the cycle's first day (the last week may
/// be shorter). [cost] is null when it can't be worked out.
class CycleWeek {
  const CycleWeek({
    required this.start,
    required this.end,
    required this.kwh,
    required this.hasData,
    required this.cost,
  });

  final DateTime start;
  final DateTime end;
  final double kwh;
  final bool hasData;
  final double? cost;
}

extension CycleWeeks on CycleSummary {
  int get weekCount => (calendarDaysBetween(start, end) + 6) ~/ 7;

  int _weekOf(DateTime time) {
    final week = calendarDaysBetween(start, time) ~/ 7;
    // A reading exactly at the end of the cycle belongs to its last week.
    return week.clamp(0, weekCount - 1);
  }

  /// Usage per week. Measured by the meter when the cycle has meter readings
  /// (each rise is counted in the week of the reading that showed it, so
  /// nothing is invented between readings); otherwise estimated from device
  /// logs. Meter usage is priced at [currentRate], like the cycle total.
  List<CycleWeek> weeks(double currentRate) {
    final count = weekCount;
    final sums = List.filled(count, 0.0);
    final costs = List.filled(count, 0.0);
    final logged = List.filled(count, false);
    if (usesMeter) {
      for (var i = 1; i < readings.length; i++) {
        final w = _weekOf(readings[i].time);
        final delta = readings[i].kwh - readings[i - 1].kwh;
        sums[w] += delta;
        costs[w] += delta * currentRate;
        logged[w] = true;
      }
    } else {
      for (final e in entries) {
        final w = _weekOf(e.time);
        sums[w] += e.kwh;
        costs[w] += e.cost;
        logged[w] = true;
      }
    }
    final priced = !usesMeter || currentRate > 0;
    return [
      for (var i = 0; i < count; i++)
        CycleWeek(
          start: DateTime(start.year, start.month, start.day + i * 7),
          end: _weekEnd(i),
          kwh: sums[i],
          hasData: logged[i],
          cost: logged[i] && priced ? costs[i] : null,
        ),
    ];
  }

  DateTime _weekEnd(int i) {
    final next = DateTime(start.year, start.month, start.day + (i + 1) * 7);
    return next.isAfter(end) ? end : next;
  }
}
