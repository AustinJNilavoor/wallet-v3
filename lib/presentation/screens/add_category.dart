import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';
import 'package:wallet/core/app_colors.dart';
import 'package:wallet/core/boxes.dart';
import 'package:wallet/core/category_icons.dart';
import 'package:wallet/data/models/category.dart';
 
class AddCategoryScreen extends StatefulWidget {
  final Category? editCategory;
 
  const AddCategoryScreen({super.key, this.editCategory});
 
  @override
  State<AddCategoryScreen> createState() => _AddCategoryScreenState();
}
 
class _AddCategoryScreenState extends State<AddCategoryScreen> {
  final _formKey = GlobalKey<FormState>();
  final TextEditingController _nameController = TextEditingController();
 
  final ValueNotifier<int> _selectedIndex = ValueNotifier(0);
  final ValueNotifier<int> _selectedColor = ValueNotifier(
    AppColors.palette.first.toARGB32(),
  );
 
  final Uuid _uuid = const Uuid();
 
  bool get isEditing => widget.editCategory != null;
  bool isIncluded = true;
  bool _saving = false;
 
  @override
  void initState() {
    super.initState();
    if (isEditing) {
      final c = widget.editCategory!;
      _nameController.text = c.name;
      _selectedIndex.value = c.iconIndex;
      _selectedColor.value = c.colorValue ?? AppColors.palette.first.toARGB32();
      isIncluded = c.isIncluded;
    }
  }
 
  @override
  void dispose() {
    _nameController.dispose();
    _selectedIndex.dispose();
    _selectedColor.dispose();
    super.dispose();
  }
 
  // ───────────────────────── Logic (unchanged behaviour) ─────────────────────────
 
  Future<void> _saveCategory() async {
    if (_saving) return;
 
    final name = _nameController.text.trim();
    if (name.isEmpty) {
      _showError("Enter category name");
      return;
    }
 
    final box = Boxes.getCategories();
    final exists = box.values.any(
      (c) =>
          c.name.toLowerCase() == name.toLowerCase() &&
          c.id != widget.editCategory?.id,
    );
 
    if (exists) {
      _showError("Category already exists");
      return;
    }
 
    setState(() => _saving = true);
    try {
      if (isEditing) {
        final c = widget.editCategory!;
        c.name = name;
        c.iconIndex = _selectedIndex.value;
        c.colorValue = _selectedColor.value;
        c.isIncluded = isIncluded;
        await c.save();
      } else {
        final category = Category(
          id: _uuid.v4(),
          name: name,
          iconIndex: _selectedIndex.value,
          colorValue: _selectedColor.value,
          order: DateTime.now().millisecondsSinceEpoch,
          isIncluded: isIncluded,
        );
        await box.put(category.id, category);
      }
      if (!mounted) return;
      Navigator.pop(context);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      _showError("Failed to save");
    }
  }
 
  void _showError(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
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
    return Scaffold(
      backgroundColor: Colors.grey[50],
      appBar: AppBar(
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: Colors.transparent,
        centerTitle: false,
        title: Text(
          isEditing ? "Edit category" : "New category",
          style: const TextStyle(
            color: Colors.black87,
            fontWeight: FontWeight.w800,
            fontSize: 22,
          ),
        ),
        iconTheme: const IconThemeData(color: Colors.black87),
      ),
      bottomNavigationBar: _buildBottomButton(),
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
        _selectedIndex,
        _selectedColor,
        _nameController,
      ]),
      builder: (context, _) {
        final base = Color(_selectedColor.value);
        final name = _nameController.text.trim();
 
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
          child: Row(
            children: [
              Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Icon(
                  CategoryIcons.icons[_selectedIndex.value],
                  size: 32,
                  color: Colors.white,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name.isEmpty ? "Category name" : name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: Colors.white.withValues(
                          alpha: name.isEmpty ? 0.65 : 1,
                        ),
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.3,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            isIncluded
                                ? Icons.check_circle_rounded
                                : Icons.remove_circle_outline_rounded,
                            size: 14,
                            color: Colors.white,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            isIncluded ? "Included in totals" : "Excluded",
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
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
    );
  }
 
  Widget _buildDetailsSection() {
    return _sectionCard(
      title: "Details",
      child: Column(
        children: [
          TextFormField(
            controller: _nameController,
            textCapitalization: TextCapitalization.sentences,
            textInputAction: TextInputAction.done,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            decoration: _inputDecoration(
              label: "Name",
              hint: "e.g. Groceries",
              prefixIcon: Icons.edit_outlined,
            ),
            onFieldSubmitted: (_) => _saveCategory(),
          ),
          const SizedBox(height: 14),
          Divider(height: 1, color: Colors.grey.shade200),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      "Include in totals",
                      style: TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w600,
                        color: Colors.black87,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      "Count this category in overall calculations",
                      style: TextStyle(fontSize: 12.5, color: Colors.grey[600]),
                    ),
                  ],
                ),
              ),
              Switch.adaptive(
                value: isIncluded,
                onChanged: (v) => setState(() => isIncluded = v),
              ),
            ],
          ),
        ],
      ),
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
      listenable: Listenable.merge([_selectedIndex, _selectedColor]),
      builder: (_, __) {
        final selectedIdx = _selectedIndex.value;
        final accent = Color(_selectedColor.value);
        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: CategoryIcons.icons.length,
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 6,
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
          ),
          itemBuilder: (_, index) {
            final isSelected = selectedIdx == index;
            return GestureDetector(
              onTap: () => _selectedIndex.value = index,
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
                  CategoryIcons.icons[index],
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
 
  Widget _buildBottomButton() {
    return SafeArea(
      child: Container(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
        decoration: BoxDecoration(
          color: Colors.grey[50],
          border: Border(top: BorderSide(color: Colors.grey.shade200)),
        ),
        child: ElevatedButton(
          onPressed: _saving ? null : _saveCategory,
          style: ElevatedButton.styleFrom(
            elevation: 0,
            minimumSize: const Size(double.infinity, 56),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
            ),
            backgroundColor: Theme.of(context).colorScheme.primary,
            foregroundColor: Theme.of(context).colorScheme.onPrimary,
          ),
          child: _saving
              ? const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2.5),
                )
              : Text(
                  isEditing ? "Save changes" : "Create category",
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
        ),
      ),
    );
  }
}
 