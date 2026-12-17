import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:intl/intl.dart';
import 'package:wallet/core/boxes.dart';
import 'package:wallet/core/category_icons.dart';
import 'package:wallet/core/source_icons.dart';
import 'package:wallet/data/models/transaction.dart';
import 'package:wallet/data/models/transaction_type.dart';
import 'package:wallet/services/transaction_service.dart';
import 'package:wallet/presentation/screens/input_screen.dart';
import 'package:wallet/presentation/widgets/delete_dialog.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  DateTime _selectedDate = DateTime.now();

  // Indian digit grouping (12,34,567.00)
  final format = NumberFormat.decimalPatternDigits(
    locale: 'en_IN',
    decimalDigits: 2,
  );

  _TxFilter _filter = _TxFilter();

  String _fmtNum(double? v) {
    if (v == null) return '';
    return v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toString();
  }

  String _typeLabel(TransactionType t) {
    if (t == TransactionType.income) return 'Income';
    if (t == TransactionType.transfer) return 'Transfer';
    return 'Expense';
  }

  Future<void> _openFilterSheet() async {
    final draft = _filter.copy();
    final queryCtrl = TextEditingController(text: draft.query);
    final minCtrl = TextEditingController(text: _fmtNum(draft.minAmount));
    final maxCtrl = TextEditingController(text: _fmtNum(draft.maxAmount));
    final categories = Boxes.getCategories().values.toList();
    final sources = Boxes.getSources().values.toList();

    final applied = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      // The scope disposes the controllers only after the sheet has left the
      // tree, i.e. after its closing animation has finished.
      builder: (ctx) => _ControllerScope(
        controllers: [queryCtrl, minCtrl, maxCtrl],
        child: StatefulBuilder(
          builder: (ctx, setSheet) {
            Widget title(String t) => Padding(
              padding: const EdgeInsets.only(top: 18, bottom: 8),
              child: Text(
                t,
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                  color: Colors.grey,
                ),
              ),
            );

            final typeOptions = <MapEntry<String, TransactionType?>>[
              const MapEntry('All', null),
              const MapEntry('Income', TransactionType.income),
              const MapEntry('Expense', TransactionType.expense),
              const MapEntry('Transfer', TransactionType.transfer),
            ];

            return SafeArea(
              child: Padding(
                padding: EdgeInsets.only(
                  bottom: MediaQuery.of(ctx).viewInsets.bottom,
                ),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: MediaQuery.of(ctx).size.height * 0.8,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  const Text(
                                    'Filters',
                                    style: TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  TextButton(
                                    onPressed: () {
                                      draft.clear();
                                      queryCtrl.clear();
                                      minCtrl.clear();
                                      maxCtrl.clear();
                                      setSheet(() {});
                                    },
                                    child: const Text('Reset'),
                                  ),
                                ],
                              ),
                              TextField(
                                controller: queryCtrl,
                                decoration: InputDecoration(
                                  hintText: 'Search note, category or source',
                                  prefixIcon: const Icon(Icons.search),
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  isDense: true,
                                ),
                              ),
                              title('TYPE'),
                              Wrap(
                                spacing: 8,
                                children: [
                                  for (final o in typeOptions)
                                    ChoiceChip(
                                      label: Text(o.key),
                                      selected: draft.type == o.value,
                                      onSelected: (_) =>
                                          setSheet(() => draft.type = o.value),
                                    ),
                                ],
                              ),
                              if (categories.isNotEmpty) ...[
                                title('CATEGORY'),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 4,
                                  children: [
                                    for (final c in categories)
                                      FilterChip(
                                        label: Text(c.name),
                                        selected: draft.categoryIds.contains(
                                          c.id,
                                        ),
                                        onSelected: (v) => setSheet(() {
                                          v
                                              ? draft.categoryIds.add(c.id)
                                              : draft.categoryIds.remove(c.id);
                                        }),
                                      ),
                                  ],
                                ),
                              ],
                              if (sources.isNotEmpty) ...[
                                title('SOURCE'),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 4,
                                  children: [
                                    for (final s in sources)
                                      FilterChip(
                                        label: Text(s.name),
                                        selected: draft.sourceIds.contains(
                                          s.id,
                                        ),
                                        onSelected: (v) => setSheet(() {
                                          v
                                              ? draft.sourceIds.add(s.id)
                                              : draft.sourceIds.remove(s.id);
                                        }),
                                      ),
                                  ],
                                ),
                              ],
                              title('AMOUNT (₹)'),
                              Row(
                                children: [
                                  Expanded(child: _amountField(minCtrl, 'Min')),
                                  const SizedBox(width: 12),
                                  Expanded(child: _amountField(maxCtrl, 'Max')),
                                ],
                              ),
                              const SizedBox(height: 8),
                              SwitchListTile(
                                contentPadding: EdgeInsets.zero,
                                title: const Text('Search all months'),
                                value: draft.allTime,
                                onChanged: (v) =>
                                    setSheet(() => draft.allTime = v),
                              ),
                            ],
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
                        child: SizedBox(
                          width: double.infinity,
                          child: FilledButton(
                            onPressed: () {
                              draft.query = queryCtrl.text.trim();
                              draft.minAmount = double.tryParse(
                                minCtrl.text.replaceAll(',', '').trim(),
                              );
                              draft.maxAmount = double.tryParse(
                                maxCtrl.text.replaceAll(',', '').trim(),
                              );
                              Navigator.pop(ctx, true);
                            },
                            child: const Text('Apply'),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );

    if (applied == true && mounted) {
      setState(() => _filter = draft);
    }
  }

  Widget _amountField(TextEditingController controller, String label) {
    return TextField(
      controller: controller,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      decoration: InputDecoration(
        labelText: label,
        isDense: true,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }

  Widget _buildActiveFilters() {
    final f = _filter;
    if (!f.isActive) return const SizedBox.shrink();

    Widget chip(String label, VoidCallback onDelete) => Padding(
      padding: const EdgeInsets.only(right: 8),
      child: InputChip(
        label: Text(label),
        onDeleted: () => setState(onDelete),
        visualDensity: VisualDensity.compact,
      ),
    );

    String amountLabel() {
      if (f.minAmount != null && f.maxAmount != null) {
        return '₹${_fmtNum(f.minAmount)} - ₹${_fmtNum(f.maxAmount)}';
      }
      if (f.minAmount != null) return '≥ ₹${_fmtNum(f.minAmount)}';
      return '≤ ₹${_fmtNum(f.maxAmount)}';
    }

    return SizedBox(
      height: 44,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        children: [
          if (f.type != null) chip(_typeLabel(f.type!), () => f.type = null),
          if (f.categoryIds.isNotEmpty)
            chip(
              f.categoryIds.length == 1
                  ? '1 category'
                  : '${f.categoryIds.length} categories',
              () => f.categoryIds.clear(),
            ),
          if (f.sourceIds.isNotEmpty)
            chip(
              f.sourceIds.length == 1
                  ? '1 source'
                  : '${f.sourceIds.length} sources',
              () => f.sourceIds.clear(),
            ),
          if (f.minAmount != null || f.maxAmount != null)
            chip(amountLabel(), () {
              f.minAmount = null;
              f.maxAmount = null;
            }),
          if (f.query.isNotEmpty) chip('"${f.query}"', () => f.query = ''),
          if (f.allTime) chip('All months', () => f.allTime = false),
          TextButton(
            onPressed: () => setState(() => _filter = _TxFilter()),
            child: const Text('Clear all'),
          ),
        ],
      ),
    );
  }

  void _changeMonth(int value) {
    setState(() {
      _selectedDate = DateTime(_selectedDate.year, _selectedDate.month + value);
    });
  }

  Future<void> _handleDelete(Transaction tx) async {
    final result = await TransactionService.delete(tx);
    if (!mounted) return;
    if (!result.success) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(result.error ?? 'Could not delete')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey[50],
      appBar: AppBar(
        elevation: 0,
        title: const Text(
          "History",
          style: TextStyle(color: Colors.black, fontWeight: FontWeight.bold),
        ),
        centerTitle: true,
        actions: [
          IconButton(
            tooltip: 'Filter',
            onPressed: _openFilterSheet,
            icon: Badge(
              isLabelVisible: _filter.isActive,
              label: Text('${_filter.activeCount}'),
              child: const Icon(Icons.filter_list),
            ),
          ),
        ],
      ),
      body: ValueListenableBuilder<Box<Transaction>>(
        valueListenable: Boxes.getTransactions().listenable(),
        builder: (context, box, _) {
          final all = box.values.toList();
          final filtered = all.where((tx) {
            final inPeriod =
                _filter.allTime ||
                (tx.createdDate.year == _selectedDate.year &&
                    tx.createdDate.month == _selectedDate.month);
            return inPeriod && _filter.matches(tx);
          }).toList();

          final grouped = _groupTransactions(filtered);
          final keys = grouped.keys.toList();

          final totalIncome = filtered
              .where(
                (e) =>
                    e.type == TransactionType.income && e.category.isIncluded,
              )
              .fold(0.0, (s, e) => s + e.amount);

          final totalExpense = filtered
              .where(
                (e) =>
                    e.type == TransactionType.expense && e.category.isIncluded,
              )
              .fold(0.0, (s, e) => s + e.amount);

          return Column(
            children: [
              _buildMonthHeader(),
              _buildSummaryRow(totalIncome, totalExpense),
              _buildActiveFilters(),
              Expanded(
                child: filtered.isEmpty
                    ? _buildEmptyState()
                    : _buildTransactionList(keys, grouped),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildMonthHeader() {
    final label = _filter.allTime
        ? 'All months'
        : DateFormat('MMM yyyy').format(_selectedDate);
    return GestureDetector(
      onHorizontalDragEnd: (details) {
        if (details.primaryVelocity == null || _filter.allTime) return;

        if (details.primaryVelocity! > 0) {
          // Swiped Right -> Previous Month
          _changeMonth(-1);
        } else if (details.primaryVelocity! < 0) {
          // Swiped Left -> Next Month
          _changeMonth(1);
        }
      },
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(15),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.03),
              blurRadius: 10,
            ),
          ],
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            IconButton(
              onPressed: _filter.allTime ? null : () => _changeMonth(-1),
              icon: const Icon(Icons.chevron_left),
            ),
            Expanded(
              child: Center(
                child: Text(
                  label,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
            IconButton(
              onPressed: _filter.allTime ? null : () => _changeMonth(1),
              icon: const Icon(Icons.chevron_right),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSummaryRow(double income, double expense) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          _buildSummaryCard("Income", income, Colors.green),
          const SizedBox(width: 12),
          _buildSummaryCard("Expense", expense, Colors.red),
        ],
      ),
    );
  }

  Widget _buildSummaryCard(String title, double amount, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.03),
              blurRadius: 10,
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: TextStyle(
                color: Colors.grey[600],
                fontSize: 13,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              "₹ ${format.format(amount)}",
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 16,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTransactionList(
    List<String> keys,
    Map<String, List<Transaction>> grouped,
  ) {
    return ListView.builder(
      padding: const EdgeInsets.only(bottom: 100),
      itemCount: keys.length,
      itemBuilder: (_, index) {
        final key = keys[index];
        final list = grouped[key]!;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 10),
              child: Text(
                key,
                style: TextStyle(
                  color: Colors.grey[800],
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                ),
              ),
            ),
            ...list.map(_buildTransactionItem),
          ],
        );
      },
    );
  }

  Widget _buildTransactionItem(Transaction tx) {
    final bool isTransfer = tx.destinationSource != null;
    final Color categoryColor = Color(tx.category.colorValue ?? 0xFF9E9E9E);

    return InkWell(
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => InputScreen(editTransaction: tx)),
      ),
      onLongPress: () async {
        HapticFeedback.mediumImpact();
        final confirm = await DeleteDialog.show(
          context,
          title: "Delete",
          message:
              "Delete this transaction? This will revert the source balances.",
        );

        if (confirm) {
          await _handleDelete(tx);
        }
      },
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.02),
              blurRadius: 5,
            ),
          ],
        ),
        child: Row(
          children: [
            // Icon with Colored Background
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: categoryColor.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(
                isTransfer
                    ? Icons.swap_horiz
                    : CategoryIcons.icons[tx.category.iconIndex],
                color: categoryColor,
                size: 24,
              ),
            ),
            const SizedBox(width: 12),
            // Details
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tx.category.name,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 16,
                    ),
                  ),
                  const SizedBox(height: 2),
                  // Source Differentiation
                  Row(
                    children: [
                      Icon(
                        SourceIcons.icons[tx.source.iconIndex],
                        size: 14,
                        color: Colors.grey[600],
                      ),
                      const SizedBox(width: 4),
                      Text(
                        tx.source.name,
                        style: TextStyle(color: Colors.grey[600], fontSize: 14),
                      ),
                      if (isTransfer) ...[
                        Icon(
                          Icons.arrow_right_alt,
                          size: 14,
                          color: Colors.grey[400],
                        ),
                        Icon(
                          SourceIcons.icons[tx.destinationSource!.iconIndex],
                          size: 14,
                          color: Colors.grey[600],
                        ),
                        const SizedBox(width: 4),
                        Text(
                          tx.destinationSource!.name,
                          style: TextStyle(
                            color: Colors.grey[600],
                            fontSize: 14,
                          ),
                        ),
                      ],
                    ],
                  ),
                  if (tx.note != null && tx.note!.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        tx.note!,
                        style: TextStyle(
                          color: Colors.grey[400],
                          fontSize: 13,
                          fontStyle: FontStyle.italic,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
              ),
            ),
            // Amount
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  " ₹ ${format.format(tx.amount)}",
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                    color: isTransfer
                        ? Colors.blue
                        : (tx.type == TransactionType.income
                              ? Colors.green
                              : Colors.red),
                  ),
                ),
                Text(
                  DateFormat('hh:mm a').format(tx.createdDate),
                  style: TextStyle(color: Colors.grey[400], fontSize: 10),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Map<String, List<Transaction>> _groupTransactions(List<Transaction> list) {
    list.sort((a, b) => b.createdDate.compareTo(a.createdDate));
    final Map<String, List<Transaction>> grouped = {};
    for (var tx in list) {
      final key = _getDateHeader(tx.createdDate);
      grouped.putIfAbsent(key, () => []).add(tx);
    }
    return grouped;
  }

  String _getDateHeader(DateTime date) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));
    final check = DateTime(date.year, date.month, date.day);
    if (check == today) return "Today";
    if (check == yesterday) return "Yesterday";
    return DateFormat('EEE, dd MMM yyyy').format(date);
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.receipt_long_outlined, size: 60, color: Colors.grey[300]),
          const SizedBox(height: 16),
          Text(
            _filter.isActive
                ? "No transactions match your filters"
                : "No transactions this month",
            style: TextStyle(color: Colors.grey[400], fontSize: 16),
          ),
        ],
      ),
    );
  }
}

