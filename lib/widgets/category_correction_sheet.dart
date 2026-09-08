import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import '../models/category.dart';
import '../models/transaction.dart';
import '../theme/app_theme.dart';
import '../util/category_labels.dart';

/// What the correction sheet returns: the chosen category and whether to
/// remember it for every transaction of this merchant.
class CategoryCorrection {
  const CategoryCorrection(this.category, this.applyToMerchant);
  final Category category;
  final bool applyToMerchant;
}

/// Correcting a category is not editing one row: with the toggle on it writes a
/// permanent merchant override that beats the rule table and re-categorizes
/// history. The sheet makes that legible. The raw descriptor is shown so a
/// mis-normalization is visible here rather than nowhere, and transfer and
/// unattributed are never offered because the matcher and reconciler assign
/// them, not the person.
class CategoryCorrectionSheet extends StatefulWidget {
  const CategoryCorrectionSheet({
    super.key,
    required this.txn,
    required this.merchantCount,
  });

  final LedgerTransaction txn;

  /// How many transactions carry this merchant, for the blast-radius line.
  final int merchantCount;

  @override
  State<CategoryCorrectionSheet> createState() =>
      _CategoryCorrectionSheetState();
}

class _CategoryCorrectionSheetState extends State<CategoryCorrectionSheet> {
  late Category _selected;
  late bool _applyToMerchant;

  Category? get _current => Category.fromSlug(widget.txn.category);
  String? get _merchant => widget.txn.merchant;

  @override
  void initState() {
    super.initState();
    _selected = _current ?? Category.entertainment;
    _applyToMerchant = _merchant != null && _merchant!.isNotEmpty;
  }

  void _save() {
    Navigator.of(context)
        .pop(CategoryCorrection(_selected, _applyToMerchant && _merchant != null));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final c = context.rook;
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    final title = widget.txn.merchantDisplay ?? categoryLabel(l10n, widget.txn.category);
    final showRaw = widget.txn.merchantRaw != null &&
        widget.txn.merchantRaw != widget.txn.merchant;
    final defaulted = widget.txn.isDefaultedCategory;

    return Padding(
      padding: EdgeInsets.fromLTRB(20, 4, 20, 20 + bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: theme.textTheme.titleMedium),
          if (showRaw) ...[
            const SizedBox(height: 2),
            Text(widget.txn.merchantRaw!,
                style: rookNum(size: 11, color: c.text3)),
          ],
          const SizedBox(height: 4),
          Text(
            l10n.correctionCurrentLabel(categoryName(l10n, _current ?? Category.entertainment)),
            style: TextStyle(fontSize: 12, color: c.text3),
          ),
          if (defaulted)
            Text(l10n.categoryFrom,
                style: TextStyle(
                    fontSize: 12,
                    color: c.uncertain,
                    fontStyle: FontStyle.italic)),
          const SizedBox(height: 18),
          for (final cat in Category.selectable)
            _CategoryOption(
              label: categoryName(l10n, cat),
              selected: cat == _selected,
              isCurrent: cat == _current,
              currentTag: l10n.correctionCurrentTag,
              onTap: () => setState(() => _selected = cat),
            ),
          if (_merchant != null && _merchant!.isNotEmpty) ...[
            const SizedBox(height: 18),
            _RememberToggle(
              merchant: _merchant!,
              count: widget.merchantCount,
              value: _applyToMerchant,
              onChanged: (v) => setState(() => _applyToMerchant = v),
            ),
          ],
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: FilledButton(
                    onPressed: _save, child: Text(l10n.actionSave)),
              ),
              const SizedBox(width: 8),
              OutlinedButton(
                  onPressed: () => Navigator.of(context).pop(),
                  child: Text(l10n.actionCancel)),
            ],
          ),
        ],
      ),
    );
  }
}

class _CategoryOption extends StatelessWidget {
  const _CategoryOption({
    required this.label,
    required this.selected,
    required this.isCurrent,
    required this.currentTag,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final bool isCurrent;
  final String currentTag;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = context.rook;
    return InkWell(
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 48),
        margin: const EdgeInsets.only(bottom: 1),
        padding: const EdgeInsets.fromLTRB(11, 10, 4, 10),
        decoration: BoxDecoration(
          color: selected ? c.ink3 : Colors.transparent,
          border: Border(
            left: BorderSide(color: selected ? c.bone : c.line, width: 2),
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(label,
                  style: TextStyle(
                      fontSize: 14, color: selected ? c.bone : c.text2)),
            ),
            if (isCurrent)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Text(currentTag,
                    style: TextStyle(fontSize: 11, color: c.text3)),
              ),
            if (selected) Icon(Icons.check, size: 16, color: c.bone),
          ],
        ),
      ),
    );
  }
}

class _RememberToggle extends StatelessWidget {
  const _RememberToggle({
    required this.merchant,
    required this.count,
    required this.value,
    required this.onChanged,
  });

  final String merchant;
  final int count;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final c = context.rook;
    return Container(
      padding: const EdgeInsets.fromLTRB(11, 10, 8, 10),
      decoration: BoxDecoration(
        color: c.ink1,
        border: Border(left: BorderSide(color: c.lineStrong, width: 2)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l10n.correctionRemember(merchant),
                    style: const TextStyle(fontSize: 13)),
                const SizedBox(height: 2),
                Text(l10n.correctionBlastRadius(count),
                    style: TextStyle(
                        fontSize: 12, color: c.text3, height: 1.45)),
              ],
            ),
          ),
          Switch(value: value, onChanged: onChanged),
        ],
      ),
    );
  }
}
