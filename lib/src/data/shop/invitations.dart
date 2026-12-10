import '../api/api_client.dart';

/// Where an invitation stands.
enum InvitationStatus {
  /// Sent, waiting for an answer.
  pending,

  /// The person joined the shop.
  accepted,

  /// Not answered within seven days.
  expired,

  /// Cancelled by an Owner.
  cancelled,
}

/// An invitation to join the shop as a Collaborator.
class Invitation {
  /// Creates the invitation.
  const Invitation({
    required this.id,
    required this.email,
    required this.status,
    this.created,
    this.expires,
    this.emailSent,
  });

  /// Reads an invitation of the API.
  factory Invitation.fromJson(Map<String, dynamic> json) {
    final id = json['id'];
    if (id is! int) {
      throw const FormatException('Invitation without ID.');
    }
    DateTime? date(Object? value) =>
        value is String ? DateTime.tryParse(value)?.toLocal() : null;

    return Invitation(
      id: id,
      email: json['email'] is String ? json['email'] as String : '',
      status:
          InvitationStatus.values.asNameMap()[json['status']] ??
          InvitationStatus.pending,
      created: date(json['date_created']),
      expires: date(json['date_expires']),
      emailSent: json['email_sent'] is bool ? json['email_sent'] as bool : null,
    );
  }

  /// Invitation ID.
  final int id;

  /// Invited address.
  final String email;

  /// Where it stands.
  final InvitationStatus status;

  /// When it was created.
  final DateTime? created;

  /// When its link stops working: seven days after it was sent last.
  final DateTime? expires;

  /// After a creation or a resend: whether the site handed the email over
  /// for delivery. Null otherwise.
  final bool? emailSent;

  /// Whether it can be sent again or cancelled.
  bool get isOpen =>
      status == InvitationStatus.pending || status == InvitationStatus.expired;
}

/// The `/invitations` routes, for Owners.
class InvitationsApi {
  /// Creates the API.
  const InvitationsApi(this._client);

  final ApiClient _client;

  /// Every invitation, the newest first.
  Future<List<Invitation>> all() async {
    final invitations = <Invitation>[];
    for (var page = 1; ; page++) {
      final result = await _client.list(
        '/invitations',
        query: {'page': '$page', 'per_page': '100'},
        parse: Invitation.fromJson,
      );
      invitations.addAll(result.items);
      if (!result.hasNextPage) {
        return invitations;
      }
    }
  }

  /// Invites [email] as a Collaborator and sends the email.
  Future<Invitation> invite(String email) async => (await _client.post(
    '/invitations',
    body: {'email': email.trim()},
    parse: Invitation.fromJson,
  )).data;

  /// Sends the invitation [id] again, with a new link valid seven days.
  Future<Invitation> resend(int id) async => (await _client.post(
    '/invitations/$id/resend',
    parse: Invitation.fromJson,
  )).data;

  /// Cancels the invitation [id]: its link stops working.
  Future<void> cancel(int id) => _client.delete('/invitations/$id');
}
