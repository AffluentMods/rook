import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// A section label: lowercase, tracked out, muted. Always lowercase per the
/// design system, never title case.
class SectionLabel extends StatelessWidget {
  const SectionLabel(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text.toLowerCase(),
      style: TextStyle(
        fontSize: 11,
        color: context.rook.text3,
        letterSpacing: 0.55,
      ),
    );
  }
}
