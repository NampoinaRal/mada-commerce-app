import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../l10n/app_localizations.dart';
import '../../application/auth/sessions_controller.dart';
import '../../data/api/api_exception.dart';
import '../../data/auth/auth_api.dart';
import '../error_messages.dart';

/// The sessions of the member, one per device, with the closing of those of
/// other devices.
class SessionsScreen extends ConsumerWidget {
  /// Creates the screen.
  const SessionsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final sessions = ref.watch(sessionsProvider);

    return Scaffold(
      appBar: AppBar(title: Text(l10n.sessionsTitle)),
      body: switch (sessions) {
        AsyncData(:final value) => _SessionList(value),
        AsyncError(:final error) => _Failure(error),
        _ => const Center(child: CircularProgressIndicator()),
      },
    );
  }
}

class _SessionList extends ConsumerWidget {
  const _SessionList(this.sessions);

  final List<MobileSession> sessions;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final hasOthers = sessions.any((session) => !session.isCurrent);

    return RefreshIndicator(
      onRefresh: () => ref.read(sessionsProvider.notifier).reload(),
      child: ListView(
        padding: const EdgeInsets.symmetric(vertical: 16),
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(l10n.sessionsIntro),
          ),
          const SizedBox(height: 8),
          for (final session in sessions) _SessionTile(session),
          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: hasOthers
                ? OutlinedButton(
                    onPressed: () => _closeOthers(context, ref),
                    child: Text(l10n.sessionsCloseOthers),
                  )
                : Text(l10n.sessionsOnlyThisDevice),
          ),
        ],
      ),
    );
  }

  Future<void> _closeOthers(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await _confirm(
      context,
      title: l10n.sessionsCloseOthersTitle,
      body: l10n.sessionsCloseOthersBody,
      action: l10n.sessionsCloseOthers,
    );
    if (confirmed && context.mounted) {
      await _run(
        context,
        () => ref.read(sessionsProvider.notifier).revokeOthers(),
        l10n.sessionsOthersClosed,
      );
    }
  }
}

class _SessionTile extends ConsumerWidget {
  const _SessionTile(this.session);

  final MobileSession session;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final locale = Localizations.localeOf(context).toString();
    final date = DateFormat.yMMMd(locale).add_Hm();
    final name = session.deviceName.isEmpty
        ? l10n.sessionsUnknownDevice
        : session.deviceName;

    return ListTile(
      leading: Icon(switch (session.deviceType) {
        DeviceType.android => Icons.android,
        DeviceType.ios => Icons.phone_iphone,
        DeviceType.other => Icons.devices_other,
      }),
      title: Text(name),
      subtitle: Text(
        [
          if (session.isCurrent) l10n.sessionsThisDevice,
          l10n.sessionsLastUsed(date.format(session.lastActivityAt.toLocal())),
          l10n.sessionsSince(date.format(session.createdAt.toLocal())),
        ].join('\n'),
      ),
      isThreeLine: true,
      trailing: session.isCurrent
          ? null
          : IconButton(
              icon: const Icon(Icons.close),
              tooltip: l10n.sessionsCloseNamed(name),
              onPressed: () => _close(context, ref, name),
            ),
    );
  }

  Future<void> _close(BuildContext context, WidgetRef ref, String name) async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await _confirm(
      context,
      title: l10n.sessionsCloseTitle,
      body: l10n.sessionsCloseBody(name),
      action: l10n.sessionsClose,
    );
    if (confirmed && context.mounted) {
      await _run(
        context,
        () => ref.read(sessionsProvider.notifier).revoke(session.id),
        l10n.sessionsClosed,
      );
    }
  }
}

class _Failure extends ConsumerWidget {
  const _Failure(this.error);

  final Object error;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              error is ApiException
                  ? apiErrorMessage(l10n, error as ApiException)
                  : l10n.errorUnknown,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: () => ref.invalidate(sessionsProvider),
              child: Text(l10n.retry),
            ),
          ],
        ),
      ),
    );
  }
}

Future<bool> _confirm(
  BuildContext context, {
  required String title,
  required String body,
  required String action,
}) async {
  final l10n = AppLocalizations.of(context);
  return await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(title),
          content: Text(body),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: Text(l10n.cancel),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(action),
            ),
          ],
        ),
      ) ??
      false;
}

/// Runs an action, then tells its result.
Future<void> _run(
  BuildContext context,
  Future<void> Function() action,
  String done,
) async {
  final messenger = ScaffoldMessenger.of(context);
  final l10n = AppLocalizations.of(context);
  try {
    await action();
    messenger.showSnackBar(SnackBar(content: Text(done)));
  } on ApiException catch (error) {
    messenger.showSnackBar(
      SnackBar(content: Text(apiErrorMessage(l10n, error))),
    );
  }
}
