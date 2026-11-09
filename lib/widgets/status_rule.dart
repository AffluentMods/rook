import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// The certainty system. The left border of a row encodes one of these, and it
/// is the only colored border allowed in the app.
enum RowStatus {
  confirmed,
  provisional,
  inflow,
  unattributed,
  transfer,
  broken,
  neutral,
}

Color _ruleColor(BuildContext context, RowStatus status) {
  final c = context.rook;
  switch (status) {
    case RowStatus.confirmed:
      return c.bone;
    case RowStatus.provisional:
      return c.text3;
    case RowStatus.inflow:
      return c.inflow;
    case RowStatus.unattributed:
      return c.uncertain;
    case RowStatus.transfer:
      return c.lineStrong;
    case RowStatus.broken:
      return c.broken;
    case RowStatus.neutral:
      return c.lineStrong;
  }
}

/// A left status rule with square corners. The provisional variant is dashed;
/// everything else is solid. Corners are square on purpose: a rounded corner on
/// a single-sided border renders as a defect.
class StatusRule extends StatelessWidget {
  const StatusRule({
    super.key,
    required this.status,
    required this.child,
    this.padding = const EdgeInsets.fromLTRB(11, 9, 0, 9),
    this.background,
    this.onTap,
    this.onLongPress,
  });

  final RowStatus status;
  final Widget child;
  final EdgeInsets padding;
  final Color? background;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    // Painted in front of the child: a row with its own background (a banner,
    // a queue card) would otherwise cover its own rule.
    final content = CustomPaint(
      foregroundPainter: _LeftRulePainter(
        color: _ruleColor(context, status),
        dashed: status == RowStatus.provisional,
      ),
      child: Container(
        padding: padding,
        color: background,
        child: child,
      ),
    );
    if (onTap == null && onLongPress == null) return content;
    return InkWell(onTap: onTap, onLongPress: onLongPress, child: content);
  }
}

class _LeftRulePainter extends CustomPainter {
  _LeftRulePainter({required this.color, required this.dashed});

  final Color color;
  final bool dashed;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.butt;
    const x = 1.0;
    if (!dashed) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
      return;
    }
    const dash = 3.0;
    const gap = 3.0;
    var y = 0.0;
    while (y < size.height) {
      canvas.drawLine(Offset(x, y), Offset(x, (y + dash).clamp(0, size.height)),
          paint);
      y += dash + gap;
    }
  }

  @override
  bool shouldRepaint(_LeftRulePainter old) =>
      old.color != color || old.dashed != dashed;
}
