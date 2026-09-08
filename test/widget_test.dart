import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:rook/main.dart';

void main() {
  testWidgets('app builds and shows the bottom navigation',
      (WidgetTester tester) async {
    await tester.pumpWidget(const ProviderScope(child: LedgerApp()));
    // A single pump renders the first frame. The data providers may fail in a
    // test with no platform channels, but their errors are handled by the
    // screens, so the navigation shell still builds.
    await tester.pump();

    expect(find.byType(NavigationBar), findsOneWidget);
  });
}
