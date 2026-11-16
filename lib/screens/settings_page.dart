import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../backup.dart';
import '../currencies.dart';
import '../format.dart';
import '../icons.dart';
import '../logo.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';
import 'currency_picker.dart';

/// A tappable row with an accent icon, like "Add device".
class _ActionRow extends StatelessWidget {
  const _ActionRow({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Tappable(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              Icon(icon, size: 24, color: p.accentText),
              const SizedBox(width: 12),
              Text(label, style: TextStyle(fontSize: 17, color: p.accentText)),
            ],
          ),
        ),
      ),
    );
  }
}

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key, required this.store});

  final WattlyStore store;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  late final TextEditingController _rate;
  final FocusNode _rateFocus = FocusNode();

  @override
  void initState() {
    super.initState();
    final s = widget.store;
    _rate = TextEditingController(
      text: s.ratePerKwh == 0 ? '' : trimNumber(s.ratePerKwh),
    );
    // The price isn't saved on every keystroke; leaving the field saves it.
    _rateFocus.addListener(() {
      if (!_rateFocus.hasFocus) widget.store.flush();
    });
  }

  @override
  void dispose() {
    _rate.dispose();
    _rateFocus.dispose();
    super.dispose();
  }

  Future<void> _tell(String title, String message) => showCupertinoDialog<void>(
    context: context,
    builder: (context) => CupertinoAlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        CupertinoDialogAction(
          isDefaultAction: true,
          onPressed: () => Navigator.pop(context),
          child: const Text('OK'),
        ),
      ],
    ),
  );

  Future<void> _saveBackup() async {
    final now = DateTime.now();
    final name =
        'wattly-backup-${now.year}-${now.month.toString().padLeft(2, '0')}-'
        '${now.day.toString().padLeft(2, '0')}.json';
    final result = await saveBackupFile(name, widget.store.exportJson());
    if (!mounted) return;
    if (result == BackupSave.downloaded) {
      await _tell('Backup saved', 'Look for $name in your Downloads or Files.');
    }
  }

  Future<void> _restoreBackup() async {
    final raw = await pickBackupFile();
    if (raw == null || !mounted) return;
    final found = widget.store.inspectBackup(raw);
    if (found == null) {
      await _tell(
        'Not a Wattly backup',
        'Pick the .json file you saved from Wattly.',
      );
      return;
    }
    final ok = await showCupertinoDialog<bool>(
      context: context,
      builder: (context) => CupertinoAlertDialog(
        title: const Text('Restore this backup?'),
        content: Text(
          '${found.logs} device ${found.logs == 1 ? 'log' : 'logs'}, '
          '${found.readings} meter ${found.readings == 1 ? 'reading' : 'readings'} '
          'and ${found.devices} saved ${found.devices == 1 ? 'device' : 'devices'}. '
          'This replaces what is on this phone now.',
        ),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          CupertinoDialogAction(
            isDestructiveAction: true,
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Restore'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    if (widget.store.restoreFromJson(raw)) {
      _rate.text = widget.store.ratePerKwh == 0
          ? ''
          : trimNumber(widget.store.ratePerKwh);
      await _tell('Restored', 'Your data is back.');
    } else {
      await _tell('Could not restore', 'That file could not be read.');
    }
  }

  Future<void> _addAppliance() async {
    final name = TextEditingController();
    final watts = TextEditingController();
    final result = await showCupertinoDialog<(String, double)>(
      context: context,
      builder: (context) => CupertinoAlertDialog(
        title: const Text('New device'),
        content: Padding(
          padding: const EdgeInsets.only(top: 12),
          child: Column(
            children: [
              CupertinoTextField(
                controller: name,
                autofocus: true,
                placeholder: 'Name (e.g. Laptop)',
                textCapitalization: TextCapitalization.sentences,
              ),
              const SizedBox(height: 8),
              CupertinoTextField(
                controller: watts,
                placeholder: 'Power (watts)',
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
              ),
            ],
          ),
        ),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          CupertinoDialogAction(
            isDefaultAction: true,
            onPressed: () {
              final w = parseNumber(watts.text);
              if (name.text.trim().isEmpty || w == null || w <= 0) return;
              Navigator.pop(context, (name.text.trim(), w));
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    name.dispose();
    watts.dispose();
    if (result != null) widget.store.addAppliance(result.$1, result.$2);
  }

  Future<void> _pickResetDay() async {
    FocusScope.of(context).unfocus();
    var day = widget.store.monthlyResetDay;
    final picked = await showCupertinoModalPopup<int>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, selectDay) {
          final p = Palette.of(ctx);
          return Container(
            color: p.card,
            child: SafeArea(
              top: false,
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(ctx).height * 0.85,
                ),
                child: SingleChildScrollView(
                  primary: false,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          CupertinoButton(
                            onPressed: () => Navigator.pop(ctx),
                            child: Text(
                              'Cancel',
                              style: TextStyle(
                                fontSize: 17,
                                color: p.accentText,
                              ),
                            ),
                          ),
                          Expanded(
                            child: Text(
                              'Reset day',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                decoration: TextDecoration.none,
                                fontSize: 17,
                                color: p.label,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          CupertinoButton(
                            key: const Key('reset-day-save'),
                            onPressed: () => Navigator.pop(ctx, day),
                            child: Text(
                              'Done',
                              style: TextStyle(
                                fontSize: 17,
                                color: p.accentText,
                              ),
                            ),
                          ),
                        ],
                      ),
                      Padding(
                        key: const Key('reset-day-picker'),
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                        child: Column(
                          children: [
                            for (var row = 0; row < 5; row++)
                              Row(
                                children: [
                                  for (var col = 0; col < 7; col++)
                                    Expanded(
                                      child: row * 7 + col + 1 > 31
                                          ? const SizedBox(height: 48)
                                          : Semantics(
                                              key: Key(
                                                'reset-day-${row * 7 + col + 1}',
                                              ),
                                              selected:
                                                  day == row * 7 + col + 1,
                                              label:
                                                  'Reset on the ${ordinalDay(row * 7 + col + 1)}',
                                              child: CupertinoButton(
                                                padding: EdgeInsets.zero,
                                                onPressed: () => selectDay(
                                                  () => day = row * 7 + col + 1,
                                                ),
                                                child: Container(
                                                  width: 38,
                                                  height: 38,
                                                  alignment: Alignment.center,
                                                  decoration: BoxDecoration(
                                                    shape: BoxShape.circle,
                                                    color:
                                                        day == row * 7 + col + 1
                                                        ? p.accent
                                                        : null,
                                                  ),
                                                  child: Text(
                                                    '${row * 7 + col + 1}',
                                                    style: TextStyle(
                                                      fontSize: 17,
                                                      fontWeight:
                                                          day ==
                                                              row * 7 + col + 1
                                                          ? FontWeight.w600
                                                          : FontWeight.w400,
                                                      color:
                                                          day ==
                                                              row * 7 + col + 1
                                                          ? p.onAccent
                                                          : p.label,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ),
                                    ),
                                ],
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
    if (mounted && picked != null) widget.store.setMonthlyResetDay(picked);
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final p = Palette.of(context);

    return CustomScrollView(
      // Each tab scrolls on its own; they must not share the route's controller.
      primary: false,
      slivers: [
        largeTitleBar(context, 'Settings'),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          sliver: SliverList.list(
            children: [
              Group(
                header: 'Electricity rate',
                footer: 'Check your dorm or utility bill. Past entries keep the rate they were logged with.',
                children: [
                  Tappable(
                    key: const Key('currency-row'),
                    onTap: () => showCurrencyPicker(context, store),
                    child: FormRow(
                      label: 'Currency',
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 200),
                            child: Text(
                              currencyByCode(store.currencyCode)?.name ??
                                  'Custom (${store.currency})',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 17,
                                color: p.secondary,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          ChevronIcon(
                            size: 14,
                            color: p.secondary.withValues(alpha: 0.6),
                          ),
                        ],
                      ),
                    ),
                  ),
                  FormRow(
                    label: 'Price per kWh',
                    onTap: _rateFocus.requestFocus,
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          store.currency,
                          style: TextStyle(fontSize: 17, color: p.secondary),
                        ),
                        const SizedBox(width: 4),
                        NumberField(
                          key: const Key('rate'),
                          width: 80,
                          focusNode: _rateFocus,
                          controller: _rate,
                          hint: '0.00',
                          // Nothing on this screen depends on the price, so don't
                          // rebuild it on every keystroke; other tabs catch up
                          // when they are shown.
                          onChanged: (v) =>
                              store.setRate(parseNumber(v) ?? 0, notify: false),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              Group(
                header: 'Billing cycle',
                footer:
                    'Monthly totals start at midnight on this day. Shorter '
                    'months use their last day. Your history is kept. For accurate '
                    'meter totals, log a reading on your reset day.',
                children: [
                  Tappable(
                    key: const Key('monthly-reset-row'),
                    onTap: _pickResetDay,
                    child: FormRow(
                      label: 'Monthly reset',
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            ordinalDay(store.monthlyResetDay),
                            style: TextStyle(fontSize: 17, color: p.secondary),
                          ),
                          const SizedBox(width: 6),
                          ChevronIcon(
                            size: 14,
                            color: p.secondary.withValues(alpha: 0.6),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              Group(
                header: 'Appearance',
                footer: 'Light is the default. Auto follows your phone or computer.',
                children: [
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: Segmented<Appearance>(
                      value: store.appearance,
                      options: const {
                        Appearance.light: 'Light',
                        Appearance.dark: 'Dark',
                        Appearance.system: 'Auto',
                      },
                      onChanged: store.setAppearance,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              Group(
                header: 'My devices',
                footer: store.appliances.isEmpty
                    ? 'Save a device’s wattage once, then just pick it when logging.'
                    : 'Swipe left on a device to remove it.',
                children: [
                  for (final a in store.appliances)
                    Dismissible(
                      key: ValueKey(a.id),
                      direction: DismissDirection.endToStart,
                      background: Container(
                        color: CupertinoColors.systemRed,
                        alignment: Alignment.centerRight,
                        padding: const EdgeInsets.only(right: 24),
                        child: const Icon(
                          CupertinoIcons.trash_fill,
                          color: Colors.white,
                        ),
                      ),
                      onDismissed: (_) => store.removeAppliance(a.id),
                      child: ColoredBox(
                        color: p.card,
                        child: FormRow(
                          label: a.name,
                          trailing: Text(
                            '${a.watts.toStringAsFixed(0)} W',
                            style: TextStyle(fontSize: 17, color: p.secondary),
                          ),
                        ),
                      ),
                    ),
                  Tappable(
                    onTap: _addAppliance,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 48),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Row(
                          children: [
                            Icon(
                              CupertinoIcons.plus_circle_fill,
                              size: 24,
                              color: p.accentText,
                            ),
                            const SizedBox(width: 12),
                            Text(
                              'Add device',
                              style: TextStyle(
                                fontSize: 17,
                                color: p.accentText,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              if (backupSupported) ...[
                Group(
                  header: 'Backup',
                  footer: 'Saves a file to your phone (choose Save to Files). If you ever delete the app or clear your browser data, open Wattly and tap Restore.',
                  children: [
                    _ActionRow(
                      key: const Key('save-backup'),
                      icon: CupertinoIcons.arrow_down_doc_fill,
                      label: 'Save a backup',
                      onTap: _saveBackup,
                    ),
                    _ActionRow(
                      key: const Key('restore-backup'),
                      icon: CupertinoIcons.arrow_up_doc_fill,
                      label: 'Restore from a backup',
                      onTap: _restoreBackup,
                    ),
                  ],
                ),
                const SizedBox(height: 24),
              ],
              Group(
                children: [
                  FormRow(
                    label: 'Data stays on this phone',
                    trailing: Icon(
                      CupertinoIcons.checkmark_circle_fill,
                      size: 22,
                      color: p.green,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 32),
              Column(
                children: [
                  const WattlyLogo(size: 64),
                  const SizedBox(height: 12),
                  Text(
                    'Wattly',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w600,
                      color: p.label,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Track your dorm’s electricity use.',
                    style: TextStyle(fontSize: 13, color: p.secondary),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}
