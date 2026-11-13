import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../ingest/parser.dart';
import '../l10n/app_localizations.dart';
import '../models/account.dart';
import '../state/providers.dart';
import '../theme/app_theme.dart';

/// Folds [account] into another account at the same bank, for two accounts
/// that are one card. Asks which, then confirms, since it cannot be undone;
/// afterwards the screen shows the account it became.
Future<void> mergeAccount(
    BuildContext context, WidgetRef ref, Account account) async {
  final l10n = AppLocalizations.of(context);
  final messenger = ScaffoldMessenger.of(context);
  final refresh = editRefresher(ref);
  final c = context.rook;
  final candidates = [
    for (final a in ref.read(accountsProvider).valueOrNull ?? const <Account>[])
      if (a.id != account.id && a.institution == account.institution) a
  ];
  if (candidates.isEmpty) {
    messenger.showSnackBar(SnackBar(
        content: Text(l10n
            .accountMergeNone(institutionDisplayName(account.institution)))));
    return;
  }

  final target = await showDialog<Account>(
    context: context,
    builder: (context) => SimpleDialog(
      backgroundColor: c.ink2,
      title: Text(l10n.accountMergePick(account.displayName)),
      children: [
        for (final a in candidates)
          SimpleDialogOption(
            onPressed: () => Navigator.of(context).pop(a),
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
            child: Text(a.displayName, style: const TextStyle(fontSize: 15)),
          ),
      ],
    ),
  );
  if (target == null || !context.mounted) return;

  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      backgroundColor: c.ink2,
      title: Text(l10n.accountMergeConfirmTitle(target.displayName)),
      content: Text(
          l10n.accountMergeConfirmBody(account.displayName, target.displayName),
          style: TextStyle(color: c.text2, height: 1.45)),
      actions: [
        TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.actionCancel)),
        FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.accountMergeAction)),
      ],
    ),
  );
  if (confirmed != true || !context.mounted) return;

  try {
    final repo = await ref.read(repositoryProvider.future);
    repo.mergeAccounts(account.id, target.id);
    await refresh();
    if (context.mounted) context.pushReplacement('/account/${target.id}');
    messenger.showSnackBar(
        SnackBar(content: Text(l10n.accountMerged(target.displayName))));
  } catch (_) {
    messenger.showSnackBar(SnackBar(content: Text(l10n.errorGeneric)));
  }
}
