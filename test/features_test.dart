import 'package:flutter/cupertino.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wattly/calc.dart';
import 'package:wattly/cycle_history.dart';
import 'package:wattly/main.dart';
import 'package:wattly/models.dart';
import 'package:wattly/store.dart';

MeterReading reading(DateTime time, double kwh) =>
    MeterReading(id: time.toString(), time: time, kwh: kwh);

UsageEntry entry(DateTime time, double kwh) => UsageEntry(
  id: time.toString(),
  time: time,
  label: 'Heater',
  watts: kwh * 1000,
  hours: 1,
  ratePerKwh: 10,
);

void main() {
  group('weekly usage in a cycle', () {
    test('meter rises land in the week of the reading that showed them', () {
      final cycles = cycleHistory(
        [],
        [
          reading(DateTime(2027, 1, 1), 100),
          reading(DateTime(2027, 1, 5), 110),
          reading(DateTime(2027, 1, 12), 130),
          reading(DateTime(2027, 2, 1), 190),
        ],
        DateTime(2027, 3, 1),
        resetDay: 1,
      );
      final january = cycles.last;
      expect(january.weekCount, 5);
      final weeks = january.weeks(2);
      expect(weeks.map((w) => w.kwh), [10, 20, 0, 0, 60]);
      expect(weeks.map((w) => w.hasData), [true, true, false, false, true]);
      expect(weeks[0].cost, 20);
      expect(weeks[2].cost, isNull);
      expect(weeks[4].end, DateTime(2027, 2, 1)); // last week is shorter
      expect(weeks.fold<double>(0, (s, w) => s + w.kwh), january.meteredKwh);
      // No price set: kWh are known, cost is not.
      expect(january.weeks(0)[0].cost, isNull);
    });

    test('device logs are summed per week when there is no meter data', () {
      final cycles = cycleHistory(
        [entry(DateTime(2027, 1, 3), 2), entry(DateTime(2027, 1, 30), 3)],
        [],
        DateTime(2027, 3, 1),
        resetDay: 1,
      );
      final weeks = cycles.last.weeks(0);
      expect(weeks.map((w) => w.kwh), [2, 0, 0, 0, 3]);
      expect(weeks[0].cost, 20); // logged at its own rate, even with no price
    });
  });

  group('change compared with last month', () {
    final entries = [
      for (var day = 1; day <= 31; day++) entry(DateTime(2027, 1, day, 12), 1),
    ];
    final now = DateTime(2027, 2, 11, 10); // a Thursday; the week began Feb 8

    test('finds the previous cycle and its daily pace', () {
      final previous = previousCycle(entries, [], now, resetDay: 1)!;
      expect(previous.start, DateTime(2027, 1, 1));
      expect(previous.kwh, 31);
      final change = usageChange(
        kwhSoFar: 3.5 * 2,
        periodStart: DateTime(2027, 2, 8),
        now: now,
        previous: previous,
      )!;
      expect(change.perDayBefore, 1);
      expect(change.perDayNow, closeTo(7 / (3 + 10 / 24), 1e-9));
      expect(change.percent, closeTo(7 / (3 + 10 / 24) * 100 - 100, 1e-9));
    });

    test('a lower pace is a negative change', () {
      final previous = previousCycle(entries, [], now, resetDay: 1)!;
      final change = usageChange(
        kwhSoFar: 1,
        periodStart: DateTime(2027, 2, 1),
        now: now,
        previous: previous,
      )!;
      expect(change.percent, lessThan(0));
    });

    test('says nothing when there is nothing fair to compare', () {
      final previous = previousCycle(entries, [], now, resetDay: 1);
      // Less than a day into the period.
      expect(
        usageChange(
          kwhSoFar: 5,
          periodStart: DateTime(2027, 2, 11, 2),
          now: now,
          previous: previous,
        ),
        isNull,
      );
      // No last cycle at all, or one with no usage.
      expect(previousCycle([], [], now, resetDay: 1), isNull);
      expect(
        usageChange(
          kwhSoFar: 5,
          periodStart: DateTime(2027, 2, 1),
          now: now,
          previous: null,
        ),
        isNull,
      );
      expect(
        usageChange(
          kwhSoFar: 5,
          periodStart: DateTime(2027, 2, 1),
          now: now,
          previous: previousCycle(
            [entry(DateTime(2027, 1, 5), 0)],
            [],
            now,
            resetDay: 1,
          ),
        ),
        isNull,
      );
    });

    test('meter readings give the previous cycle too', () {
      final previous = previousCycle(
        [],
        [
          reading(DateTime(2027, 1, 1), 100),
          reading(DateTime(2027, 2, 1), 162),
        ],
        now,
        resetDay: 1,
      )!;
      expect(previous.kwh, 62);
    });

    testWidgets('the Usage tab shows it', (tester) async {
      tester.view.physicalSize = const Size(780, 2000);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      SharedPreferences.setMockInitialValues({});
      final store = WattlyStore(await SharedPreferences.getInstance());
      final today = DateTime.now();
      // A cycle that began five days ago (or so), so a day has surely passed.
      final fiveAgo = today.subtract(const Duration(days: 5)).day;
      store.setMonthlyResetDay(fiveAgo > 28 ? 28 : fiveAgo);
      final start = billingCycleStart(today, store.monthlyResetDay);
      final before = billingBoundary(
        start.year,
        start.month - 1,
        store.monthlyResetDay,
      );
      store
        ..addUsage(
          label: 'Heater',
          watts: 30000,
          hours: 1,
          time: before.add(const Duration(days: 1)),
        )
        ..addUsage(
          label: 'Heater',
          watts: 6000,
          hours: 1,
          time: today.subtract(const Duration(hours: 2)),
        );
      await tester.pumpWidget(WattlyApp(store: store));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('usage-change')), findsOneWidget);
      expect(find.textContaining('%'), findsOneWidget);
      expect(find.textContaining('than last'), findsOneWidget);
      // Not on the Today view.
      await tester.tap(find.text('Today'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('usage-change')), findsNothing);
    });
  });

  group('backup', () {
    Future<WattlyStore> store() async {
      SharedPreferences.setMockInitialValues({});
      return WattlyStore(await SharedPreferences.getInstance());
    }

    test('a backup restores everything on a fresh phone', () async {
      final a = await store();
      a
        ..setRate(12.5)
        ..setCurrency('₱', code: 'PHP')
        ..setMonthlyResetDay(15)
        ..setAppearance(Appearance.dark)
        ..addAppliance('Laptop', 65)
        ..addUsage(
          label: 'Laptop',
          watts: 65,
          hours: 8,
          time: DateTime(2027, 1, 2),
        )
        ..addReading(5358.6, DateTime(2027, 1, 3));
      final file = a.exportJson();

      final b = await store();
      expect(b.entries, isEmpty);
      expect(b.inspectBackup(file), (devices: 1, logs: 1, readings: 1));
      expect(b.restoreFromJson(file), isTrue);
      expect(b.ratePerKwh, 12.5);
      expect(b.currency, '₱');
      expect(b.currencyCode, 'PHP');
      expect(b.monthlyResetDay, 15);
      expect(b.appearance, Appearance.dark);
      expect(b.appliances.single.name, 'Laptop');
      expect(b.entries.single.kwh, closeTo(0.52, 1e-9));
      expect(b.readings.single.kwh, 5358.6);
    });

    test('restoring replaces what is there and is saved', () async {
      final a = await store();
      a.addReading(100, DateTime(2027, 1, 1));
      final file = a.exportJson();
      final b = await store();
      b
        ..addReading(999, DateTime(2027, 2, 1))
        ..addAppliance('Fan', 40);
      expect(b.restoreFromJson(file), isTrue);
      expect(b.readings.map((r) => r.kwh), [100]);
      expect(b.appliances, isEmpty);
      // A fresh store built from the same saved prefs sees the restored data.
      final prefs = await SharedPreferences.getInstance();
      expect(WattlyStore(prefs).readings.map((r) => r.kwh), [100]);
    });

    test('files that are not Wattly backups change nothing', () async {
      final s = await store();
      s.addReading(100, DateTime(2027, 1, 1));
      for (final bad in [
        '',
        'not json',
        '[1, 2]',
        '{"hello": "world"}',
        '{"app": "other", "readings": []}',
        '{"app": "wattly", "readings": [{"id": 1}]}',
      ]) {
        expect(s.inspectBackup(bad), isNull, reason: bad);
        expect(s.restoreFromJson(bad), isFalse, reason: bad);
      }
      expect(s.readings.single.kwh, 100);
    });
  });

  testWidgets('the meter field hints at the most recent reading', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(780, 1688);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final store = WattlyStore(await SharedPreferences.getInstance())
      ..addReading(4700, DateTime(2027, 1, 1))
      ..addReading(5358.6, DateTime(2027, 1, 20));
    await tester.pumpWidget(WattlyApp(store: store));
    await tester.tap(find.byKey(const Key('add-usage')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Meter reading'));
    await tester.pumpAndSettle();
    expect(find.text('5358.6'), findsOneWidget);
    expect(find.text('4821.6'), findsNothing);
  });

  testWidgets('tapping a cycle shows its weeks', (tester) async {
    tester.view.physicalSize = const Size(780, 2400);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({});
    final store = WattlyStore(await SharedPreferences.getInstance());
    final now = DateTime.now();
    final first = DateTime(now.year, now.month - 2, 1);
    store
      ..addReading(100, first)
      ..addReading(130, DateTime(first.year, first.month, 9))
      ..addReading(190, DateTime(first.year, first.month + 1, 1));
    await tester.pumpWidget(WattlyApp(store: store));
    await tester.tap(find.text('History'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('cycle-history')));
    await tester.pumpAndSettle();
    final card = find.byKey(ValueKey('cycle-tap-${first.toIso8601String()}'));
    await tester.scrollUntilVisible(
      card,
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.tap(card);
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('week-0')), findsOneWidget);
    expect(find.text('Week 1'), findsOneWidget);
    expect(find.text('Week 2'), findsOneWidget);
    expect(find.text('90.0 kWh'), findsWidgets); // the cycle's total
    await tester.tap(find.byType(CupertinoNavigationBarBackButton));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('week-0')), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
