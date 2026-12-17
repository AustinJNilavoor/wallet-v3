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
      MaterialPageRoute(
        builder: (_) => const AddCategoryScreen(),
      ),
    );
  }

  Future<void> _openEditCategory(
    BuildContext context,
    Category category,
  ) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => AddCategoryScreen(
          editCategory: category,
        ),
      ),
    );
  }

  Future<void> _reorderCategories(
    int oldIndex,
    int newIndex,
  ) async {
    final box = Boxes.getCategories();

    final categories = box.values.toList()
      ..sort((a, b) => a.order.compareTo(b.order));

    if (newIndex > oldIndex) {
      newIndex--;
    }

    final category = categories.removeAt(oldIndex);
    categories.insert(newIndex, category);

    for (int i = 0; i < categories.length; i++) {
      categories[i].order = i;
      await categories[i].save();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.grey[50],

      appBar: AppBar(
        title: const Text(
          'Categories',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        centerTitle: true,
        elevation: 0,
      ),

      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openAddCategory(context),
        icon: const Icon(Icons.add),
        label: const Text('Add Category'),
      ),

      body: ValueListenableBuilder<Box<Category>>(
        valueListenable: Boxes.getCategories().listenable(),

        builder: (context, box, _) {
          final categories = box.values.toList()
            ..sort((a, b) => a.order.compareTo(b.order));

          if (categories.isEmpty) {
            return const Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.category_outlined,
                    size: 60,
                    color: Colors.grey,
                  ),
                  SizedBox(height: 12),
                  Text(
                    'No categories yet',
                    style: TextStyle(color: Colors.grey),
                  ),
                ],
              ),
            );
          }

          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${categories.length} Categories',
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 15,
                        ),
                      ),
                    ),
                    Text(
                      'Hold and drag to reorder',
                      style: TextStyle(
                        fontSize: 12,
                        color: Colors.grey[500],
                      ),
                    ),
                  ],
                ),
              ),

              Expanded(
                child: ReorderableListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 100),
                  itemCount: categories.length,
                  onReorder: _reorderCategories,

                  itemBuilder: (context, index) {
                    final category = categories[index];

                    final color = Color(
                      category.colorValue ?? 0xFF2196F3,
                    );

                    return Container(
                      key: ValueKey(category.id),

                      margin: const EdgeInsets.only(bottom: 10),

                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                      ),

                      child: ListTile(
                        onTap: () => _openEditCategory(
                          context,
                          category,
                        ),

                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 5,
                        ),

                        leading: Container(
                          width: 46,
                          height: 46,
                          decoration: BoxDecoration(
                            color: color.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Icon(
                            CategoryIcons.icons[category.iconIndex],
                            color: color,
                          ),
                        ),

                        title: Text(
                          category.name,
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 15,
                          ),
                        ),

                        subtitle: Text(
                          category.isIncluded
                              ? 'Included in totals'
                              : 'Excluded from totals',
                          style: TextStyle(
                            fontSize: 12,
                            color: category.isIncluded
                                ? Colors.green
                                : Colors.grey,
                          ),
                        ),

                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.edit_outlined,
                              size: 19,
                              color: Colors.grey[500],
                            ),
                            const SizedBox(width: 14),
                            ReorderableDragStartListener(
                              index: index,
                              child: Icon(
                                Icons.drag_indicator,
                                color: Colors.grey[400],
                              ),
                            ),
                          ],
                        ),
                      ),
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