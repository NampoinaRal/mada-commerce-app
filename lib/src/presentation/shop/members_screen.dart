import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../l10n/app_localizations.dart';
import '../../application/auth/auth_controller.dart';
import '../../application/auth/auth_state.dart';
import '../../application/shop/shop_controllers.dart';
import '../../data/api/api_exception.dart';
import '../../data/auth/member.dart';
import '../../data/shop/invitations.dart';
import '../../data/shop/members.dart';
import '../dialogs.dart';

/// The members of the shop and the invitations, for Owners.
class MembersScreen extends ConsumerStatefulWidget {
  const MembersScreen({super.key});

  @override
  ConsumerState<MembersScreen> createState() => _MembersScreenState();
}

class _MembersScreenState extends ConsumerState<MembersScreen>
    with SingleTickerProviderStateMixin {
  late final _tabs = TabController(length: 2, vsync: this)
    ..addListener(() => setState(() {}));

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  Future<void> _invite() async {
    final l10n = AppLocalizations.of(context);
    final email = await askText(
      context,
      title: l10n.inviteTitle,
      message: l10n.inviteBody,
      label: l10n.inviteEmail,
      action: l10n.inviteSend,
      keyboardType: TextInputType.emailAddress,
      check: (text) => RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(text)
          ? null
          : l10n.inviteEmailInvalid,
    );
    if (email == null || !mounted) {
      return;
    }
    _tabs.animateTo(1);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final invitation = await ref
          .read(invitationsProvider.notifier)
          .invite(email);
      showMessageWith(messenger, _sentMessage(l10n, invitation));
    } on ApiException catch (error) {
      showMessageWith(
        messenger,
        error.fieldErrors['email']?.join('\n') ?? failureMessage(l10n, error),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    // Both lists stay loaded while the screen is open, whichever tab shows.
    ref
      ..listen(membersProvider, (_, _) {})
      ..listen(invitationsProvider, (_, _) {});
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.membersTitle),
        bottom: TabBar(
          controller: _tabs,
          tabs: [
            Tab(text: l10n.membersTab),
            Tab(text: l10n.invitationsTab),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _invite,
        icon: const Icon(Icons.person_add_alt_outlined),
        label: Text(l10n.invitationsAdd),
      ),
      body: TabBarView(
        controller: _tabs,
        children: const [_MemberList(), _InvitationList()],
      ),
    );
  }
}

/// Message of an invitation just sent: whether the email left the site.
String _sentMessage(
  AppLocalizations l10n,
  Invitation invitation, {
  bool resent = false,
}) {
  if (invitation.emailSent == false) {
    return l10n.invitationNotSent(invitation.email);
  }
  return resent
      ? l10n.invitationResent(invitation.email)
      : l10n.invitationSent(invitation.email);
}

String _roleLabel(AppLocalizations l10n, MemberRole role) => switch (role) {
  MemberRole.owner => l10n.memberRoleOwner,
  MemberRole.collaborator => l10n.memberRoleCollaborator,
};

enum _MemberAction { role, status, revoke }

class _MemberList extends ConsumerStatefulWidget {
  const _MemberList();

  @override
  ConsumerState<_MemberList> createState() => _MemberListState();
}

class _MemberListState extends ConsumerState<_MemberList> {
  final _search = TextEditingController();

