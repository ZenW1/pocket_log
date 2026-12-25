import 'dart:async';
import 'dart:math' as math;

import 'package:back_button_interceptor/back_button_interceptor.dart';
import 'package:flutter/foundation.dart' show listEquals;
// Kept on flutter/material (not material_ui) so the package supports
// Flutter releases before 3.47.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../pocket_log_controller.dart';
import 'pocket_log_item.dart';
import 'pocket_log_strings.dart';
import 'pocket_log_style.dart';
import 'pages/home_page.dart';
import 'widgets/pocket_log_scope.dart';
import 'widgets/pocket_log_button.dart';

/// Puts the debug tool's floating button over your app.
///
/// It needs nothing from the app — no context, navigator, theme or
/// localizations — so it works wherever it is placed:
///
/// ```dart
/// // In the app's builder: MaterialApp, GetMaterialApp, MaterialApp.router…
/// builder: (context, child) => PocketLogOverlay(child: child!),
///
/// // Or around the whole app.
/// runApp(PocketLogOverlay(child: const MyApp()));
/// ```
///
/// Register [PocketLog.navigatorObserver] with the app as well, for the
/// Routes page and for naming the screen behind each request.
///
/// While disabled it draws nothing. It can be flipped at runtime, through
/// [enabled] or [PocketLog.enabled], without disturbing the app beneath it.
class PocketLogOverlay extends StatefulWidget {
  /// Puts the tool's button over [child]; every other argument is optional.
  const PocketLogOverlay({
    super.key,
    required this.child,
    this.enabled,
    this.tool,
    this.items = const [],
    this.features = PocketLogFeature.values,
    this.appInfo,
    this.title,
    this.strings = const PocketLogStrings(),
    this.style = const PocketLogStyle(),
    this.shortcuts = defaultShortcuts,
  });

  /// Ctrl+Shift+D, or ⌘⇧D on a Mac, toggles the panel from a hardware
  /// keyboard: desktop, the web, a simulator.
  static const defaultShortcuts = <ShortcutActivator>[
    SingleActivator(LogicalKeyboardKey.keyD, control: true, shift: true),
    SingleActivator(LogicalKeyboardKey.keyD, meta: true, shift: true),
  ];

  /// The app the button floats over.
  final Widget child;

  /// Whether the tool shows. When omitted, follows [PocketLog.enabled], which
  /// also controls recording; prefer that switch, so logging stops in builds
  /// where the tool is hidden.
  final bool? enabled;

  /// The tool to show; [PocketLog.instance] when omitted.
  final PocketLog? tool;

  /// Your own tools, placed after the built-in ones.
  final List<PocketLogItem> items;

  /// Which built-in tools to show, in order.
  final List<PocketLogFeature> features;

  /// Read each time App Info opens: version, flavor, user id, base URL —
  /// whatever helps a bug report. Values pass through the tool's sanitizer.
  final Map<String, Object?> Function()? appInfo;

  /// The heading of the panel's home page.
  final String? title;

  /// The panel's text; English by default. See [PocketLogStrings].
  final PocketLogStrings strings;

  /// How the button and panel look. See [PocketLogStyle].
  final PocketLogStyle style;

  /// Keys that toggle the panel. Escape steps back inside it. Pass an empty
  /// list to turn the toggle off.
  final List<ShortcutActivator> shortcuts;

  @override
  State<PocketLogOverlay> createState() => _PocketLogOverlayState();
}

