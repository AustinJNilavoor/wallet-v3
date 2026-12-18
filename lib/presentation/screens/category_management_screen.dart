import 'package:flutter/material.dart';
import 'package:hive_flutter/hive_flutter.dart';
 
import 'package:wallet/core/boxes.dart';
import 'package:wallet/core/category_icons.dart';
import 'package:wallet/data/models/category.dart';
import 'package:wallet/presentation/screens/add_category.dart';
 
class CategoryManagementScreen extends StatelessWidget {
  const CategoryManagementScreen({super.key});
 
  Future<void> _openAddCategory(BuildContext context) async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const AddCategoryScreen()),
    );
  }
 
  Future<void> _openEditCategory(
    BuildContext context,
    Category category,
  ) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => AddCategoryScreen(editCategory: category),
      ),
    );
  }
 
  Future<void> _reorderCategories(int oldIndex, int newIndex) async {
    final box = Boxes.getCategories();
 
    final categories = box.values.toList()
      ..sort((a, b) => a.order.compareTo(b.order));
 
    final category = categories.removeAt(oldIndex);
    categories.insert(newIndex, category);
 
    for (int i = 0; i < categories.length; i++) {
      categories[i].order = i;
      await categories[i].save();
    }
  }
 
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
 
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Categories',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        centerTitle: true,
        elevation: 0,
        scrolledUnderElevation: 0,
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openAddCategory(context),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Add category'),
      ),
      body: ValueListenableBuilder<Box<Category>>(
        valueListenable: Boxes.getCategories().listenable(),
        builder: (context, box, _) {
          final categories = box.values.toList()
            ..sort((a, b) => a.order.compareTo(b.order));
 
          if (categories.isEmpty) {
            return _EmptyState(onAdd: () => _openAddCategory(context));
          }
 
          final includedCount = categories.where((c) => c.isIncluded).length;
          final excludedCount = categories.length - includedCount;
 
          return Column(
            children: [
              _SummaryHeader(
                total: categories.length,
                included: includedCount,
                excluded: excludedCount,
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 4, 24, 8),
                child: Row(
                  children: [
                    Icon(
                      Icons.swap_vert_rounded,
                      size: 16,
                      color: scheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'Hold and drag to reorder',
                      style: TextStyle(
                        fontSize: 12,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ReorderableListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 100),
                  itemCount: categories.length,
                  onReorderItem: _reorderCategories,
                  buildDefaultDragHandles: false,
                  proxyDecorator: (child, index, animation) {
                    return AnimatedBuilder(
                      animation: animation,
                      builder: (context, child) {
                        final t = Curves.easeOut.transform(animation.value);
                        return Material(
                          color: Colors.transparent,
                          elevation: 8 * t,
                          shadowColor: Colors.black.withValues(alpha: 0.25),
                          borderRadius: BorderRadius.circular(20),
                          child: child,
                        );
                      },
                      child: child,
                    );
                  },
                  itemBuilder: (context, index) {
                    final category = categories[index];
                    return _CategoryTile(
                      key: ValueKey(category.id),
                      category: category,
                      index: index,
                      onTap: () => _openEditCategory(context, category),
                    );
                  },
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
 
class _SummaryHeader extends StatelessWidget {
  final int total;
  final int included;
  final int excluded;
 
  const _SummaryHeader({
    required this.total,
    required this.included,
    required this.excluded,
  });
 
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
 
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: scheme.primaryContainer.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Row(
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: scheme.primary,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Icon(Icons.category_rounded, color: scheme.onPrimary),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$total ${total == 1 ? 'category' : 'categories'}',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: scheme.onSurface,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '$included in totals  •  $excluded excluded',
                  style: TextStyle(
                    fontSize: 13,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
 
class _CategoryTile extends StatelessWidget {
  final Category category;
  final int index;
  final VoidCallback onTap;
 
  const _CategoryTile({
    super.key,
    required this.category,
    required this.index,
    required this.onTap,
  });
 
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = Color(category.colorValue ?? 0xFF2196F3);
    final included = category.isIncluded;
 
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Material(
        color: scheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: scheme.outlineVariant.withValues(alpha: 0.6),
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(15),
                  ),
                  child: Icon(
                    CategoryIcons.icons[category.iconIndex],
                    color: color,
                    size: 24,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        category.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 15.5,
                          color: scheme.onSurface,
                        ),
                      ),
                      const SizedBox(height: 6),
                      _StatusChip(included: included),
                    ],
                  ),
                ),
                Icon(
                  Icons.chevron_right_rounded,
                  color: scheme.onSurfaceVariant.withValues(alpha: 0.6),
                ),
                ReorderableDragStartListener(
                  index: index,
                  child: Padding(
                    padding: const EdgeInsets.all(10),
                    child: Icon(
                      Icons.drag_indicator_rounded,
                      color: scheme.onSurfaceVariant.withValues(alpha: 0.5),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
 
class _StatusChip extends StatelessWidget {
  final bool included;
 
  const _StatusChip({required this.included});
 
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tone = included ? Colors.green : scheme.onSurfaceVariant;
 
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: tone.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            included ? Icons.check_circle_rounded : Icons.remove_circle_rounded,
            size: 12,
            color: tone,
          ),
          const SizedBox(width: 4),
          Text(
            included ? 'Included in totals' : 'Excluded from totals',
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w500,
              color: tone,
            ),
          ),
        ],
      ),
    );
  }
}
 
class _EmptyState extends StatelessWidget {
  final VoidCallback onAdd;
 
  const _EmptyState({required this.onAdd});
 
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
 
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 96,
              height: 96,
              decoration: BoxDecoration(
                color: scheme.primaryContainer.withValues(alpha: 0.6),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.category_outlined,
                size: 44,
                color: scheme.primary,
              ),
            ),
            const SizedBox(height: 20),
            Text(
              'No categories yet',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: scheme.onSurface,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Create a category to start organizing your transactions.',
              textAlign: TextAlign.center,
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 20),
            FilledButton.tonalIcon(
              onPressed: onAdd,
              icon: const Icon(Icons.add_rounded),
              label: const Text('Add category'),
            ),
          ],
        ),
      ),
    );
  }
}
 