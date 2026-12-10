import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../l10n/app_localizations.dart';
import '../../application/auth/auth_controller.dart';
import '../../application/auth/auth_state.dart';
import '../../data/api/api_exception.dart';
import '../../data/auth/member.dart';
import '../routes.dart';

/// Home of a signed-in member.
class HomeScreen extends ConsumerWidget {
  /// Creates the screen.
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final state = ref.watch(authControllerProvider).value;
    if (state is! SignedIn) {
      return const Scaffold();
    }
    final member = state.member;
    final shop = state.connection.site.host;

    return Scaffold(
      appBar: AppBar(title: Text(l10n.appTitle)),
      body: ListView(
        padding: const EdgeInsets.symmetric(vertical: 16),
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  l10n.homeGreeting(member.name),
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 4),
                Text(
                  member.role == MemberRole.owner
                      ? l10n.homeRoleOwner(shop)
                      : l10n.homeRoleCollaborator(shop),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          const Divider(),
          if (member.can(Capability.manageCatalog))
            ListTile(
              leading: const Icon(Icons.inventory_2_outlined),
              title: Text(l10n.homeProducts),
              subtitle: Text(l10n.homeProductsHint),
              onTap: () => context.push(Routes.products),
            ),
          if (member.can(Capability.manageCatalog)) ...[
            ListTile(
              leading: const Icon(Icons.folder_outlined),
              title: Text(l10n.homeCategories),
              subtitle: Text(l10n.homeCategoriesHint),
              onTap: () => context.push(Routes.categories),
            ),
            ListTile(
              leading: const Icon(Icons.tune),
              title: Text(l10n.homeAttributes),
              subtitle: Text(l10n.homeAttributesHint),
              onTap: () => context.push(Routes.attributes),
            ),
          ],
          if (member.can(Capability.manageMedia))
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: Text(l10n.homeImages),
              subtitle: Text(l10n.homeImagesHint),
              onTap: () => context.push(Routes.images),
            ),
          if (member.can(Capability.manageSettings))
            ListTile(
              leading: const Icon(Icons.storefront_outlined),
              title: Text(l10n.homeSettings),
              subtitle: Text(l10n.homeSettingsHint),
              onTap: () => context.push(Routes.settings),
            ),
          if (member.can(Capability.manageMembers))
            ListTile(
              leading: const Icon(Icons.group_outlined),
              title: Text(l10n.homeMembers),
              subtitle: Text(l10n.homeMembersHint),
              onTap: () => context.push(Routes.members),
            ),
          ListTile(
            leading: const Icon(Icons.devices_outlined),
            title: Text(l10n.homeSessions),
            subtitle: Text(l10n.homeSessionsHint),
            onTap: () => context.push(Routes.sessions),
          ),
          ListTile(
            leading: const Icon(Icons.logout),
            title: Text(l10n.homeSignOut),
            onTap: () => signOut(context, ref),
          ),
        ],
      ),
    );
  }
}

/// Signs the member out, asking first when the shop cannot be reached.
Future<void> signOut(BuildContext context, WidgetRef ref) async {
  final controller = ref.read(authControllerProvider.notifier);
  try {
    await controller.signOut();
  } on ApiException {
    if (!context.mounted) {
      return;
    }
    final l10n = AppLocalizations.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.signOutOfflineTitle),
        content: Text(l10n.signOutOfflineBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.cancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l10n.signOutOfflineConfirm),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await controller.signOut(evenOffline: true);
    }
  }
}
