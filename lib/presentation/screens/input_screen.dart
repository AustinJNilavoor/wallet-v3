import 'package:flutter/material.dart';
import 'package:hive_flutter/hive_flutter.dart';
import 'package:intl/intl.dart';
import 'package:wallet/core/boxes.dart';
import 'package:wallet/core/category_icons.dart';
import 'package:wallet/core/source_icons.dart';
import 'package:wallet/data/models/category.dart';
import 'package:wallet/data/models/source.dart';
import 'package:wallet/data/models/transaction.dart';
import 'package:wallet/data/models/transaction_type.dart';
import 'package:wallet/services/transaction_service.dart';
import 'package:wallet/presentation/screens/add_category.dart';
import 'package:wallet/presentation/screens/add_source_screen.dart';
import 'package:wallet/presentation/widgets/amount_feild.dart';
import 'package:wallet/presentation/widgets/type_selector.dart';
import 'package:wallet/presentation/widgets/universal_grid_selector.dart';

class InputScreen extends StatefulWidget {
  /// Kept for existing callers. A transaction that is not yet stored in the
  /// transactions box is always treated as an SMS draft, even if this flag
  /// is forgotten (this was the Settings -> SMS list bug).
  final bool isSmsTransaction;
  final Transaction? editTransaction;

  const InputScreen({
    super.key,
    this.editTransaction,
    this.isSmsTransaction = false,
  });

  @override
  State<InputScreen> createState() => _InputScreenState();
}

class _InputScreenState extends State<InputScreen> {
  final formKey = GlobalKey<FormState>();
  final DateFormat _dateFormat = DateFormat('EEE, dd MMM yyyy');

  late TextEditingController amountController;
  late TextEditingController notesController;

  TransactionType selectedType = TransactionType.expense;

  Category? selectedCategory;
  Source? selectedSource;
  Source? transferDestSource;

  DateTime selectedDate = DateTime.now();

  /// Decided once in initState so it can't flip after the first save.
  late final bool _isDraft;
  late final bool _isEditing;
  bool _saving = false;

  @override
  void initState() {
    super.initState();

    amountController = TextEditingController();
    notesController = TextEditingController();

    final tx = widget.editTransaction;
    _isDraft = tx != null &&
        (widget.isSmsTransaction ||
            !Boxes.getTransactions().containsKey(tx.id));
    _isEditing = tx != null && !_isDraft;

    if (tx != null) {
      amountController.text = tx.amount.toString();
      notesController.text = tx.note ?? '';
      selectedDate = tx.createdDate;
      selectedType = tx.type;

      selectedCategory = tx.category;
      // Prefer the live source (current balance/name) over the snapshot.
      selectedSource = Boxes.getSources().get(tx.source.id) ?? tx.source;
      final dest = tx.destinationSource;
      transferDestSource =
          dest == null ? null : (Boxes.getSources().get(dest.id) ?? dest);
    }
  }

  @override
  void dispose() {
    amountController.dispose();
    notesController.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: selectedDate,
      firstDate: DateTime(2020),
      lastDate: DateTime.now(),
    );

