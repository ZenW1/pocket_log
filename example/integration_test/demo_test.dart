// Drives the example app through a short tour of pocket_log, paced for a
// screen recording. Used to make the README demo:
//
//   flutter test integration_test/demo_test.dart -d <simulator id>
//
// Each `DEMO_SHOT <name>` line printed is a moment worth a screenshot.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:pocket_log/pocket_log.dart';
import 'package:pocket_log_example/main.dart' as app;

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets('demo tour', (tester) async {
    Future<void> wait(int ms) async {
      final end = DateTime.now().add(Duration(milliseconds: ms));
      while (DateTime.now().isBefore(end)) {
        await tester.pump(const Duration(milliseconds: 16));
      }
    }

    Future<void> shot(String name) async {
      // ignore: avoid_print
      print('DEMO_SHOT $name');
      await wait(1200);
    }

    Future<void> tap(Finder finder, {int after = 700}) async {
      await tester.ensureVisible(finder);
      await wait(150);
      await tester.tap(finder);
      await wait(after);
    }

    Future<void> back() => tap(find.byType(BackButton).last);

    // No DEBUG ribbon in the recording.
    WidgetsApp.debugAllowBannerOverride = false;
    app.main();
    await wait(2500);
    await shot('01_app');

    // Make some traffic: a success, a 404, a POST with secrets, GraphQL,
    // and console lines at each level.
    await tap(find.text('GET /posts/1'), after: 500);
    await tap(find.text('GET a 404'), after: 500);
    await tap(find.textContaining('POST with secrets'), after: 500);
    await tap(find.text('GraphQL query'), after: 500);
    await tap(find.text('Log at each level'), after: 1500);

    // Open the panel from the floating button.
    await tap(find.byIcon(Icons.bug_report), after: 1200);
    await shot('02_panel');

    // Network log, then one request's details.
    await tap(find.text('Network'), after: 1500);
    await shot('03_network');
    await tap(find.textContaining('typicode.com/posts/1').first, after: 1500);
    await shot('04_detail');
    await tester.drag(find.byType(CustomScrollView).last, const Offset(0, -400));
    await wait(1500);
    await back();
    await back();

    // Console with levels and tags.
    await tap(find.text('Console'), after: 1500);
    await shot('05_console');
    await back();

    // Simulate: go offline, then make a request from the app.
    await tap(find.text('Simulate'), after: 1200);
    await tap(find.text('Offline'), after: 1000);
    await shot('06_simulate');
    PocketLog.instance.close();
    await wait(1000);
    await tap(find.text('GET /posts/1'), after: 1500);
    PocketLog.instance.open(feature: PocketLogFeature.network);
    await wait(1500);
    await shot('07_offline');

    PocketLog.instance.network.simulator.offline.value = false;
    PocketLog.instance.close();
    await wait(1500);
  });
}
