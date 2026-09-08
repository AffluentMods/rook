import 'package:flutter/material.dart';

/// Makes a single child fill the viewport and still be vertically scrollable,
/// so a centered empty or error state can sit inside a RefreshIndicator and
/// respond to a pull to refresh.
class ScrollFill extends StatelessWidget {
  const ScrollFill({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        return SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: child,
          ),
        );
      },
    );
  }
}
