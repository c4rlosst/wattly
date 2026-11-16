import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'calc.dart';
import 'currencies.dart';
import 'models.dart';

/// How the app picks light or dark. Light is the default on every device,
/// including computers set to dark mode; [system] follows the device instead.
enum Appearance { light, dark, system }

/// All app state, persisted on-device only (no accounts, no server).
class WattlyStore extends ChangeNotifier {
  WattlyStore(this._prefs) {
    _load();
  }

  /// An empty store used to check a backup without touching the real one.
  WattlyStore._probe() : _prefs = null;

  static const _key = 'wattly_v1';
  static int _idCounter = 0;

  final SharedPreferences? _prefs;

  double ratePerKwh = 0;
  String currency = '\$';
  String currencyCode = 'USD';
  int monthlyResetDay = 1;
  final List<Appliance> appliances = [];
  final List<UsageEntry> entries = [];

  /// Meter readings, oldest first.
  final List<MeterReading> readings = [];

  final ValueNotifier<Appearance> _appearance = ValueNotifier(Appearance.light);

  /// Changes only when the student picks Light, Dark or Auto, so the app's
  /// theme isn't rebuilt every time something else changes.
  ValueListenable<Appearance> get appearanceListenable => _appearance;
  Appearance get appearance => _appearance.value;

  /// Bumped on every change, so screens can reuse work between rebuilds.
  int revision = 0;

  bool _unsaved = false;

  static int _byTime(MeterReading a, MeterReading b) =>
      a.time.compareTo(b.time);

