import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';
import 'package:wallet/core/app_colors.dart';
import 'package:wallet/core/boxes.dart';
import 'package:wallet/core/source_icons.dart';
import 'package:wallet/data/models/source.dart';

class AddSourceScreen extends StatefulWidget {
  final Source? editSource;

  const AddSourceScreen({super.key, this.editSource});

  @override
  State<AddSourceScreen> createState() => _AddSourceScreenState();
}

class _AddSourceScreenState extends State<AddSourceScreen> {
  final _formKey = GlobalKey<FormState>();

  final TextEditingController nameController = TextEditingController();
  final TextEditingController balanceController = TextEditingController();
  final TextEditingController creditLimitController = TextEditingController();

  final ValueNotifier<int> _selectedIcon = ValueNotifier(0);
  final ValueNotifier<int> _selectedColor = ValueNotifier(
    AppColors.palette.first.toARGB32(),
  );

  final Uuid _uuid = const Uuid();

  bool isIncludedInTotal = true;
  SourceType type = SourceType.normal;
  bool _saving = false;

  bool get isEditing => widget.editSource != null;
  bool get _hasLimit =>
      type == SourceType.creditCard || type == SourceType.milestone;

  @override
  void initState() {
    super.initState();
    if (isEditing) {
      final s = widget.editSource!;
      nameController.text = s.name;
      balanceController.text = s.balance.toString();
      final limit = s.limit ?? 0;
      creditLimitController.text = limit > 0 ? limit.toString() : '';
      _selectedIcon.value = s.iconIndex;
      _selectedColor.value = s.colorValue;
      isIncludedInTotal = s.isIncludedInTotal;
      type = s.type;
    } else {
      balanceController.text = "0.00";
    }
  }

  @override
  void dispose() {
    nameController.dispose();
    balanceController.dispose();
    creditLimitController.dispose();
    _selectedIcon.dispose();
    _selectedColor.dispose();
    super.dispose();
  }

  // ───────────────────────── Logic (unchanged behaviour) ─────────────────────────