/// Owns the filter sheet's controllers and disposes them with the sheet.
class _ControllerScope extends StatefulWidget {
  const _ControllerScope({required this.controllers, required this.child});

  final List<TextEditingController> controllers;
  final Widget child;

  @override
  State<_ControllerScope> createState() => _ControllerScopeState();
}

class _ControllerScopeState extends State<_ControllerScope> {
  @override
  void dispose() {
    for (final c in widget.controllers) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// Holds the History screen's filter choices and decides what matches.
class _TxFilter {
  TransactionType? type;
  Set<String> categoryIds = {};
  Set<String> sourceIds = {};
  double? minAmount;
  double? maxAmount;
  String query = '';
  bool allTime = false;

  _TxFilter copy() => _TxFilter()
    ..type = type
    ..categoryIds = {...categoryIds}
    ..sourceIds = {...sourceIds}
    ..minAmount = minAmount
    ..maxAmount = maxAmount
    ..query = query
    ..allTime = allTime;

  void clear() {
    type = null;
    categoryIds.clear();
    sourceIds.clear();
    minAmount = null;
    maxAmount = null;
    query = '';
    allTime = false;
  }

  int get activeCount =>
      (type != null ? 1 : 0) +
      (categoryIds.isNotEmpty ? 1 : 0) +
      (sourceIds.isNotEmpty ? 1 : 0) +
      (minAmount != null || maxAmount != null ? 1 : 0) +
      (query.isNotEmpty ? 1 : 0) +
      (allTime ? 1 : 0);

  bool get isActive => activeCount > 0;

  bool matches(Transaction tx) {
    if (type != null && tx.type != type) return false;

    if (categoryIds.isNotEmpty && !categoryIds.contains(tx.category.id)) {
      return false;
    }

    if (sourceIds.isNotEmpty) {
      final dest = tx.destinationSource;
      final hit =
          sourceIds.contains(tx.source.id) ||
          (dest != null && sourceIds.contains(dest.id));
      if (!hit) return false;
    }

    if (minAmount != null && tx.amount < minAmount!) return false;
    if (maxAmount != null && tx.amount > maxAmount!) return false;

    if (query.isNotEmpty) {
      final q = query.toLowerCase();
      final haystack = [
        tx.note ?? '',
        tx.category.name,
        tx.source.name,
        tx.destinationSource?.name ?? '',
      ].join(' ').toLowerCase();
      if (!haystack.contains(q)) return false;
    }

    return true;
  }
}