    if (picked != null) {
      // Keep the time of day so ordering within a day isn't lost.
      setState(() {
        selectedDate = DateTime(
          picked.year,
          picked.month,
          picked.day,
          selectedDate.hour,
          selectedDate.minute,
          selectedDate.second,
        );
      });
    }
  }

  /// "1,250" -> 1250 (comma = thousands separator).
  /// "100+250" -> 350 (plus = add several amounts).
  double _parseAmount(String text) {
    return text
        .split('+')
        .map((e) => double.tryParse(e.replaceAll(',', '').trim()) ?? 0)
        .fold(0.0, (a, b) => a + b);
  }

  Future<void> _saveTransaction() async {
    if (_saving) return;
    if (!formKey.currentState!.validate()) return;

    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);

    final input = TransactionInput(
      amount: _parseAmount(amountController.text),
      date: selectedDate,
      note: notesController.text.trim(),
      type: selectedType,
      category: selectedType == TransactionType.transfer
          ? null
          : selectedCategory,
      source: selectedSource,
      destination: transferDestSource,
      smsHash: _isDraft ? widget.editTransaction?.smsHash : null,
    );

    setState(() => _saving = true);

    TransactionResult result;
    try {
      if (_isEditing) {
        result = await TransactionService.update(
          widget.editTransaction!,
          input,
        );
      } else {
        result = await TransactionService.add(
          input,
          id: _isDraft ? widget.editTransaction!.id : null,
        );
      }
    } catch (e) {
      result = TransactionResult.fail('Could not save: $e');
    }

    if (!mounted) return;

    if (!result.success) {
      setState(() => _saving = false);
      messenger.showSnackBar(
        SnackBar(content: Text(result.error ?? 'Could not save')),
      );
      return;
    }

    messenger.showSnackBar(
      SnackBar(
        content: Text(_isEditing ? 'Transaction Updated!' : 'Transaction Saved!'),
      ),
    );
    navigator.pop();
  }

  void _showSnackBar(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Widget _label(String text) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Text(
        text,
        style: const TextStyle(
          fontWeight: FontWeight.bold,
          fontSize: 16,
          color: Colors.grey,
        ),
      ),
    );
  }

  Widget _sourceSelector({
    required Source? selected,
    required ValueChanged<Source> onSelect,
    bool enableMoreButton = false,
  }) {
    return UniversalGridSelector<Source>(
      listenable: Boxes.getSources().listenable(),
      selectedItem: selected,
      labelBuilder: (s) => s.name,
      idBuilder: (s) => s.id,
      orderBuilder: (s) => s.order,
      iconBuilder: (s) => SourceIcons.icons[s.iconIndex],
      colorBuilder: (s) => Color(s.colorValue),
      activeColor: Colors.black87,
      enableMoreButton: enableMoreButton,
      onSelect: (s) => setState(() => onSelect(s)),
      onAdd: () => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const AddSourceScreen()),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool isTransfer = selectedType == TransactionType.transfer;

    return Scaffold(
      appBar: AppBar(
        title: Text(_isEditing ? "Edit Transaction" : "Add Transaction"),
        centerTitle: true,
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _saving ? null : _saveTransaction,
        icon: _saving
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.check),
        label: Text(_isEditing ? "Update" : "Save"),
      ),
      body: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onTap: () => FocusScope.of(context).unfocus(),
        child: Form(
          key: formKey,
          child: ListView(
            padding: const EdgeInsets.only(bottom: 80),
            children: [
              AmountField(controller: amountController),

              Padding(
                padding: const EdgeInsets.all(16),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 16,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.grey.shade200,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.grey.shade300),
                  ),
                  child: InkWell(
                    onTap: _pickDate,
                    borderRadius: BorderRadius.circular(12),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            const Icon(
                              Icons.calendar_today_outlined,
                              size: 20,
                              color: Colors.blue,
                            ),
                            const SizedBox(width: 12),
                            Text(
                              _dateFormat.format(selectedDate),
                              style: const TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                        const Icon(Icons.arrow_drop_down, color: Colors.grey),
                      ],
                    ),
                  ),
                ),
              ),

              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: TypeSelector(
                  selectedType: selectedType,
                  onChanged: (t) {
                    if (_isEditing &&
                        widget.editTransaction?.type ==
                            TransactionType.transfer) {
                      _showSnackBar("Transfer cannot be edited");
                      return;
                    }

                    setState(() {
                      selectedType = t;
                      if (t == TransactionType.transfer) {
                        selectedCategory = null;
                      }
                    });
                  },
                ),
              ),

              const SizedBox(height: 24),

              if (isTransfer) ...[
                _label("From Source"),
                const SizedBox(height: 8),
                _sourceSelector(
                  selected: selectedSource,
                  enableMoreButton: true,
                  onSelect: (s) => selectedSource = s,
                ),
                const SizedBox(height: 24),
                _label("To Source"),
                const SizedBox(height: 8),
                _sourceSelector(
                  selected: transferDestSource,
                  enableMoreButton: true,
                  onSelect: (s) => transferDestSource = s,
                ),
              ] else ...[
                _label("Category"),
                const SizedBox(height: 8),
                UniversalGridSelector<Category>(
                  listenable: Boxes.getCategories().listenable(),
                  selectedItem: selectedCategory,
                  labelBuilder: (c) => c.name,
                  idBuilder: (c) => c.id,
                  orderBuilder: (s) => s.order,
                  iconBuilder: (c) => CategoryIcons.icons[c.iconIndex],
                  colorBuilder: (c) => Color(c.colorValue ?? 0xFF2196F3),
                  activeColor: Colors.blue.shade700,
                  onSelect: (c) => setState(() => selectedCategory = c),
                  onAdd: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const AddCategoryScreen(),
                    ),
                  ),
                ),
                const SizedBox(height: 24),
                _label("Source"),
                const SizedBox(height: 8),
                _sourceSelector(
                  selected: selectedSource,
                  onSelect: (s) => selectedSource = s,
                ),
              ],
              Padding(
                padding: const EdgeInsets.all(16),
                child: TextFormField(
                  textCapitalization: TextCapitalization.sentences,
                  controller: notesController,
                  decoration: InputDecoration(
                    labelText: "Notes (Optional)",
                    filled: true,
                    fillColor: Colors.grey.shade200.withValues(alpha: 0.5),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(
                        color: Colors.grey.shade300.withValues(alpha: 1.0),
                      ),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(color: Colors.blueGrey.shade100),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide(
                        color: Colors.blueGrey.shade300,
                        width: 2,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}