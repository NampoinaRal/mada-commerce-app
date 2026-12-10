import '../api/api_client.dart';
import '../auth/member.dart';

/// Whether a member can use MadaCommerce.
enum MemberStatus {
  /// Uses MadaCommerce with the access of their role.
  active,

  /// Kept in the shop, without access until reactivated.
  inactive,
}

/// A member of the shop, as an Owner sees them.
class ShopMember {
  /// Creates the member.
  const ShopMember({
    required this.id,
    required this.email,
    required this.role,
    required this.status,
    this.displayName = '',
  });

  /// Reads a member of the API.
  factory ShopMember.fromJson(Map<String, dynamic> json) {
    final id = json['id'];
    if (id is! int) {
      throw const FormatException('Member without ID.');
    }
    return ShopMember(
      id: id,
      email: json['email'] is String ? json['email'] as String : '',
      displayName: json['display_name'] is String
          ? json['display_name'] as String
          : '',
      role: json['role'] == 'owner'
          ? MemberRole.owner
          : MemberRole.collaborator,
      status: json['status'] == 'inactive'
          ? MemberStatus.inactive
          : MemberStatus.active,
    );
  }

  /// WordPress ID.
  final int id;

  /// Email address.
  final String email;

  /// Public name, possibly empty.
  final String displayName;

  /// Role in the shop.
  final MemberRole role;

  /// Whether the member can use MadaCommerce.
  final MemberStatus status;

  /// Name shown: the public name, or the email address without one.
  String get name => displayName.trim().isEmpty ? email : displayName;
}

/// The `/users` routes, for Owners.
class MembersApi {
  /// Creates the API.
  const MembersApi(this._client);

  final ApiClient _client;

  /// Every member, sorted by name.
  Future<List<ShopMember>> all() async {
    final members = <ShopMember>[];
    for (var page = 1; ; page++) {
      final result = await _client.list(
        '/users',
        query: {'page': '$page', 'per_page': '100'},
        parse: ShopMember.fromJson,
      );
      members.addAll(result.items);
      if (!result.hasNextPage) {
        return members;
      }
    }
  }

  /// The member [id], with their ETag.
  Future<ApiResource<ShopMember>> get(int id) =>
      _client.get('/users/$id', parse: ShopMember.fromJson);

  /// Gives the member read with [etag] the [role].
  Future<ShopMember> changeRole(
    int id,
    MemberRole role, {
    required String etag,
  }) async => (await _client.patch(
    '/users/$id/role',
    etag: etag,
    body: {'role': role.name},
    parse: ShopMember.fromJson,
  )).data;

  /// Activates or deactivates the member read with [etag].
  Future<ShopMember> changeStatus(
    int id,
    MemberStatus status, {
    required String etag,
  }) async => (await _client.patch(
    '/users/$id/status',
    etag: etag,
    body: {'status': status.name},
    parse: ShopMember.fromJson,
  )).data;

  /// Removes the access of the member read with [etag]. Their WordPress
  /// account and content are kept.
  Future<void> revoke(int id, {required String etag}) =>
      _client.delete('/users/$id', etag: etag);
}
