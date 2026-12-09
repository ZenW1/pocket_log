import 'package:flutter/widgets.dart';
import 'package:pocket_log/pocket_log.dart';
import 'package:flutter_test/flutter_test.dart';

class _Page extends Route<void> {
  _Page(String name) : super(settings: RouteSettings(name: name));
}

class _Dialog extends PopupRoute<void> {
  _Dialog() : super(settings: const RouteSettings(name: 'dialog'));

  @override
  Color? get barrierColor => null;
  @override
  bool get barrierDismissible => true;
  @override
  String? get barrierLabel => null;
  @override
  Duration get transitionDuration => Duration.zero;
  @override
  Widget buildPage(context, animation, secondaryAnimation) => const SizedBox();
}

void main() {
  group('PocketLogConsole', () {
    test('keeps the newest line first and trims the oldest', () {
      final console = PocketLog(maxConsoleEntries: 2).console;
      console
        ..log('one')
        ..log('two')
        ..log('three', isError: true);
      expect(console.entries.items.map((e) => e.message), ['three', 'two']);
      expect(console.entries[0].isError, isTrue);
    });

    test('mirrors debugPrint until restored, and still forwards it', () {
      final console = PocketLog().console;
      final forwarded = <String?>[];
      final original = debugPrint;
      debugPrint = (message, {wrapWidth}) => forwarded.add(message);
      addTearDown(() {
        console.restore();
        debugPrint = original;
      });

      console.captureDebugPrint();
      debugPrint('hello');
      expect(console.entries.items.single.message, 'hello');
      expect(forwarded, ['hello']);

      console.restore();
      debugPrint('after');
      expect(console.entries.length, 1);
      expect(forwarded, ['hello', 'after']);
    });

    test('logs Flutter errors and hands them on', () {
      final console = PocketLog().console;
      final original = FlutterError.onError;
      final handed = <FlutterErrorDetails>[];
      FlutterError.onError = handed.add;
      addTearDown(() {
        console.restore();
        FlutterError.onError = original;
      });

      console.captureErrors();
      FlutterError.onError!(
        FlutterErrorDetails(exception: StateError('boom')),
      );
      expect(console.entries[0].isError, isTrue);
      expect(console.entries[0].message, contains('boom'));
      expect(handed, hasLength(1));
    });
  });

  group('PocketLogNavigatorObserver', () {
    test('tracks push, pop, replace and remove', () {
      final observer = PocketLogNavigatorObserver();
      final home = _Page('home');
      final detail = _Page('detail');
      final settings = _Page('settings');

      observer
        ..didPush(home, null)
        ..didPush(detail, home);
      expect(observer.routes.items, [home, detail]);

      observer.didReplace(newRoute: settings, oldRoute: detail);
      expect(observer.routes.items, [home, settings]);

      observer.didPop(settings, home);
      expect(observer.routes.items, [home]);

      observer.didRemove(home, null);
      expect(observer.routes.isEmpty, isTrue);
    });

    test('names the page under a dialog as the current page', () {
      final observer = PocketLogNavigatorObserver();
      observer
        ..didPush(_Page('home'), null)
        ..didPush(_Dialog(), null);
      expect(observer.currentPageLabel, 'home');
      expect(observer.isOverlayRoute(observer.currentRoute!), isTrue);
    });

    test('uses the custom label when it gives one', () {
      final observer = PocketLogNavigatorObserver(
        routeLabel: (route) =>
            route.settings.name == 'home' ? 'HomeScreen' : null,
      );
      observer
        ..didPush(_Page('home'), null)
        ..didPush(_Page('other'), null);
      expect(observer.labelOf(observer.routes[0]), 'HomeScreen');
      expect(observer.labelOf(observer.routes[1]), 'other');
    });
  });
}