  @override
  void initState() {
    super.initState();
    _search.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _act(ShopMember member, _MemberAction action) async {
    final l10n = AppLocalizations.of(context);
    final controller = ref.read(membersProvider.notifier);
    final name = member.name;
    final owner = member.role == MemberRole.owner;
    final active = member.status == MemberStatus.active;

    final (title, body, button, run, done) = switch (action) {
      _MemberAction.role when owner => (
        l10n.memberMakeCollaboratorTitle(name),
        l10n.memberMakeCollaboratorBody,
        l10n.memberMakeCollaborator,
        () => controller.changeRole(member, MemberRole.collaborator),
        l10n.memberMadeCollaborator(name),
      ),
      _MemberAction.role => (
        l10n.memberMakeOwnerTitle(name),
        l10n.memberMakeOwnerBody,
        l10n.memberMakeOwner,
        () => controller.changeRole(member, MemberRole.owner),
        l10n.memberMadeOwner(name),
      ),
      _MemberAction.status when active => (
        l10n.memberDeactivateTitle(name),
        l10n.memberDeactivateBody,
        l10n.memberDeactivate,
        () => controller.changeStatus(member, MemberStatus.inactive),
        l10n.memberDeactivated(name),
      ),
      _MemberAction.status => (
        l10n.memberReactivateTitle(name),
        l10n.memberReactivateBody,
        l10n.memberReactivate,
        () => controller.changeStatus(member, MemberStatus.active),
        l10n.memberReactivated(name),
      ),
      _MemberAction.revoke => (
        l10n.memberRevokeTitle(name),
        l10n.memberRevokeBody,
        l10n.memberRevoke,
        () => controller.revoke(member),
        l10n.memberRevoked(name),
      ),
    };
    if (!await confirm(context, title: title, body: body, action: button) ||
        !mounted) {
      return;
    }
    final messenger = ScaffoldMessenger.of(context);
    try {
      await run();
      showMessageWith(messenger, done);
    } on ApiException catch (error) {
      showMessageWith(messenger, failureMessage(l10n, error));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final auth = ref.watch(authControllerProvider).value;
    final me = auth is SignedIn ? auth.member.id : null;
    final controller = ref.read(membersProvider.notifier);

    return switch (ref.watch(membersProvider)) {
      AsyncError(:final error) => FailureView(
        error: error,
        onRetry: controller.reload,
      ),
      AsyncValue(:final value?) => RefreshIndicator(
        onRefresh: controller.reload,
        child: ListView(
          padding: const EdgeInsets.only(bottom: 88),
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: TextField(
                controller: _search,
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.search),
                  labelText: l10n.membersSearch,
                  border: const OutlineInputBorder(),
                ),
              ),
            ),
            ...switch (_matching(value)) {
              [] => [
                Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(l10n.membersNone, textAlign: TextAlign.center),
                ),
              ],
              final members => [
                for (final member in members)
                  _memberTile(context, member, isMe: member.id == me),
              ],
            },
          ],
        ),
      ),
      _ => const Center(child: CircularProgressIndicator()),
    };
  }

  List<ShopMember> _matching(List<ShopMember> members) {
    final search = _search.text.trim().toLowerCase();
    return [
      for (final member in members)
        if (search.isEmpty ||
            member.name.toLowerCase().contains(search) ||
            member.email.toLowerCase().contains(search))
          member,
    ];
  }

  Widget _memberTile(
    BuildContext context,
    ShopMember member, {
    required bool isMe,
  }) {
    final l10n = AppLocalizations.of(context);
    final role = _roleLabel(l10n, member.role);
    final active = member.status == MemberStatus.active;
    return ListTile(
      leading: CircleAvatar(
        child: Text(
          member.name.isEmpty
              ? '?'
              : member.name.characters.first.toUpperCase(),
        ),
      ),
      title: Text(isMe ? l10n.memberYou(member.name) : member.name),
      subtitle: Text(
        [
          if (member.name != member.email) member.email,
          active ? role : l10n.memberInactive(role),
        ].join('\n'),
      ),
      isThreeLine: member.name != member.email,
      // Members cannot change their own role, status or access.
      trailing: isMe
          ? null
          : PopupMenuButton<_MemberAction>(
              tooltip: l10n.memberActions(member.name),
              onSelected: (action) => _act(member, action),
              itemBuilder: (context) => [
                PopupMenuItem(
                  value: _MemberAction.role,
                  child: Text(
                    member.role == MemberRole.owner
                        ? l10n.memberMakeCollaborator
                        : l10n.memberMakeOwner,
                  ),
                ),
                PopupMenuItem(
                  value: _MemberAction.status,
                  child: Text(
                    active ? l10n.memberDeactivate : l10n.memberReactivate,
                  ),
                ),
                PopupMenuItem(
                  value: _MemberAction.revoke,
                  child: Text(l10n.memberRevoke),
                ),
              ],
            ),
    );
  }
}

