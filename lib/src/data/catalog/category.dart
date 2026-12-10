/// Product categories (`/categories`), which form a tree.
library;

class Category {
  const Category({
    required this.id,
    required this.name,
    this.slug = '',
    this.description = '',
    this.parent,
    this.imageId,
    this.productCount = 0,
  });

  factory Category.fromJson(Object? json) {
    final map = json as Map<String, dynamic>;
    return Category(
      id: map['id'] as int,
      name: map['name'] as String? ?? '',
      slug: map['slug'] as String? ?? '',
      description: map['description'] as String? ?? '',
      parent: switch (map['parent']) {
        final int id when id > 0 => id,
        _ => null,
      },
      imageId: switch (map['image_id']) {
        final int id when id > 0 => id,
        _ => null,
      },
      productCount: map['product_count'] as int? ?? 0,
    );
  }

  final int id;
  final String name;
  final String slug;
  final String description;

  /// Parent category, or null at the top level.
  final int? parent;

  /// Image of the category on the shop, or null.
  final int? imageId;

  /// Products of any status except the trash.
  final int productCount;
}

/// A category with its depth in the tree.
typedef CategoryEntry = ({Category category, int depth});

/// [categories] in the order of the tree: each category is followed by its
/// sub-categories, by name. A category whose parent is missing is shown at
/// the top level.
List<CategoryEntry> categoryTree(List<Category> categories) {
  final ids = {for (final category in categories) category.id};
  final children = <int?, List<Category>>{};
  for (final category in categories) {
    final parent = ids.contains(category.parent) ? category.parent : null;
    children.putIfAbsent(parent, () => []).add(category);
  }
  for (final list in children.values) {
    list.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  }

  final tree = <CategoryEntry>[];
  final seen = <int>{};
  void visit(int? parent, int depth) {
    for (final category in children[parent] ?? const <Category>[]) {
      if (seen.add(category.id)) {
        tree.add((category: category, depth: depth));
        visit(category.id, depth + 1);
      }
    }
  }

  visit(null, 0);
  return tree;
}

/// IDs of [id] and of all its sub-categories: the categories it cannot be
/// placed under.
Set<int> categoryWithDescendants(List<Category> categories, int id) {
  final found = {id};
  var added = true;
  while (added) {
    added = false;
    for (final category in categories) {
      if (category.parent != null &&
          found.contains(category.parent) &&
          found.add(category.id)) {
        added = true;
      }
    }
  }
  return found;
}
