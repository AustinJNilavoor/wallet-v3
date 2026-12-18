import 'dart:math' as math;

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:intl/intl.dart';
import 'package:wallet/core/boxes.dart';
import 'package:wallet/core/category_icons.dart';
import 'package:wallet/core/source_icons.dart';
import 'package:wallet/data/models/source.dart';
import 'package:wallet/data/models/transaction.dart';
import 'package:wallet/data/models/transaction_type.dart';

enum ReportFilter { today, week, month, custom }

class _Trend {
  final List<DateTime> days;
  final List<FlSpot> spots;
  const _Trend(this.days, this.spots);
}

class _CategoryStat {
  final String name;
  final Color color;
  final int iconIndex;
  double total;
  _CategoryStat(this.name, this.color, this.iconIndex, this.total);
}

class _IncomeStat {
  final String name;
  final Color color;
  final int iconIndex;
  double total;
  _IncomeStat(this.name, this.color, this.iconIndex, this.total);
}

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});

  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  ReportFilter _selectedFilter = ReportFilter.month;
  final format = NumberFormat('##,##,##0.00');
  final compact = NumberFormat.compact();
  int _touchedPie = -1;

  DateTimeRange _customRange = DateTimeRange(
    start: DateTime.now().subtract(const Duration(days: 30)),
    end: DateTime.now(),
  );

  ColorScheme get _scheme => Theme.of(context).colorScheme;

  double _calculateTotalDebt() {
    final sourceBox = Boxes.getSources();
    // Filter for credit cards and sum their absolute balance (since debt is usually negative)
    return sourceBox.values
        .where((source) => source.type == SourceType.creditCard)
        .fold(0.0, (sum, source) => sum + source.balance.abs());
  }

  // ───────────────────────── BUILD ─────────────────────────

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Reports',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        centerTitle: true,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      body: Column(
        children: [
          _buildFilterBar(),
          Expanded(
            child: ValueListenableBuilder<Box<Transaction>>(
              valueListenable: Boxes.getTransactions().listenable(),
              builder: (context, box, _) {
                final transactions = _filterTransactions(box.values.toList());

                if (transactions.isEmpty) return _buildEmptyState();

                return ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
                  children: [
                    _buildSummaryRow(transactions),
                    const SizedBox(height: 16),
                    _buildLineChartCard(transactions),
                    const SizedBox(height: 28),
                    _buildSectionTitle('Category breakdown'),
                    _buildCategoryCard(transactions),
                    const SizedBox(height: 28),
                    _buildSectionTitle('Income sources'),
                    _buildIncomeSourceList(transactions),
                    const SizedBox(height: 28),
                    _buildSectionTitle('Current liabilities'),
                    _buildDebtCard(),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  // ───────────────────────── FILTER (logic unchanged) ─────────────────────────

  List<Transaction> _filterTransactions(List<Transaction> all) {
    final now = DateTime.now();
    DateTime start;
    DateTime end = DateTime(now.year, now.month, now.day, 23, 59, 59);

    switch (_selectedFilter) {
      case ReportFilter.today:
        start = DateTime(
          now.year,
          now.month,
          now.subtract(const Duration(seconds: 1)).day,
        );
        break;
      case ReportFilter.week:
        start = now.subtract(Duration(days: now.weekday));
        break;
      case ReportFilter.month:
        start = DateTime(now.year, now.month, 1);
        break;
      case ReportFilter.custom:
        start = _customRange.start.subtract(const Duration(seconds: 1));
        end = _customRange.end;
        break;
    }

    return all
        .where(
          (tx) =>
              tx.createdDate.isAfter(
                start.subtract(const Duration(seconds: 1)),
              ) &&
              tx.createdDate.isBefore(end.add(const Duration(days: 1))),
        )
        .toList();
  }

  // ───────────────────────── FILTER BAR ─────────────────────────

  String _filterLabel(ReportFilter f) {
    switch (f) {
      case ReportFilter.today:
        return 'Today';
      case ReportFilter.week:
        return 'Week';
      case ReportFilter.month:
        return 'Month';
      case ReportFilter.custom:
        if (_selectedFilter == ReportFilter.custom) {
          final d = DateFormat('d MMM');
          return '${d.format(_customRange.start)} - ${d.format(_customRange.end)}';
        }
        return 'Custom';
    }
  }

  Future<void> _onFilterTap(ReportFilter filter) async {
    if (filter == ReportFilter.custom) {
      final range = await showDateRangePicker(
        context: context,
        firstDate: DateTime(2020),
        lastDate: DateTime.now(),
        initialDateRange: _customRange,
      );
      if (range != null) {
        setState(() {
          _customRange = range;
          _selectedFilter = filter;
        });
      }
    } else {
      setState(() => _selectedFilter = filter);
    }
  }

  Widget _buildFilterBar() {
    final scheme = _scheme;

    return Container(
      margin: const EdgeInsets.fromLTRB(16, 4, 16, 8),
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: ReportFilter.values.map((filter) {
          final isSelected = _selectedFilter == filter;
          return Expanded(
            // Custom gets more room because it can show a date range.
            flex: filter == ReportFilter.custom && isSelected ? 3 : 2,
            child: GestureDetector(
              onTap: () => _onFilterTap(filter),
              behavior: HitTestBehavior.opaque,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOut,
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(
                  color: isSelected ? scheme.primary : Colors.transparent,
                  borderRadius: BorderRadius.circular(14),
                ),
                alignment: Alignment.center,
                child: Text(
                  _filterLabel(filter),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                    color: isSelected
                        ? scheme.onPrimary
                        : scheme.onSurfaceVariant,
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  // ───────────────────────── SUMMARY ─────────────────────────

  Widget _buildSummaryRow(List<Transaction> txs) {
    final spent = txs
        .where(
          (t) => t.type == TransactionType.expense && t.category.isIncluded,
        )
        .fold(0.0, (sum, t) => sum + t.amount);

    final earned = txs
        .where((t) => t.type == TransactionType.income && t.category.isIncluded)
        .fold(0.0, (sum, t) => sum + t.amount);

    return Row(
      children: [
        Expanded(
          child: _statCard(
            label: 'Income',
            amount: earned,
            icon: Icons.south_west_rounded,
            color: Colors.green,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _statCard(
            label: 'Expenses',
            amount: spent,
            icon: Icons.north_east_rounded,
            color: _scheme.error,
          ),
        ),
      ],
    );
  }

  Widget _statCard({
    required String label,
    required double amount,
    required IconData icon,
    required Color color,
  }) {
    final scheme = _scheme;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, size: 16, color: color),
              ),
              const SizedBox(width: 8),
              Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              '₹${format.format(amount)}',
              style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }

  // ───────────────────────── TREND ─────────────────────────

  _Trend _generateTrend(List<Transaction> txs) {
    final expenses = txs
        .where(
          (t) => t.type == TransactionType.expense && t.category.isIncluded,
        )
        .toList();

    if (expenses.isEmpty) {
      return _Trend([DateTime.now()], const [FlSpot(0, 0)]);
    }

    // Group by full date
    final Map<DateTime, double> daily = {};

    for (var tx in expenses) {
      final date = DateTime(
        tx.createdDate.year,
        tx.createdDate.month,
        tx.createdDate.day,
      );

      daily.update(date, (v) => v + tx.amount, ifAbsent: () => tx.amount);
    }

    final sortedDates = daily.keys.toList()..sort();

    // Fill missing days so the line reflects real time gaps
    final start = sortedDates.first;
    final end = sortedDates.last;

    final List<DateTime> allDays = [];
    for (int i = 0; i <= end.difference(start).inDays; i++) {
      allDays.add(DateTime(start.year, start.month, start.day + i));
    }

    final spots = List.generate(allDays.length, (index) {
      return FlSpot(index.toDouble(), daily[allDays[index]] ?? 0);
    });

    return _Trend(allDays, spots);
  }

  Widget _buildLineChartCard(List<Transaction> txs) {
    final scheme = _scheme;
    final trend = _generateTrend(txs);

    final totalSpend = txs
        .where(
          (t) => t.type == TransactionType.expense && t.category.isIncluded,
        )
        .fold(0.0, (sum, item) => sum + item.amount);

    final dayCount = math.max(trend.days.length, 1);
    final avgPerDay = totalSpend / dayCount;

    final peak = trend.spots.map((s) => s.y).fold(0.0, math.max);
    final maxY = peak == 0 ? 100.0 : peak * 1.25;
    final xInterval = math.max(1, (trend.spots.length / 4).ceil()).toDouble();

    return Container(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 14),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Total spending',
                      style: TextStyle(
                        fontSize: 13,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 4),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        '₹${format.format(totalSpend)}',
                        style: const TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: scheme.primary.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  'Avg ₹${compact.format(avgPerDay)}/day',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: scheme.primary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),
          SizedBox(
            height: 200,
            child: LineChart(
              LineChartData(
                minX: 0,
                maxX: math.max(trend.spots.length - 1, 1).toDouble(),
                minY: 0,
                maxY: maxY,
                borderData: FlBorderData(show: false),
                gridData: FlGridData(
                  show: true,
                  drawVerticalLine: false,
                  horizontalInterval: maxY / 4,
                  getDrawingHorizontalLine: (_) => FlLine(
                    color: scheme.outlineVariant.withValues(alpha: 0.5),
                    strokeWidth: 1,
                    dashArray: [4, 4],
                  ),
                ),
                titlesData: FlTitlesData(
                  topTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                  rightTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 42,
                      interval: maxY / 4,
                      getTitlesWidget: (value, meta) {
                        if (value == meta.max) return const SizedBox.shrink();
                        return SideTitleWidget(
                          meta: meta,
                          child: Text(
                            compact.format(value),
                            style: TextStyle(
                              fontSize: 10.5,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      reservedSize: 28,
                      interval: xInterval,
                      getTitlesWidget: (value, meta) {
                        final i = value.toInt();
                        if (value != i.toDouble() ||
                            i < 0 ||
                            i >= trend.days.length) {
                          return const SizedBox.shrink();
                        }
                        return SideTitleWidget(
                          meta: meta,
                          child: Text(
                            DateFormat('d MMM').format(trend.days[i]),
                            style: TextStyle(
                              fontSize: 10.5,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
                lineTouchData: LineTouchData(
                  handleBuiltInTouches: true,
                  getTouchedSpotIndicator: (barData, indexes) {
                    return indexes.map((i) {
                      return TouchedSpotIndicatorData(
                        FlLine(
                          color: scheme.primary.withValues(alpha: 0.4),
                          strokeWidth: 1.5,
                          dashArray: [4, 4],
                        ),
                        FlDotData(
                          show: true,
                          getDotPainter: (spot, percent, bar, index) =>
                              FlDotCirclePainter(
                                radius: 5,
                                color: scheme.surface,
                                strokeWidth: 3,
                                strokeColor: scheme.primary,
                              ),
                        ),
                      );
                    }).toList();
                  },
                  touchTooltipData: LineTouchTooltipData(
                    getTooltipColor: (_) => scheme.inverseSurface,
                    tooltipBorderRadius: BorderRadius.circular(12),
                    getTooltipItems: (touched) {
                      return touched.map((s) {
                        final i = s.x.toInt().clamp(0, trend.days.length - 1);
                        return LineTooltipItem(
                          '${DateFormat('EEE, d MMM').format(trend.days[i])}\n',
                          TextStyle(
                            color: scheme.onInverseSurface.withValues(
                              alpha: 0.7,
                            ),
                            fontSize: 11,
                          ),
                          children: [
                            TextSpan(
                              text: '₹${format.format(s.y)}',
                              style: TextStyle(
                                color: scheme.onInverseSurface,
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        );
                      }).toList();
                    },
                  ),
                ),
                lineBarsData: [
                  LineChartBarData(
                    spots: trend.spots,
                    isCurved: true,
                    curveSmoothness: 0.25,
                    preventCurveOverShooting: true,
                    color: scheme.primary,
                    barWidth: 3.5,
                    isStrokeCapRound: true,
                    dotData: FlDotData(show: trend.spots.length < 3),
                    belowBarData: BarAreaData(
                      show: true,
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          scheme.primary.withValues(alpha: 0.28),
                          scheme.primary.withValues(alpha: 0.0),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ───────────────────────── CATEGORY BREAKDOWN ─────────────────────────

  Widget _buildCategoryCard(List<Transaction> txs) {
    final scheme = _scheme;

    final expenseTxs = txs
        .where(
          (t) => t.type == TransactionType.expense && t.category.isIncluded,
        )
        .toList();

    final Map<String, _CategoryStat> map = {};

    for (var tx in expenseTxs) {
      final stat = map.putIfAbsent(
        tx.category.name,
        () => _CategoryStat(
          tx.category.name,
          Color(tx.category.colorValue ?? Colors.blue.toARGB32()),
          tx.category.iconIndex,
          0,
        ),
      );
      stat.total += tx.amount;
    }

    final stats = map.values.toList()
      ..sort((a, b) => b.total.compareTo(a.total));
    final total = stats.fold(0.0, (sum, s) => sum + s.total);

    if (stats.isEmpty) {
      return _messageCard('No expenses in this period');
    }

    final touched = _touchedPie >= 0 && _touchedPie < stats.length
        ? stats[_touchedPie]
        : null;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: _cardDecoration(),
      child: Column(
        children: [
          SizedBox(
            height: 190,
            child: Stack(
              alignment: Alignment.center,
              children: [
                PieChart(
                  PieChartData(
                    sectionsSpace: 3,
                    centerSpaceRadius: 64,
                    pieTouchData: PieTouchData(
                      touchCallback: (event, response) {
                        final idx =
                            response?.touchedSection?.touchedSectionIndex ?? -1;
                        final next = event.isInterestedForInteractions
                            ? idx
                            : -1;
                        if (next != _touchedPie) {
                          setState(() => _touchedPie = next);
                        }
                      },
                    ),
                    sections: [
                      for (int i = 0; i < stats.length; i++)
                        PieChartSectionData(
                          value: stats[i].total,
                          color: stats[i].color,
                          radius: i == _touchedPie ? 30 : 24,
                          showTitle: false,
                        ),
                    ],
                  ),
                ),
                SizedBox(
                  width: 110,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        touched?.name ?? 'Total',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 2),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          '₹${compact.format(touched?.total ?? total)}',
                          style: const TextStyle(
                            fontSize: 22,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      if (touched != null && total > 0)
                        Text(
                          '${(touched.total / total * 100).toStringAsFixed(1)}%',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: touched.color,
                          ),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          for (int i = 0; i < stats.length; i++) ...[
            _categoryRow(stats[i], total),
            if (i != stats.length - 1) const SizedBox(height: 14),
          ],
        ],
      ),
    );
  }

  Widget _categoryRow(_CategoryStat s, double total) {
    final scheme = _scheme;
    final share = total == 0 ? 0.0 : s.total / total;

    return Row(
      children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: s.color.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(CategoryIcons.icons[s.iconIndex], color: s.color, size: 20),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      s.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 14,
                      ),
                    ),
                  ),
                  Text(
                    '₹${format.format(s.total)}',
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 7),
              Row(
                children: [
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: TweenAnimationBuilder<double>(
                        tween: Tween(begin: 0, end: share),
                        duration: const Duration(milliseconds: 600),
                        curve: Curves.easeOutCubic,
                        builder: (context, v, _) => LinearProgressIndicator(
                          value: v,
                          minHeight: 6,
                          color: s.color,
                          backgroundColor: s.color.withValues(alpha: 0.12),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  SizedBox(
                    width: 38,
                    child: Text(
                      '${(share * 100).toStringAsFixed(0)}%',
                      textAlign: TextAlign.end,
                      style: TextStyle(
                        fontSize: 12,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ───────────────────────── INCOME ─────────────────────────

  Widget _buildIncomeSourceList(List<Transaction> txs) {
    final scheme = _scheme;

    final incomeTxs = txs
        .where((t) => t.type == TransactionType.income && t.category.isIncluded)
        .toList();

    final Map<String, _IncomeStat> map = {};

    for (var tx in incomeTxs) {
      final stat = map.putIfAbsent(
        tx.source.name,
        () => _IncomeStat(
          tx.source.name,
          Color(tx.source.colorValue),
          tx.source.iconIndex,
          0,
        ),
      );
      stat.total += tx.amount;
    }

    final stats = map.values.toList()
      ..sort((a, b) => b.total.compareTo(a.total));

    if (stats.isEmpty) {
      return _messageCard('No income in this period');
    }

    return Container(
      padding: const EdgeInsets.symmetric(vertical: 6),
      decoration: _cardDecoration(),
      child: Column(
        children: [
          for (int i = 0; i < stats.length; i++) ...[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: stats[i].color.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      SourceIcons.icons[stats[i].iconIndex],
                      color: stats[i].color,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      stats[i].name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 14,
                      ),
                    ),
                  ),
                  Text(
                    '+ ₹${format.format(stats[i].total)}',
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                      color: Colors.green,
                    ),
                  ),
                ],
              ),
            ),
            if (i != stats.length - 1)
              Divider(
                height: 1,
                indent: 68,
                endIndent: 16,
                color: scheme.outlineVariant.withValues(alpha: 0.5),
              ),
          ],
        ],
      ),
    );
  }

  // ───────────────────────── DEBT ─────────────────────────

  Widget _buildDebtCard() {
    final scheme = _scheme;
    final totalDebt = _calculateTotalDebt();
    final creditSources = Boxes.getSources().values
        .where((s) => s.type == SourceType.creditCard)
        .toList();

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: scheme.error.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(Icons.credit_card_rounded, color: scheme.error),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Total credit card debt',
                      style: TextStyle(
                        fontSize: 13,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 2),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        '₹${format.format(totalDebt)}',
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w700,
                          color: scheme.error,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (creditSources.isNotEmpty) ...[
            const SizedBox(height: 18),
            Divider(
              height: 1,
              color: scheme.outlineVariant.withValues(alpha: 0.5),
            ),
            const SizedBox(height: 16),
            for (int i = 0; i < creditSources.length; i++) ...[
              _creditRow(creditSources[i]),
              if (i != creditSources.length - 1) const SizedBox(height: 16),
            ],
          ],
        ],
      ),
    );
  }

  Widget _creditRow(Source source) {
    final scheme = _scheme;
    final color = Color(source.colorValue);
    final limit = source.limit;
    final used = source.balance.abs();
    final double? utilization = (limit != null && limit > 0)
        ? (used / limit).clamp(0.0, 1.0).toDouble()
        : null;

    // Warn colours as the card fills up.
    final barColor = utilization == null
        ? color
        : utilization > 0.8
        ? scheme.error
        : utilization > 0.5
        ? Colors.orange
        : color;

    return Column(
      children: [
        Row(
          children: [
            Container(
              width: 4,
              height: 30,
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    source.name,
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
                    ),
                  ),
                  if (limit != null)
                    Text(
                      'Limit ₹${format.format(limit)}',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
            ),
            Text(
              '₹${format.format(used)}',
              style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
            ),
          ],
        ),
        if (utilization != null) ...[
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: utilization),
                    duration: const Duration(milliseconds: 600),
                    curve: Curves.easeOutCubic,
                    builder: (context, v, _) => LinearProgressIndicator(
                      value: v,
                      minHeight: 6,
                      color: barColor,
                      backgroundColor: barColor.withValues(alpha: 0.12),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Text(
                '${(utilization * 100).toStringAsFixed(0)}% used',
                style: TextStyle(fontSize: 11.5, color: scheme.onSurfaceVariant),
              ),
            ],
          ),
        ],
      ],
    );
  }

  // ───────────────────────── UI HELPERS ─────────────────────────

  BoxDecoration _cardDecoration() => BoxDecoration(
    color: _scheme.surfaceContainerLowest,
    borderRadius: BorderRadius.circular(24),
    border: Border.all(color: _scheme.outlineVariant.withValues(alpha: 0.6)),
  );

  Widget _buildSectionTitle(String t) => Padding(
    padding: const EdgeInsets.only(left: 4, bottom: 12),
    child: Text(
      t,
      style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
    ),
  );

  Widget _messageCard(String text) => Container(
    width: double.infinity,
    padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 20),
    decoration: _cardDecoration(),
    child: Text(
      text,
      textAlign: TextAlign.center,
      style: TextStyle(color: _scheme.onSurfaceVariant),
    ),
  );

  Widget _buildEmptyState() {
    final scheme = _scheme;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 88,
              height: 88,
              decoration: BoxDecoration(
                color: scheme.primaryContainer.withValues(alpha: 0.6),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.insert_chart_outlined_rounded,
                size: 40,
                color: scheme.primary,
              ),
            ),
            const SizedBox(height: 18),
            const Text(
              'No transactions in this period',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            Text(
              'Try another date range to see your reports.',
              textAlign: TextAlign.center,
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}