import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/api/api_client.dart';
import '../../data/auth/member.dart';
import '../../data/shop/invitations.dart';
import '../../data/shop/members.dart';
import '../../data/shop/settings.dart';
import '../catalog/products_controller.dart';

final settingsApiProvider = Provider<SettingsApi>(
  (ref) => SettingsApi(ref.watch(shopClientProvider)),
);

final membersApiProvider = Provider<MembersApi>(
  (ref) => MembersApi(ref.watch(shopClientProvider)),
);

final invitationsApiProvider = Provider<InvitationsApi>(
  (ref) => InvitationsApi(ref.watch(shopClientProvider)),
);

/// The settings of the shop with their ETag, read when their form opens.
final settingsResourceProvider =
    FutureProvider.autoDispose<ApiResource<ShopSettings>>(
      (ref) => ref.watch(settingsApiProvider).get(),
    );

/// The members of the shop, sorted by name.
final membersProvider =
    AsyncNotifierProvider.autoDispose<MembersController, List<ShopMember>>(
      MembersController.new,
    );

/// Changes of members. Each change reads the member first, for the ETag of
/// their current state, as WordPress Admin does: the Owner confirmed the
/// change for this member, whatever changed meanwhile.
class MembersController extends AsyncNotifier<List<ShopMember>> {
  @override
  Future<List<ShopMember>> build() => ref.watch(membersApiProvider).all();

  MembersApi get _api => ref.read(membersApiProvider);

  Future<void> reload() async {
    ref.invalidateSelf();
    await future;
  }

  /// Gives [member] the [role]. The shop refuses to remove the last active
  /// Owner.
  Future<void> changeRole(ShopMember member, MemberRole role) async {
    final read = await _api.get(member.id);
    await _api.changeRole(member.id, role, etag: read.etag!);
    ref.invalidateSelf();
  }

  /// Activates or deactivates [member]. A deactivated member is signed out
  /// of the app at once.
  Future<void> changeStatus(ShopMember member, MemberStatus status) async {
    final read = await _api.get(member.id);
    await _api.changeStatus(member.id, status, etag: read.etag!);
    ref.invalidateSelf();
  }

  /// Removes the access of [member].
  Future<void> revoke(ShopMember member) async {
    final read = await _api.get(member.id);
    await _api.revoke(member.id, etag: read.etag!);
    ref.invalidateSelf();
  }
}

/// The invitations of the shop, the newest first.
final invitationsProvider =
    AsyncNotifierProvider.autoDispose<InvitationsController, List<Invitation>>(
      InvitationsController.new,
    );

class InvitationsController extends AsyncNotifier<List<Invitation>> {
  @override
  Future<List<Invitation>> build() => ref.watch(invitationsApiProvider).all();

  InvitationsApi get _api => ref.read(invitationsApiProvider);

  Future<void> reload() async {
    ref.invalidateSelf();
    await future;
  }

  /// Invites [email]; returns the invitation, which tells whether the email
  /// left the site.
  Future<Invitation> invite(String email) async {
    final invitation = await _api.invite(email);
    ref.invalidateSelf();
    return invitation;
  }

  /// Sends [invitation] again; the previous link stops working.
  Future<Invitation> resend(Invitation invitation) async {
    final sent = await _api.resend(invitation.id);
    ref.invalidateSelf();
    return sent;
  }

  /// Cancels [invitation].
  Future<void> cancel(Invitation invitation) async {
    await _api.cancel(invitation.id);
    ref.invalidateSelf();
  }
}
