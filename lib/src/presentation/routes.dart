/// Paths of the screens.
abstract final class Routes {
  /// While the session opens, or when the shop cannot be reached.
  static const start = '/';

  /// Sign-in form.
  static const signIn = '/sign-in';

  /// Home of a signed-in member.
  static const home = '/home';

  /// Sessions of the member.
  static const sessions = '/sessions';

  /// Products of the shop.
  static const products = '/products';

  /// Form of a new product.
  static const newProduct = '/products/new';

  /// Form of the product [id].
  static String product(int id) => '/products/$id';

  /// Variations of the product [id].
  static String variations(int id) => '/products/$id/variations';

  /// Form of a new variation of the product [id].
  static String newVariation(int id) => '/products/$id/variations/new';

  /// Form of the variation [variationId] of the product [id].
  static String variation(int id, int variationId) =>
      '/products/$id/variations/$variationId';

  /// Categories of the shop.
  static const categories = '/categories';

  /// Form of a new category.
  static const newCategory = '/categories/new';

  /// Form of the category [id].
  static String category(int id) => '/categories/$id';

  /// Global attributes of the shop.
  static const attributes = '/attributes';

  /// The attribute [id] and its values.
  static String attribute(int id) => '/attributes/$id';

  /// Images of the shop.
  static const images = '/images';

  /// Settings of the shop, for Owners.
  static const settings = '/settings';

  /// Members and invitations, for Owners.
  static const members = '/members';
}