class _PocketLogOverlayState extends State<PocketLogOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _animation = AnimationController(
    vsync: this,
    duration: widget.style.animationDuration,
  );
  late PocketLog _tool = widget.tool ?? PocketLog.instance;

  /// Whether the panel is in the tree: while open, and while sliding out.
  bool _panelMounted = false;

  // The sheet compares snapSizes by identity and re-snaps on every change,
  // so the same list is reused while its values stay the same.
  List<double>? _snaps;
  ThemeData? _ownTheme;
  (Brightness, Color)? _ownThemeKey;

  bool get _isOwner => _tool.overlayOwner.value == this;
  bool get _enabled => widget.enabled ?? _tool.isEnabled.value;
  bool get _active => _enabled && _isOwner;
  late bool _wasEnabled = _enabled;

  @override
  void initState() {
    super.initState();
    _attach(_tool);
    BackButtonInterceptor.add(
      _onBack,
      zIndex: 10,
      name: 'pocket_log',
    );
    HardwareKeyboard.instance.addHandler(_onKey);
  }

  @override
  void didUpdateWidget(PocketLogOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    _animation.duration = widget.style.animationDuration;
    final tool = widget.tool ?? PocketLog.instance;
    if (tool != _tool) {
      _detach(_tool);
      _tool = tool;
      _attach(tool);
    } else {
      _syncEnabled();
    }
  }

  void _syncEnabled() {
    if (_enabled == _wasEnabled) return;
    _wasEnabled = _enabled;
    _enabled ? _claim() : _release(_tool);
  }

  void _onEnabledChanged() => setState(_syncEnabled);

  @override
  void dispose() {
    _detach(_tool);
    BackButtonInterceptor.remove(_onBack);
    HardwareKeyboard.instance.removeHandler(_onKey);
    _animation.dispose();
    super.dispose();
  }

  void _attach(PocketLog tool) {
    tool.overlayOwner.addListener(_onOwnerChanged);
    tool.isOpen.addListener(_onOpenChanged);
    tool.pageRequest.addListener(_onPageRequest);
    tool.isEnabled.addListener(_onEnabledChanged);
    _wasEnabled = _enabled;
    _claim();
    // Called from initState and didUpdateWidget, which build right after:
    // set the state directly rather than through setState.
    _panelMounted = tool.isOpen.value;
    _animation.value = tool.isOpen.value ? 1 : 0;
  }

  void _detach(PocketLog tool) {
    tool.overlayOwner.removeListener(_onOwnerChanged);
    tool.isOpen.removeListener(_onOpenChanged);
    tool.pageRequest.removeListener(_onPageRequest);
    tool.isEnabled.removeListener(_onEnabledChanged);
    _release(tool);
  }

  void _claim() {
    if (_enabled && _tool.overlayOwner.value == null) {
      _tool.overlayOwner.value = this;
    }
  }

  /// Hands the tool to the next overlay waiting for it, after this frame:
  /// they rebuild in response, which the framework forbids mid-teardown.
  void _release(PocketLog tool) {
    if (tool.overlayOwner.value != this) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (tool.overlayOwner.value == this) tool.overlayOwner.value = null;
    });
    WidgetsBinding.instance.scheduleFrame();
  }

  void _onOwnerChanged() {
    if (_tool.overlayOwner.value == null) _claim();
    if (mounted) setState(() {});
  }

  void _onOpenChanged() {
    if (_tool.isOpen.value) {
      if (!_panelMounted && mounted) setState(() => _panelMounted = true);
      _animation.forward();
    } else if (_panelMounted) {
      _animation.reverse().whenCompleteOrCancel(() {
        if (mounted && !_tool.isOpen.value) {
          setState(() => _panelMounted = false);
        }
      });
    }
  }

  void _onPageRequest() {
    final request = _tool.pageRequest.value;
    final navigator = _tool.panelNavigatorKey.currentState;
    if (request == null || navigator == null || !_isOwner) return;
    _tool.pageRequest.value = null;
    final builder = _builderFor(request);
    if (builder != null) {
      navigator.push(MaterialPageRoute<void>(builder: builder));
    }
  }

  WidgetBuilder? _builderFor(PocketLogPageRequest request) =>
      request.builder ??
      pocketLogFeatureItem(
        request.feature!,
        tool: _tool,
        appInfo: widget.appInfo,
        strings: widget.strings,
      )?.pageBuilder;

  /// Android's back button steps back inside the panel, then closes it,
  /// instead of popping the app's route underneath.
  FutureOr<bool> _onBack(bool stopDefaultButtonEvent, RouteInfo info) {
    if (!_active || !_tool.isOpen.value) return false;
    _stepBack();
    return true;
  }

  void _stepBack() {
    final navigator = _tool.panelNavigatorKey.currentState;
    if (navigator != null && navigator.canPop()) {
      navigator.pop();
    } else {
      _tool.close();
    }
  }

  bool _onKey(KeyEvent event) {
    if (!_active || event is! KeyDownEvent) return false;
    if (event.logicalKey == LogicalKeyboardKey.escape && _tool.isOpen.value) {
      // A focused menu, dialog or sheet closes itself on Escape; only step
      // back when nothing like that is in front.
      final focused = FocusManager.instance.primaryFocus?.context;
      final route = focused == null ? null : ModalRoute.of(focused);
      if (route is PopupRoute) return false;
      _stepBack();
      return true;
    }
    final keyboard = HardwareKeyboard.instance;
    if (widget.shortcuts.any((s) => s.accepts(event, keyboard))) {
      _tool.toggle();
      return true;
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    // The child keeps the same place in the tree whatever happens to the
    // tool, so turning it on, off or handing it over never rebuilds the app.
    return Stack(
      fit: StackFit.passthrough,
      textDirection: TextDirection.ltr,
      children: [
        widget.child,
        if (_active)
          Positioned.fill(
            child: _PocketLogEnvironment(
              theme: _theme,
              child: _buildLayer(),
            ),
          ),
      ],
    );
  }

  ThemeData? Function(BuildContext) get _theme => (context) {
        final style = widget.style;
        final Brightness brightness;
        switch (style.themeMode) {
          case PocketLogThemeMode.inherit:
            return style.theme;
          case PocketLogThemeMode.auto:
            if (style.theme case final theme?) return theme;
            brightness = _hostBrightness(context);
          case PocketLogThemeMode.light:
            brightness = Brightness.light;
          case PocketLogThemeMode.dark:
            brightness = Brightness.dark;
        }
        final key = (brightness, style.seedColor);
        if (_ownThemeKey != key) {
          _ownThemeKey = key;
          _ownTheme = ThemeData(
            colorSchemeSeed: style.seedColor,
            brightness: brightness,
          );
        }
        return _ownTheme;
      };

  /// The app's brightness: its theme's when it has one, otherwise the
  /// platform's (wrapped around the whole app, there is no theme above).
  static Brightness _hostBrightness(BuildContext context) {
    final theme = Theme.of(context);
    if (context.findAncestorWidgetOfExactType<Theme>() != null) {
      return theme.brightness;
    }
    return MediaQuery.maybePlatformBrightnessOf(context) ??
        View.of(context).platformDispatcher.platformBrightness;
  }

  Widget _buildLayer() {
    final tool = _tool;
    final style = widget.style;
    return ListenableBuilder(
      listenable: Listenable.merge([tool.isOpen, tool.isButtonVisible]),
      builder: (context, _) {
        final open = tool.isOpen.value;
        return Stack(
          children: [
            if (tool.isButtonVisible.value)
              Positioned.fill(
                child: Visibility(
                  visible: !open && !_panelMounted,
                  maintainState: true,
                  // Text needs a Material ancestor for its default style,
                  // and the button sits above the app's.
                  child: Material(
                    type: MaterialType.transparency,
                    child: PocketLogButton(
                      onTap: tool.open,
                      style: style.button,
                      badgeCount: style.button.showErrorBadge
                          ? tool.unseenErrorCount
                          : null,
                      simulating: tool.network.simulator.active,
                      simulatingLabel: widget.strings.simulationOn,
                    ),
                  ),
                ),
              ),
            if (_panelMounted) ...[
              Positioned.fill(
                child: FadeTransition(
                  opacity: _animation,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: open && style.barrierDismissible ? tool.close : null,
                    child: ColoredBox(color: style.barrierColor),
                  ),
                ),
              ),
              Positioned.fill(
                child: IgnorePointer(
                  ignoring: !open,
                  child: _buildPanel(context, tool, style),
                ),
              ),
            ],
          ],
        );
      },
    );
  }

  Widget _navigator(PocketLog tool) {
    Route<void> home() => MaterialPageRoute<void>(
          builder: (_) => PocketLogHomePage(
            title: widget.title ?? widget.strings.title,
            features: widget.features,
            items: widget.items,
            appInfo: widget.appInfo,
            layout: widget.style.homeLayout,
            showTitle: widget.style.showTitle,
            tileExtent: widget.style.tileExtent,
          ),
        );
    return _panelNavigator(tool, home);
  }

  Widget _panelNavigator(PocketLog tool, Route<void> Function() home) {
    return ScaffoldMessenger(
      child: HeroControllerScope.none(
        child: Navigator(
          key: tool.panelNavigatorKey,
          onGenerateInitialRoutes: (_, __) {
            final request = tool.pageRequest.value;
            final builder = request == null ? null : _builderFor(request);
            // Consumed here. Its listener ignores the clear: the navigator
            // it would push onto does not exist yet.
            if (request != null) tool.pageRequest.value = null;
            return [
              home(),
              if (builder != null) MaterialPageRoute<void>(builder: builder),
            ];
          },
          onGenerateRoute: (_) => home(),
        ),
      ),
    );
  }

  Widget _buildPanel(
      BuildContext context, PocketLog tool, PocketLogStyle style) {
    final media = MediaQuery.of(context);
    final size = media.size;
    final radius = Radius.circular(style.borderRadius);
    final curved = CurvedAnimation(
      parent: _animation,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );

    switch (style.resolvePresentation(size.width)) {
      case PocketLogPresentation.bottomSheet:
      case PocketLogPresentation.adaptive:
        final maxSize = size.height <= 0
            ? 1.0
            : ((size.height - media.padding.top) / size.height).clamp(0.3, 1.0);
        final minSize = math.min(style.minSheetSize, maxSize);
        final fresh = style.snapSheetSizes
            ?.where((s) => s > minSize && s < maxSize)
            .toList()
          ?..sort();
        final snaps = listEquals(fresh, _snaps) ? _snaps : (_snaps = fresh);
        return SlideTransition(
          position: Tween(begin: const Offset(0, 1), end: Offset.zero)
              .animate(curved),
          child: Align(
            alignment: Alignment.bottomCenter,
            child: DraggableScrollableSheet(
              expand: false,
              minChildSize: minSize,
              initialChildSize: style.initialSheetSize.clamp(minSize, maxSize),
              maxChildSize: maxSize,
              snap: snaps != null,
              snapSizes: snaps,
              builder: (context, scrollController) => PocketLogScope(
                tool: tool,
                strings: widget.strings,
                scrollController: scrollController,
                child: MediaQuery.removePadding(
                  context: context,
                  removeTop: true,
                  child: ClipRRect(
                    borderRadius: BorderRadius.vertical(top: radius),
                    child: Material(child: _navigator(tool)),
                  ),
                ),
              ),
            ),
          ),
        );
      case PocketLogPresentation.fullScreen:
        return SlideTransition(
          position: Tween(begin: const Offset(0, 1), end: Offset.zero)
              .animate(curved),
          child: PocketLogScope(
            tool: tool,
            strings: widget.strings,
            scrollController: null,
            child: Material(child: _navigator(tool)),
          ),
        );
      case PocketLogPresentation.sidePanel:
        final width = math.min(style.sidePanelWidth, size.width * 0.9);
        return SlideTransition(
          position: Tween(begin: const Offset(1, 0), end: Offset.zero)
              .animate(curved),
          child: Align(
            alignment: Alignment.centerRight,
            child: SizedBox(
              width: width,
              height: size.height,
              child: PocketLogScope(
                tool: tool,
                strings: widget.strings,
                scrollController: null,
                child: MediaQuery.removePadding(
                  context: context,
                  removeLeft: true,
                  child: ClipRRect(
                    borderRadius: BorderRadius.horizontal(left: radius),
                    child: Material(elevation: 8, child: _navigator(tool)),
                  ),
                ),
              ),
            ),
          ),
        );
    }
  }
}

