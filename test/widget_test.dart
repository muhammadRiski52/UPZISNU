import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:ezakatnu/main.dart';

void main() {
  testWidgets('EZakatNU builds the application shell',
      (WidgetTester tester) async {
    await tester.pumpWidget(const EZakatNU());
    await tester.pump();

    expect(find.byType(EZakatNU), findsOneWidget);
    expect(find.byType(MaterialApp), findsOneWidget);
  });
}