  Future<void> _saveSource() async {
    if (_saving) return;
    if (!_formKey.currentState!.validate()) return;

    final name = nameController.text.trim();
    final balance = double.tryParse(balanceController.text.trim()) ?? 0.0;
    double limit = 0.0;
    if (_hasLimit) {
      limit = double.parse(creditLimitController.text.trim());
    }

    setState(() => _saving = true);
    try {
      if (isEditing) {
        final s = widget.editSource!;
        s.name = name;
        s.balance = balance;
        s.iconIndex = _selectedIcon.value;
        s.colorValue = _selectedColor.value;
        s.isIncludedInTotal = isIncludedInTotal;
        s.type = type;
        s.limit = limit;
        s.lastUpdated = DateTime.now();
        await s.save();
      } else {
        final id = _uuid.v4();
        final newSource = Source(
          id: id,
          name: name,
          iconIndex: _selectedIcon.value,
          colorValue: _selectedColor.value,
          balance: balance,
          isIncludedInTotal: isIncludedInTotal,
          order: DateTime.now().millisecondsSinceEpoch,
          lastUpdated: DateTime.now(),
          type: type,
          limit: limit,
          isArchived: false,
          isBalanceHidden: false,
        );
        await Boxes.getSources().put(id, newSource);
      }
      if (!mounted) return;
      Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text("Failed to save")));
    }
  }

  String _typeLabel(SourceType t) {
    final spaced = t.name.replaceAllMapped(
      RegExp(r'(?<=[a-z])(?=[A-Z])'),
      (_) => ' ',
    );
    final lower = spaced.toLowerCase();
    return lower[0].toUpperCase() + lower.substring(1);
  }

  Color _darken(Color c, [double amount = 0.12]) {
    final hsl = HSLColor.fromColor(c);
    return hsl
        .withLightness((hsl.lightness - amount).clamp(0.0, 1.0))
        .toColor();
  }

  // ───────────────────────────────── UI ─────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;

    return Scaffold(
      backgroundColor: Colors.grey[50],
      appBar: AppBar(
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: Colors.transparent,
        centerTitle: false,
        title: Text(
          isEditing ? "Edit source" : "New source",
          style: const TextStyle(
            color: Colors.black87,
            fontWeight: FontWeight.w800,
            fontSize: 22,
          ),
        ),
        iconTheme: const IconThemeData(color: Colors.black87),
      ),
      bottomNavigationBar: SafeArea(
        child: Container(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
          decoration: BoxDecoration(
            color: Colors.grey[50],
            border: Border(top: BorderSide(color: Colors.grey.shade200)),
          ),
          child: ElevatedButton(
            onPressed: _saving ? null : _saveSource,
            style: ElevatedButton.styleFrom(
              elevation: 0,
              minimumSize: const Size(double.infinity, 56),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(18),
              ),
              backgroundColor: primary,
              foregroundColor: Theme.of(context).colorScheme.onPrimary,
            ),
            child: _saving
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(strokeWidth: 2.5),
                  )
                : Text(
                    isEditing ? "Save changes" : "Create source",
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
          ),
        ),
      ),
      body: SingleChildScrollView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
        child: Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildPreviewCard(),
              const SizedBox(height: 24),
              _buildDetailsSection(),
              const SizedBox(height: 16),
              _buildAppearanceSection(),
            ],
          ),
        ),
      ),
    );
  }

  // ───────────── Live preview ─────────────

  Widget _buildPreviewCard() {
    return ListenableBuilder(
      listenable: Listenable.merge([
        _selectedIcon,
        _selectedColor,
        nameController,
        balanceController,
        creditLimitController,
      ]),
      builder: (context, _) {
        final base = Color(_selectedColor.value);
        final name = nameController.text.trim();
        final balance = double.tryParse(balanceController.text.trim()) ?? 0.0;
        final limit = double.tryParse(creditLimitController.text.trim());

        return AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
          width: double.infinity,
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(28),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [base, _darken(base)],
            ),
            boxShadow: [
              BoxShadow(
                color: base.withValues(alpha: 0.35),
                blurRadius: 24,
                offset: const Offset(0, 12),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 52,
                    height: 52,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Icon(
                      SourceIcons.icons[_selectedIcon.value],
                      size: 26,
                      color: Colors.white,
                    ),
                  ),
                  const Spacer(),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      _typeLabel(type),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 28),
              Text(
                name.isEmpty ? "Source name" : name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: name.isEmpty ? 0.6 : 0.9),
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                "₹ ${balance.toStringAsFixed(2)}",
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 34,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.5,
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Icon(
                    isIncludedInTotal
                        ? Icons.check_circle_rounded
                        : Icons.remove_circle_outline_rounded,
                    size: 15,
                    color: Colors.white.withValues(alpha: 0.8),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    isIncludedInTotal
                        ? "Counted in net worth"
                        : "Not counted in net worth",
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.8),
                      fontSize: 12.5,
                    ),
                  ),
                  if (_hasLimit && limit != null && limit > 0) ...[
                    const Spacer(),
                    Text(
                      "Limit ₹ ${limit.toStringAsFixed(0)}",
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.8),
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  // ───────────── Sections ─────────────

  Widget _sectionCard({required String title, required Widget child}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 10,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 17,
              fontWeight: FontWeight.w800,
              color: Colors.black87,
            ),
          ),
          const SizedBox(height: 18),
          child,
        ],
      ),
    );
  }

  InputDecoration _inputDecoration({
    required String label,
    String? hint,
    IconData? prefixIcon,
  }) {
    final primary = Theme.of(context).colorScheme.primary;
    OutlineInputBorder border(Color color, [double width = 0]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: width == 0
              ? BorderSide.none
              : BorderSide(color: color, width: width),
        );

    return InputDecoration(
      labelText: label,
      hintText: hint,
      prefixIcon: prefixIcon == null
          ? null
          : Icon(prefixIcon, size: 20, color: Colors.grey[600]),
      filled: true,
      fillColor: Colors.grey[50],
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
      border: border(Colors.transparent),
      enabledBorder: border(Colors.transparent),
      focusedBorder: border(primary, 1.5),
      errorBorder: border(Colors.redAccent, 1.2),
      focusedErrorBorder: border(Colors.redAccent, 1.5),
    );
  }

  Widget _buildDetailsSection() {
    return _sectionCard(
      title: "Details",
      child: Column(
        children: [
          TextFormField(
            controller: nameController,
            textCapitalization: TextCapitalization.sentences,
            textInputAction: TextInputAction.next,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            decoration: _inputDecoration(
              label: "Name",
              hint: "e.g. HDFC Savings",
              prefixIcon: Icons.edit_outlined,
            ),
            validator: (v) =>
                v == null || v.trim().isEmpty ? "Enter a name" : null,
          ),
          const SizedBox(height: 14),
          TextFormField(
            controller: balanceController,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            decoration: _inputDecoration(
              label: "Balance",
              prefixIcon: Icons.currency_rupee,
            ),
          ),
          const SizedBox(height: 22),
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              "Type",
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: Colors.grey[700],
              ),
            ),
          ),
          const SizedBox(height: 10),
          _buildTypeChips(),
          AnimatedSize(
            duration: const Duration(milliseconds: 250),
            curve: Curves.easeOut,
            alignment: Alignment.topCenter,
            child: _hasLimit
                ? Padding(
                    padding: const EdgeInsets.only(top: 18),
                    child: TextFormField(
                      controller: creditLimitController,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                      decoration: _inputDecoration(
                        label: "Credit limit",
                        prefixIcon: Icons.speed_rounded,
                      ),
                      validator: (v) {
                        final value = double.tryParse((v ?? '').trim());
                        if (value == null || value <= 0) {
                          return "Enter a valid credit limit";
                        }
                        return null;
                      },
                    ),
                  )
                : const SizedBox(width: double.infinity),
          ),
          const SizedBox(height: 14),
          Divider(height: 1, color: Colors.grey.shade200),
          const SizedBox(height: 6),
          _buildSwitchRow(
            title: "Include in net worth",
            subtitle: "Add this balance to your total",
            value: isIncludedInTotal,
            onChanged: (v) => setState(() => isIncludedInTotal = v),
          ),
        ],
      ),
    );
  }

  Widget _buildTypeChips() {
    final primary = Theme.of(context).colorScheme.primary;
    final onPrimary = Theme.of(context).colorScheme.onPrimary;

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: SourceType.values.map((t) {
        final selected = t == type;
        return GestureDetector(
          onTap: () => setState(() => type = t),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            decoration: BoxDecoration(
              color: selected ? primary : Colors.grey[50],
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: selected ? primary : Colors.grey.shade200,
              ),
            ),
            child: Text(
              _typeLabel(t),
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: selected ? onPrimary : Colors.black87,
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildAppearanceSection() {
    return _sectionCard(
      title: "Appearance",
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            "Theme color",
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              color: Colors.grey[700],
            ),
          ),
          const SizedBox(height: 14),
          _buildColorPicker(),
          const SizedBox(height: 26),
          Text(
            "Icon",
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              color: Colors.grey[700],
            ),
          ),
          const SizedBox(height: 14),
          _buildIconGrid(),
        ],
      ),
    );
  }

  Widget _buildColorPicker() {
    return ValueListenableBuilder<int>(
      valueListenable: _selectedColor,
      builder: (_, selected, __) {
        return Wrap(
          spacing: 14,
          runSpacing: 14,
          children: AppColors.palette.map((color) {
            final isSelected = selected == color.toARGB32();
            return GestureDetector(
              onTap: () => _selectedColor.value = color.toARGB32(),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: 42,
                height: 42,
                padding: const EdgeInsets.all(3),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: isSelected ? color : Colors.transparent,
                    width: 2,
                  ),
                ),
                child: Container(
                  decoration: BoxDecoration(color: color, shape: BoxShape.circle),
                  child: isSelected
                      ? const Icon(Icons.check_rounded,
                          size: 18, color: Colors.white)
                      : null,
                ),
              ),
            );
          }).toList(),
        );
      },
    );
  }

  Widget _buildIconGrid() {
    return ListenableBuilder(
      listenable: Listenable.merge([_selectedIcon, _selectedColor]),
      builder: (_, __) {
        final selected = _selectedIcon.value;
        final accent = Color(_selectedColor.value);
        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: SourceIcons.icons.length,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 6,
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
          ),
          itemBuilder: (_, index) {
            final isSelected = selected == index;
            return GestureDetector(
              onTap: () => _selectedIcon.value = index,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                decoration: BoxDecoration(
                  color: isSelected ? accent : Colors.grey[100],
                  borderRadius: BorderRadius.circular(14),
                  boxShadow: isSelected
                      ? [
                          BoxShadow(
                            color: accent.withValues(alpha: 0.35),
                            blurRadius: 8,
                            offset: const Offset(0, 3),
                          ),
                        ]
                      : null,
                ),
                child: Icon(
                  SourceIcons.icons[index],
                  size: 22,
                  color: isSelected ? Colors.white : Colors.grey[600],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildSwitchRow({
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w600,
                  color: Colors.black87,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: TextStyle(fontSize: 12.5, color: Colors.grey[600]),
              ),
            ],
          ),
        ),
        Switch.adaptive(value: value, onChanged: onChanged),
      ],
    );
  }
}