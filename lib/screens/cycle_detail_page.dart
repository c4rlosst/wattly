import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../calc.dart';
import '../cycle_history.dart';
import '../format.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';

/// One billing cycle, week by week.
class CycleDetailPage extends StatelessWidget {
  const CycleDetailPage({super.key, required this.cycle, required this.store});

  final CycleSummary cycle;
  final WattlyStore store;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final now = DateTime.now();
    final weeks = cycle.weeks(store.ratePerKwh);
    final buckets = [
      for (var i = 0; i < weeks.length; i++)
        Bucket(
          'Wk ${i + 1}',
          weeks[i].kwh,
          isCurrent:
              cycle.isCurrent &&
              !now.isBefore(weeks[i].start) &&
              now.isBefore(weeks[i].end),
          hasData: weeks[i].hasData,
          detailLabel: cycleDateRange(weeks[i].start, weeks[i].end),
        ),
    ];
    final total = cycle.kwh;
    final amount = cycle.cost(store.ratePerKwh);
    return Scaffold(
      backgroundColor: p.bg,
      body: CustomScrollView(
        primary: false,
        slivers: [
          largeTitleBar(
            context,
            'Weekly usage',
            leading: CupertinoNavigationBarBackButton(
              color: p.accentText,
              onPressed: () => Navigator.pop(context),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            sliver: SliverList.list(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 0, 4, 12),
                  child: Text(
                    '${cycle.isCurrent ? 'Current cycle' : 'Past cycle'} · '
                    '${cycleDateRange(cycle.start, cycle.end, showYear: true)}',
                    style: TextStyle(fontSize: 14, color: p.secondary),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: p.card,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        total == null ? '— kWh' : formatKwh(total),
                        style: TextStyle(
                          fontSize: 30,
                          fontWeight: FontWeight.w700,
                          color: p.label,
                        ),
                      ),
                      if (amount != null)
                        Text(
                          '≈ ${formatMoney(store.currency, amount)}',
                          style: TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w600,
                            color: p.accentText,
                          ),
                        ),
                      const SizedBox(height: 16),
                      UsageBars(buckets: buckets),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                Group(
                  header: 'By week',
                  footer: cycle.usesMeter
                      ? 'From your meter readings. A rise is counted in the week of the reading that showed it.'
                      : cycle.entries.isNotEmpty
                      ? 'Estimated from your device logs.'
                      : 'Log a device or meter reading to fill this in.',
                  children: [
                    for (var i = 0; i < weeks.length; i++)
                      _WeekRow(
                        key: ValueKey('week-$i'),
                        number: i + 1,
                        week: weeks[i],
                        currency: store.currency,
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _WeekRow extends StatelessWidget {
  const _WeekRow({
    super.key,
    required this.number,
    required this.week,
    required this.currency,
  });

  final int number;
  final CycleWeek week;
  final String currency;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Week $number',
                  style: TextStyle(fontSize: 17, color: p.label),
                ),
                Text(
                  cycleDateRange(week.start, week.end),
                  style: TextStyle(fontSize: 13, color: p.secondary),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                week.hasData ? formatKwh(week.kwh) : '—',
                style: TextStyle(
                  fontSize: 17,
                  color: p.label,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              if (week.cost != null)
                Text(
                  '≈ ${formatMoney(currency, week.cost!)}',
                  style: TextStyle(fontSize: 13, color: p.accentText),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
