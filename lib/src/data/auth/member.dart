/// Role of a member in the shop.
enum MemberRole {
  /// Manages the catalogue, the shop settings and the members.
  owner,

  /// Manages the catalogue.
  collaborator,
}

/// Capabilities of MadaCommerce, as the API lists them.
abstract final class Capability {
  /// Manage the products, variations, categories and attributes.
  static const manageCatalog = 'madacommerce_manage_catalog';

  /// Upload and delete images.
  static const manageMedia = 'madacommerce_manage_media';

  /// Change the shop settings.
  static const manageSettings = 'madacommerce_manage_settings';

  /// Manage the members and the invitations.
  static const manageMembers = 'madacommerce_manage_members';
}

/// The signed-in member, as the API describes them when signing in or
/// renewing the tokens.
///
/// The capabilities only decide what the app shows: the API checks the
/// permissions of every request.
class Member {
  /// Creates the member.
  const Member({
    required this.id,
    required this.name,
    required this.email,
    required this.role,
    required this.locale,
    required this.capabilities,
  });

  /// Reads the `user` object of the API.
  ///
  /// Throws a [FormatException] when it is not a member of the shop.
  factory Member.fromJson(Map<String, dynamic> json) {
    final role = switch (json['role']) {
      'owner' => MemberRole.owner,
      'collaborator' => MemberRole.collaborator,
      _ => throw const FormatException('Unknown role.'),
    };
    final id = json['id'];
    final capabilities = json['capabilities'];
    if (id is! int) {
      throw const FormatException('Member without ID.');
    }

    return Member(
      id: id,
      name: json['name'] is String ? json['name'] as String : '',
      email: json['email'] is String ? json['email'] as String : '',
      role: role,
      locale: json['locale'] is String ? json['locale'] as String : '',
      capabilities: capabilities is List
          ? capabilities.whereType<String>().toSet()
          : const {},
    );
  }

  /// WordPress ID.
  final int id;

  /// Name shown.
  final String name;

  /// Email address.
  final String email;

  /// Role in the shop.
  final MemberRole role;

  /// Language of the member's WordPress account, such as `fr_FR`.
  final String locale;

  /// MadaCommerce capabilities.
  final Set<String> capabilities;

  /// Whether the member may do what [capability] allows.
  bool can(String capability) => capabilities.contains(capability);

  /// The member, as kept between launches of the app.
  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'email': email,
    'role': role.name,
    'locale': locale,
    'capabilities': capabilities.toList(),
  };
}
