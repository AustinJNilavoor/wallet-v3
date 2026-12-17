import 'package:hive/hive.dart';

part 'category.g.dart';

@HiveType(typeId: 0)
class Category extends HiveObject {
  @HiveField(0)
  String id;

  @HiveField(1)
  String name;

  @HiveField(2)
  int iconIndex;

  @HiveField(3)
  int? colorValue;

  @HiveField(4)
  int order;

  @HiveField(5)
  bool isIncluded;

  Category({
    required this.id,
    required this.name,
    required this.iconIndex,
    this.colorValue = 0xFF2196F3,
    required this.order,
    this.isIncluded = true,
  });
}