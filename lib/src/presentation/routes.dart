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
}