/// Supplies what the panel needs and the host may not have: placed above
/// `MaterialApp`, or under `CupertinoApp` or `WidgetsApp`, there is no media
/// query, Material localizations, theme or Escape key binding to inherit.
class _PocketLogEnvironment extends StatelessWidget {
  const _PocketLogEnvironment({required this.theme, required this.child});

  final ThemeData? Function(BuildContext) theme;
  final Widget child;

  static const _delegates = <LocalizationsDelegate<dynamic>>[
    DefaultMaterialLocalizations.delegate,
    DefaultWidgetsLocalizations.delegate,
  ];

  @override
  Widget build(BuildContext context) {
    Widget result = child;

    final theme = this.theme(context);
    if (theme != null) result = Theme(data: theme, child: result);

    // WidgetsApp maps Escape to dismissing menus and dialogs; above the app
    // there is no WidgetsApp, so map it here too.
    result = Shortcuts(
      shortcuts: const {
        SingleActivator(LogicalKeyboardKey.escape): DismissIntent(),
      },
      child: result,
    );

    final hasMaterialStrings = Localizations.of<MaterialLocalizations>(
            context, MaterialLocalizations) !=
        null;
    if (!hasMaterialStrings) {
      // The default delegates speak English only, so ask for it outright.
      result = Localizations(
        locale: const Locale('en', 'US'),
        delegates: _delegates,
        child: result,
      );
    }

    if (Directionality.maybeOf(context) == null) {
      result = Directionality(textDirection: TextDirection.ltr, child: result);
    }

    if (MediaQuery.maybeOf(context) == null) {
      result = MediaQuery.fromView(view: View.of(context), child: result);
    }
    return result;
  }
}
