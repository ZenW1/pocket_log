// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pocket_log/pocket_log.dart';
import 'package:pocket_log_example/main.dart';

void main() {
  testWidgets('the example starts with the tool button showing', (
    tester,
  ) async {
    await tester.pumpWidget(const ExampleApp());
    expect(find.text('GET /posts/1'), findsOneWidget);
    expect(find.byIcon(Icons.bug_report), findsOneWidget);

    PocketLog.instance.open(feature: PocketLogFeature.simulate);
    await tester.pumpAndSettle();
    expect(find.text('Simulate Network'), findsOneWidget);
  });
}
