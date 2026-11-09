import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n/app_localizations.dart';
import '../models/account.dart';
import '../state/providers.dart';
import '../theme/app_theme.dart';

/// Asks for a new name for [account] and saves it, so an auto-created name
/// ("Capital One ••1234") can become whatever the person calls the card.
Future<void> renameAccount(
    BuildContext context, WidgetRef ref, Account account) async {
  final l10n = AppLocalizations.of(context);
  final refresh = editRefresher(ref);
  final controller = TextEditingController(text: account.displayName);
  final name = await showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      backgroundColor: context.rook.ink2,
      title: Text(l10n.accountRename),
      content: TextField(
        controller: controller,
        autofocus: true,
        textCapitalization: TextCapitalization.words,
        decoration: const InputDecoration(
            filled: false, border: OutlineInputBorder(), isDense: true),
        onSubmitted: (v) => Navigator.of(context).pop(v.trim()),
      ),
      actions: [
        TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(l10n.actionCancel)),
        FilledButton(
            onPressed: () => Navigator.of(context).pop(controller.text.trim()),
            child: Text(l10n.actionSave)),
      ],
    ),
  );
  if (name == null || name.isEmpty || name == account.displayName) return;
  final repo = await ref.read(repositoryProvider.future);
  repo.renameAccount(account.id, name);
  await refresh();
}
