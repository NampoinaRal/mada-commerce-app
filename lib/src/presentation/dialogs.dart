import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../data/api/api_exception.dart';
import 'error_messages.dart';

/// Asks the member to confirm [action]; returns whether they did.
Future<bool> confirm(
  BuildContext context, {
  required String title,
  required String body,
  required String action,
}) async {
  final l10n = AppLocalizations.of(context);
  final confirmed = await showDialog<bool>(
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
  );
  return confirmed == true;
}

/// Tells that what the member edits changed on another device, and asks
/// whether to reload it.
Future<bool> confirmReload(BuildContext context) {
  final l10n = AppLocalizations.of(context);
  return confirm(
    context,
    title: l10n.changedElsewhereTitle,
    body: l10n.changedElsewhereBody,
    action: l10n.productReload,
  );
}

/// Asks the member for a name; returns it, or null when they cancel.
///
/// [message] explains the question above the field. [check] returns the
/// error of a text that cannot be sent, or null.
Future<String?> askText(
  BuildContext context, {
  required String title,
  required String label,
  required String action,
  String initial = '',
  String? message,
  TextInputType keyboardType = TextInputType.text,
  String? Function(String text)? check,
}) => showDialog<String>(
  context: context,
  builder: (context) => _TextDialog(
    title: title,
    label: label,
    action: action,
    initial: initial,
    message: message,
    keyboardType: keyboardType,
    check: check,
  ),
);

class _TextDialog extends StatefulWidget {
  const _TextDialog({
    required this.title,
    required this.label,
    required this.action,
    required this.initial,
    this.message,
    this.keyboardType = TextInputType.text,
    this.check,
  });

  final String title;
  final String label;
  final String action;
  final String initial;
  final String? message;
  final TextInputType keyboardType;
  final String? Function(String text)? check;

  @override
  State<_TextDialog> createState() => _TextDialogState();
}

class _TextDialogState extends State<_TextDialog> {
  late final _text = TextEditingController(text: widget.initial);
  String? _error;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _submit() {
    final text = _text.text.trim();
    if (text.isEmpty) {
      return;
    }
    final error = widget.check?.call(text);
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    Navigator.pop(context, text);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(widget.title),
      // Scrolls when large text makes the explanation taller than the
      // dialog.
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (widget.message case final message?) ...[
              Text(message),
              const SizedBox(height: 16),
            ],
            TextField(
              controller: _text,
              autofocus: true,
              keyboardType: widget.keyboardType,
              textCapitalization: widget.keyboardType == TextInputType.text
                  ? TextCapitalization.sentences
                  : TextCapitalization.none,
              autocorrect: widget.keyboardType == TextInputType.text,
              decoration: InputDecoration(
                labelText: widget.label,
                errorText: _error,
                errorMaxLines: 3,
              ),
              onChanged: (_) {
                if (_error != null) {
                  setState(() => _error = null);
                }
              },
              onSubmitted: (_) => _submit(),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
        TextButton(onPressed: _submit, child: Text(widget.action)),
      ],
    );
  }
}

/// Shows [message] at the bottom of the screen, in place of the previous
/// one: messages answer the last action.
void showMessage(BuildContext context, String message) =>
    showMessageWith(ScaffoldMessenger.of(context), message);

/// [showMessage] with a messenger read before an asynchronous gap.
void showMessageWith(ScaffoldMessengerState messenger, String message) =>
    messenger
      ..removeCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));

/// Message of a failed request, in the language of the app when it knows
/// the failure.
String failureMessage(AppLocalizations l10n, Object error) =>
    error is ApiException ? apiErrorMessage(l10n, error) : l10n.errorUnknown;

/// Screen body of a failed read, with a button to try again.
class FailureView extends StatelessWidget {
  const FailureView({super.key, required this.error, required this.onRetry});

  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(failureMessage(l10n, error), textAlign: TextAlign.center),
            const SizedBox(height: 16),
            FilledButton(onPressed: onRetry, child: Text(l10n.retry)),
          ],
        ),
      ),
    );
  }
}

/// The main button of a form, across the bottom of the screen: it fits any
/// text size and stays in reach of the thumb.
class SaveBar extends StatelessWidget {
  const SaveBar({super.key, required this.label, required this.onPressed});

  final String label;

  /// Null while the form cannot be sent.
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: FilledButton(onPressed: onPressed, child: Text(label)),
    ),
  );
}