  void _load() {
    final raw = _prefs?.getString(_key);
    if (raw == null) return;
    try {
      _apply(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      // Corrupt data: start fresh rather than crash on launch.
      _clear();
    }
  }

  void _clear() {
    ratePerKwh = 0;
    monthlyResetDay = 1;
    currency = '\$';
    currencyCode = 'USD';
    _appearance.value = Appearance.light;
    appliances.clear();
    entries.clear();
    readings.clear();
  }

  /// Fills the store from saved or backed-up data. Throws if it is malformed,
  /// leaving the store half-filled: callers clear or roll back.
  void _apply(Map<String, dynamic> data) {
    ratePerKwh = (data['rate'] as num?)?.toDouble() ?? 0;
    final resetDay = data['monthlyResetDay'];
    monthlyResetDay = resetDay is int && resetDay >= 1 && resetDay <= 31
        ? resetDay
        : 1;
    currency = data['currency'] as String? ?? currency;
    // Data saved before the picker existed has only a symbol.
    currencyCode =
        data['currencyCode'] as String? ??
        currencyBySymbol(currency)?.code ??
        customCurrencyCode;
    _appearance.value =
        Appearance.values.asNameMap()[data['appearance']] ?? Appearance.light;
    appliances.addAll(
      (data['appliances'] as List? ?? []).map(
        (e) => Appliance.fromJson(e as Map<String, dynamic>),
      ),
    );
    entries.addAll(
      (data['entries'] as List? ?? []).map(
        (e) => UsageEntry.fromJson(e as Map<String, dynamic>),
      ),
    );
    readings
      ..addAll(
        (data['readings'] as List? ?? []).map(
          (e) => MeterReading.fromJson(e as Map<String, dynamic>),
        ),
      )
      ..sort(_byTime);
  }

  Map<String, dynamic> _toMap() => {
    'rate': ratePerKwh,
    'monthlyResetDay': monthlyResetDay,
    'currency': currency,
    'currencyCode': currencyCode,
    'appearance': appearance.name,
    'appliances': appliances.map((e) => e.toJson()).toList(),
    'entries': entries.map((e) => e.toJson()).toList(),
    'readings': readings.map((e) => e.toJson()).toList(),
  };

  void _persist() {
    _unsaved = false;
    _prefs?.setString(_key, jsonEncode(_toMap()));
  }

  /// Everything the app keeps, as text for a backup file.
  String exportJson() => const JsonEncoder.withIndent('  ').convert({
    'app': 'wattly',
    'version': 1,
    'exportedAt': DateTime.now().toIso8601String(),
    ..._toMap(),
  });

  /// What a backup file holds, or null if it isn't a Wattly backup. Changes
  /// nothing.
  ({int devices, int logs, int readings})? inspectBackup(String raw) {
    final probe = WattlyStore._probe();
    try {
      final data = jsonDecode(raw);
      if (data is! Map<String, dynamic>) return null;
      if (data['app'] != null && data['app'] != 'wattly') return null;
      if (data['entries'] is! List &&
          data['readings'] is! List &&
          data['appliances'] is! List) {
        return null;
      }
      probe._apply(data);
      return (
        devices: probe.appliances.length,
        logs: probe.entries.length,
        readings: probe.readings.length,
      );
    } catch (_) {
      return null;
    } finally {
      probe._appearance.dispose();
    }
  }

  /// Replaces everything with the contents of a backup. Returns false, and
  /// changes nothing, if the file isn't a usable backup.
  bool restoreFromJson(String raw) {
    if (inspectBackup(raw) == null) return false;
    _clear();
    _apply(jsonDecode(raw) as Map<String, dynamic>);
    _unsaved = false;
    _commit();
    return true;
  }

  /// Saves right away and tells the screens. Used for everything except typing
  /// the price: those changes are one-off taps, so saving at once is cheap.
  void _commit() {
    revision++;
    _persist();
    notifyListeners();
  }

  /// Writes a typed-but-unsaved value. Called when the price field is left and
  /// when the app goes to the background.
  void flush() {
    if (_unsaved) _persist();
  }

  /// Makes screens recompute date-based figures, e.g. after the phone wakes up
  /// on a new day. Nothing is saved.
  void refresh() {
    revision++;
    notifyListeners();
  }

  @override
  void dispose() {
    flush();
    _appearance.dispose();
    super.dispose();
  }

  /// Unique within and across sessions, even for entries made in the same
  /// millisecond (the web clock only ticks in milliseconds).
  static String _newId() =>
      '${DateTime.now().microsecondsSinceEpoch.toRadixString(36)}-'
      '${(_idCounter++).toRadixString(36)}';

  /// Called on every keystroke while the price is typed, so it is cheap: it
  /// doesn't write anything ([flush], or the next saved change, does). With
  /// [notify] false the screens aren't told at all; they notice the new
  /// [revision] the next time they are shown. The Settings screen uses that,
  /// because nothing on it changes when the price does.
  void setRate(double value, {bool notify = true}) {
    if (value == ratePerKwh) return;
    ratePerKwh = value;
    revision++;
    _unsaved = true;
    if (notify) notifyListeners();
  }

  void setAppearance(Appearance value) {
    if (value == appearance) return;
    _appearance.value = value;
    _commit();
  }

  void setMonthlyResetDay(int value) {
    RangeError.checkValueInInterval(value, 1, 31, 'monthlyResetDay');
    if (value == monthlyResetDay) return;
    monthlyResetDay = value;
    _commit();
  }

  /// Picks a listed currency, or a custom [symbol] when [code] is omitted.
  void setCurrency(String symbol, {String code = customCurrencyCode}) {
    currency = symbol;
    currencyCode = code;
    _commit();
  }

  Appliance addAppliance(String name, double watts) {
    final appliance = Appliance(id: _newId(), name: name, watts: watts);
    appliances.add(appliance);
    _commit();
    return appliance;
  }

  void removeAppliance(String id) {
    appliances.removeWhere((a) => a.id == id);
    _commit();
  }

  void addUsage({
    required String label,
    required double watts,
    required double hours,
    required DateTime time,
  }) {
    entries.add(
      UsageEntry(
        id: _newId(),
        time: time,
        label: label,
        watts: watts,
        hours: hours,
        ratePerKwh: ratePerKwh,
      ),
    );
    _commit();
  }

  void removeUsage(String id) {
    entries.removeWhere((e) => e.id == id);
    _commit();
  }

  void addReading(double kwh, DateTime time) {
    readings
      ..add(MeterReading(id: _newId(), time: time, kwh: kwh))
      ..sort(_byTime);
    _commit();
  }

  void removeReading(String id) {
    readings.removeWhere((r) => r.id == id);
    _commit();
  }

  /// Latest meter reading by time, if any.
  MeterReading? get latestReading => readings.isEmpty ? null : readings.last;

  List<Bucket> bucketsFor(Period period, {DateTime? now}) => usageBuckets(
    entries,
    period,
    now ?? DateTime.now(),
    resetDay: monthlyResetDay,
  );

  double estimatedKwhSince(DateTime from) => estimatedKwh(entries, from);
  double estimatedCostSince(DateTime from) => estimatedCost(entries, from);
  double? meteredKwhSince(DateTime from) => meteredKwh(readings, from);
}
