import 'package:flutter/cupertino.dart';

import '../calc.dart';
import '../cycle_history.dart';
import '../format.dart';
import '../store.dart';
import '../theme.dart';
import '../widgets.dart';

class DashboardPage extends StatefulWidget {
  const DashboardPage({super.key, required this.store});

  final WattlyStore store;

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  Period _period = Period.month;

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final p = Palette.of(context);
    final now = DateTime.now();
    final from = periodStart(_period, now, resetDay: store.monthlyResetDay);
    final hasRate = store.ratePerKwh > 0;

    final estimated = store.estimatedKwhSince(from);
    final estimatedCost = store.estimatedCostSince(from);
    final meterBuckets = meterUsageBuckets(
      store.readings,
      _period,
      now,
      resetDay: store.monthlyResetDay,
    );
    final metered = meterBuckets?.fold<double>(0, (sum, b) => sum + b.kwh);

    // Prefer the real meter when it has data; otherwise fall back to estimates.
    final headlineKwh = metered ?? estimated;
    final headlineCost = metered != null
        ? metered * store.ratePerKwh
        : estimatedCost;
    final latest = store.latestReading;
    final change = _period == Period.today
        ? null
        : usageChange(
            kwhSoFar: headlineKwh,
            periodStart: from,
            now: now,
            previous: previousCycle(
              store.entries,
              store.readings,
              now,
              resetDay: store.monthlyResetDay,
            ),
          );

    return CustomScrollView(
      // Each tab scrolls on its own; they must not share the route's controller.
      primary: false,
      slivers: [
        largeTitleBar(
          context,
          'Usage',
          leading: const BrandMark(),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 88),
          sliver: SliverList.list(
            children: [
              Segmented<Period>(
                value: _period,
                options: const {
                  Period.today: 'Today',
                  Period.week: 'Week',
                  Period.month: 'Month',
                },
                onChanged: (v) => setState(() => _period = v),
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
                decoration: BoxDecoration(
                  color: p.card,
                  borderRadius: BorderRadius.circular(22),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      (_period == Period.month && store.monthlyResetDay != 1
                              ? 'This cycle'
                              : _period.label)
                          .toUpperCase(),
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.4,
                        color: p.secondary,
                      ),
                    ),
                    if (_period == Period.month) ...[
                      const SizedBox(height: 4),
                      Text(
                        cycleDateRange(
                          from,
                          billingCycleEnd(from, store.monthlyResetDay),
                        ),
                        key: const Key('cycle-date-range'),
                        style: TextStyle(fontSize: 13, color: p.secondary),
                      ),
                    ],
                    const SizedBox(height: 4),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      children: [
                        Text(
                          formatKwhValue(headlineKwh),
                          style: TextStyle(
                            fontSize: 56,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -1.5,
                            color: p.label,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'kWh',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w600,
                            color: p.secondary,
                          ),
                        ),
                      ],
                    ),
                    Text(
                      hasRate
                          ? '≈ ${formatMoney(store.currency, headlineCost)}'
                          : 'Set your rate in Settings to see cost',
                      style: TextStyle(
                        fontSize: hasRate ? 20 : 15,
                        fontWeight: FontWeight.w600,
                        color: p.accentText,
                      ),
                    ),
                    if (change != null)
                      _ChangeRow(
                        change: change,
                        than: store.monthlyResetDay == 1
                            ? 'last month'
                            : 'last cycle',
                      ),
                    const SizedBox(height: 16),
                    UsageBars(
                      key: ValueKey(_period),
                      buckets:
                          meterBuckets ?? store.bucketsFor(_period, now: now),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: metered != null ? p.green : p.accent,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            metered != null
                                ? 'From meter readings'
                                : 'Estimated from your devices',
                            style: TextStyle(fontSize: 13, color: p.secondary),
                          ),
                        ),
                      ],
                    ),
                    if (meterBuckets != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        'Increases grouped by reading date.',
                        style: TextStyle(fontSize: 12, color: p.secondary),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: _StatTile(
                      title: 'Estimated',
                      value: formatKwhValue(estimated),
                      subtitle: hasRate
                          ? formatMoney(store.currency, estimatedCost)
                          : 'devices × hours',
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _StatTile(
                      title: 'Metered',
                      value: metered == null ? '—' : formatKwhValue(metered),
                      subtitle: metered == null
                          ? 'needs 2 readings'
                          : hasRate
                          ? formatMoney(
                              store.currency,
                              metered * store.ratePerKwh,
                            )
                          : 'from meter',
                    ),
                  ),
                ],
              ),
              if (latest != null) ...[
                const SizedBox(height: 12),
                Group(
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                      child: Row(
                        children: [
                          IconTile(
                            icon: CupertinoIcons.timer_fill,
                            color: p.accent,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Meter',
                                  style: TextStyle(
                                    fontSize: 17,
                                    color: p.label,
                                  ),
                                ),
                                Text(
                                  'Last reading: ${whenLabel(latest.time, DateTime.now())}',
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: p.secondary,
                                  ),
                                ),
                                if (store.readings.length > 1)
                                  Text(
                                    '+${formatKwh(latest.kwh - store.readings[store.readings.length - 2].kwh)} since previous',
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color: p.green,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          Text(
                            formatKwh(latest.kwh),
                            style: TextStyle(fontSize: 17, color: p.secondary),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// "12% higher than last month", with the daily averages behind it.
class _ChangeRow extends StatelessWidget {
  const _ChangeRow({required this.change, required this.than});

  final UsageChange change;
  final String than;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    final percent = change.percent.round();
    final up = percent > 0;
    final color = percent == 0
        ? p.secondary
        : up
        ? CupertinoColors.systemRed
        : p.green;
    return Padding(
      key: const Key('usage-change'),
      padding: const EdgeInsets.only(top: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (percent != 0) ...[
                Icon(
                  up
                      ? CupertinoIcons.arrow_up_right
                      : CupertinoIcons.arrow_down_right,
                  size: 16,
                  color: color,
                ),
                const SizedBox(width: 4),
              ],
              Flexible(
                child: Text(
                  percent == 0
                      ? 'About the same as $than'
                      : '${percent.abs()}% ${up ? 'higher' : 'lower'} than $than',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: color,
                  ),
                ),
              ),
            ],
          ),
          Text(
            'Averaging ${formatKwh(change.perDayNow)}/day, '
            'was ${formatKwh(change.perDayBefore)}/day',
            style: TextStyle(fontSize: 12, color: p.secondary),
          ),
        ],
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.title,
    required this.value,
    required this.subtitle,
  });

  final String title;
  final String value;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final p = Palette.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: p.card,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: TextStyle(fontSize: 13, color: p.secondary)),
          const SizedBox(height: 2),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                value,
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w600,
                  color: p.label,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
              if (value != '—') ...[
                const SizedBox(width: 4),
                Text(
                  'kWh',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: p.secondary,
                  ),
                ),
              ],
            ],
          ),
          Text(subtitle, style: TextStyle(fontSize: 13, color: p.secondary)),
        ],
      ),
    );
  }
}