enum _InvitationAction { resend, cancel }

class _InvitationList extends ConsumerWidget {
  const _InvitationList();

  Future<void> _act(
    BuildContext context,
    WidgetRef ref,
    Invitation invitation,
    _InvitationAction action,
  ) async {
    final l10n = AppLocalizations.of(context);
    final controller = ref.read(invitationsProvider.notifier);
    final messenger = ScaffoldMessenger.of(context);
    try {
      switch (action) {
        case _InvitationAction.resend:
          final sent = await controller.resend(invitation);
          showMessageWith(messenger, _sentMessage(l10n, sent, resent: true));
        case _InvitationAction.cancel:
          if (!await confirm(
            context,
            title: l10n.invitationCancelTitle(invitation.email),
            body: l10n.invitationCancelBody,
            action: l10n.invitationCancel,
          )) {
            return;
          }
          await controller.cancel(invitation);
          showMessageWith(
            messenger,
            l10n.invitationCancelDone(invitation.email),
          );
      }
    } on ApiException catch (error) {
      showMessageWith(messenger, failureMessage(l10n, error));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final controller = ref.read(invitationsProvider.notifier);
    final date = DateFormat.yMMMd(Localizations.localeOf(context).toString());
    String day(DateTime? value) => value == null ? '' : date.format(value);

    return switch (ref.watch(invitationsProvider)) {
      AsyncError(:final error) => FailureView(
        error: error,
        onRetry: controller.reload,
      ),
      AsyncValue(:final value?) => RefreshIndicator(
        onRefresh: controller.reload,
        child: value.isEmpty
            ? ListView(
                padding: const EdgeInsets.all(24),
                children: [
                  Text(l10n.invitationsNone, textAlign: TextAlign.center),
                ],
              )
            : ListView(
                padding: const EdgeInsets.only(bottom: 88),
                children: [
                  for (final invitation in value)
                    ListTile(
                      leading: Icon(switch (invitation.status) {
                        InvitationStatus.pending => Icons.schedule_send,
                        InvitationStatus.accepted => Icons.how_to_reg_outlined,
                        InvitationStatus.expired => Icons.timer_off_outlined,
                        InvitationStatus.cancelled => Icons.cancel_outlined,
                      }),
                      title: Text(invitation.email),
                      subtitle: Text(switch (invitation.status) {
                        InvitationStatus.pending => l10n.invitationPending(
                          day(invitation.expires),
                        ),
                        InvitationStatus.accepted => l10n.invitationAccepted(
                          day(invitation.created),
                        ),
                        InvitationStatus.expired => l10n.invitationExpired(
                          day(invitation.expires),
                        ),
                        InvitationStatus.cancelled => l10n.invitationCancelled(
                          day(invitation.created),
                        ),
                      }),
                      trailing: invitation.isOpen
                          ? PopupMenuButton<_InvitationAction>(
                              tooltip: l10n.invitationActions(invitation.email),
                              onSelected: (action) =>
                                  _act(context, ref, invitation, action),
                              itemBuilder: (context) => [
                                PopupMenuItem(
                                  value: _InvitationAction.resend,
                                  child: Text(l10n.invitationResend),
                                ),
                                PopupMenuItem(
                                  value: _InvitationAction.cancel,
                                  child: Text(l10n.invitationCancel),
                                ),
                              ],
                            )
                          : null,
                    ),
                ],
              ),
      ),
      _ => const Center(child: CircularProgressIndicator()),
    };
  }
}
