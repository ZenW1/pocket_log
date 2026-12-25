import 'package:flutter/foundation.dart';

import '../console/pocket_log_console.dart';
import '../network/simulator.dart';

/// The panel's titles, buttons, labels, hints and messages, in English by
/// default. What the log records (methods, status codes, GraphQL
/// operations, durations) is shown as recorded.
///
/// Pass your own to translate the panel, or to rename a tool:
///
/// ```dart
/// PocketLogOverlay(
///   strings: const PocketLogStrings(
///     network: 'Réseau',
///     console: 'Console',
///     search: 'Rechercher',
///   ),
///   child: child!,
/// )
/// ```
///
/// Text that includes a number or a name is a function, so a translation can
/// put the value where its grammar needs it. HTTP methods, status codes,
/// "cURL", "HAR" and "JSON" are not translated.
@immutable
class PocketLogStrings {
  /// English text; override any field.
  const PocketLogStrings({
    // Home
    this.title = 'Developer Tools',
    this.network = 'Network',
    this.simulate = 'Simulate',
    this.console = 'Console',
    this.routes = 'Routes',
    this.appInfo = 'App Info',
    this.hideTool = 'Hide Debug Tool',
    // Shared
    this.search = 'Search',
    this.copy = 'Copy',
    this.clear = 'Clear',
    this.add = 'Add',
    this.copied = _copied,
    this.toolFailed = _toolFailed,
    // Network list
    this.noRequests = 'No requests yet',
    this.noMatches = 'No matches',
    this.hiddenEntries = 'Hidden entries',
    this.hiddenEntriesTitle = 'Hidden Entries',
    this.showAll = 'Show all',
    this.nothingHidden = 'Nothing hidden',
    this.showAgain = 'Show again',
    this.hide = _hide,
    this.hidesEveryEntry = 'Hides every entry of this kind',
    this.export = 'Export',
    this.shareAsHar = 'Share as HAR…',
    this.shareAsJson = 'Share as JSON…',
    this.copyAsHar = 'Copy as HAR',
    this.copyAsJson = 'Copy as JSON',
    this.exportFailed = _exportFailed,
    this.entryCount = _entryCount,
    this.moreLines = _moreLines,
    this.emptyBody = 'Empty',
    this.someOf = _someOf,
    this.failedCount = _failedCount,
    this.pendingCount = _pendingCount,
    this.average = _average,
    this.median = _median,
    this.slowest = _slowest,
    this.errorsFilter = 'Errors',
    this.pendingFilter = 'Pending',
    this.clearFilters = 'Clear filters',
    // Network tile
    this.graphQLLabel = 'GraphQL: ',
    this.eventLabel = 'Event: ',
    this.pageLabel = 'Page: ',
    this.statusLabel = 'Status: ',
    this.receivedAtLabel = 'Received at: ',
    this.sentAtLabel = 'Sent at: ',
    this.tookLabel = 'Took: ',
    this.simulatedLabel = 'Simulated: ',
    this.errorLabel = 'Error: ',
    this.waitingForAnswer = '(waiting for answer)',
    this.fromPreviousSession = 'From the previous session',
    this.ago = _ago,
    // Request details
    this.requestInfo = 'Request Info',
    this.resend = 'Resend',
    this.sentAgain = 'Sent again; the new entry is at the top of the list',
    this.copyAsMarkdown = 'Copy as Markdown',
    this.copyAsCurl = 'Copy as cURL',
    this.error = 'Error',
    this.requestHeaders = 'Request headers',
    this.requestBody = 'Request body',
    this.responseHeaders = 'Response headers',
    this.responseBody = 'Response body',
    this.waitingForAnswerLong = 'Waiting for the answer…',
    this.namespace = 'Namespace',
    this.receivedData = 'Received data',
    this.callSite = 'Call site',
    // Simulate
    this.simulateTitle = 'Simulate Network',
    this.turnEverythingOff = 'Turn everything off',
    this.addRule = 'Add rule',
    this.offline = 'Offline',
    this.offlineHint = 'Every request fails to connect',
    this.delayEveryRequest = 'Delay every request',
    this.none = 'None',
    this.rules = 'Rules',
    this.noRules = 'Add a rule to fake an error or slow down one endpoint.',
    this.anyMethod = 'ANY',
    this.everyUrl = 'every URL',
    this.doesNothing = 'does nothing',
    this.newRule = 'New Rule',
    this.urlContains = 'URL contains',
    this.urlContainsHint = '/login  (empty: every request)',
    this.method = 'Method',
    this.any = 'Any',
    this.answerWithStatus = 'Answer with status (optional)',
    this.answerWithBody = 'Answer with body (optional)',
    this.bodyIsText = 'Not valid JSON: sent as text',
    this.bodyHint = 'JSON or text. Without a status, answers 200.',
    this.extraDelay = _extraDelay,
    this.offlineRuleHint = 'Fail to connect',
    this.ruleSummary,
    this.simulationOn = 'Network simulation on',
    // Console
    this.searchLogs = 'Search logs…',
    this.previousMatch = 'Previous match',
    this.nextMatch = 'Next match',
    this.closeSearch = 'Close search',
    this.clearConsole = 'Clear console',
    this.scrollToNewest = 'Scroll to newest',
    this.minimumLevel = 'Minimum level',
    this.allLevels = 'All levels',
    this.levelAndAbove = _levelAndAbove,
    this.noLinesAtLevel = _noLinesAtLevel,
    this.levelName = _levelName,
    this.consoleEmpty = 'Nothing logged yet.\n\nCall PocketLog.instance.console'
        '.captureDebugPrint() to mirror debugPrint here.',
    // Routes
    this.noRoutes = 'No routes tracked.\n\nAdd PocketLog.instance'
        '.navigatorObserver to your app\'s navigatorObservers.',
    this.page = 'Page',
    this.dialogOrSheet = 'Dialog / sheet',
    this.top = 'Top',
    // App info
    this.copiedAppInfo = 'Copied app info',
  });

  // Home
  /// The panel's title on its home page, unless the overlay's `title` is
  /// set.
  final String title;

  /// The Network tile and page.
  final String network;

  /// The Simulate tile.
  final String simulate;

  /// The Console tile and page.
  final String console;

  /// The Routes tile and page.
  final String routes;

  /// The App Info tile and page.
  final String appInfo;

  /// The tile that hides the floating button.
  final String hideTool;

  // Shared
  /// A search field's hint and button.
  final String search;

  /// A copy button.
  final String copy;

  /// A clear button.
  final String clear;

  /// A button that adds what is being edited.
  final String add;

  /// The note after copying; given what was copied.
  final String Function(String what) copied;

  /// The note when a custom tool threw, given its title and the error.
  final String Function(String title, Object error) toolFailed;

  // Network list
  /// The network list with nothing logged.
  final String noRequests;

  /// The network list with nothing matching.
  final String noMatches;

  /// The button to the hidden entries.
  final String hiddenEntries;

  /// The hidden entries page's title.
  final String hiddenEntriesTitle;

  /// Unhides everything.
  final String showAll;

  /// The hidden entries page, empty.
  final String nothingHidden;

  /// Unhides one kind.
  final String showAgain;

  /// Hides one kind of entry, given its name.
  final String Function(String name) hide;

  /// Explains [hide].
  final String hidesEveryEntry;

  /// The export menu button.
  final String export;

  /// Export menu item.
  final String shareAsHar;

  /// Export menu item.
  final String shareAsJson;

  /// Export menu item.
  final String copyAsHar;

  /// Export menu item.
  final String copyAsJson;

  /// The note when exporting failed, given the error.
  final String Function(Object error) exportFailed;

  /// `12 entries`.
  final String Function(int count) entryCount;

  /// Opens the rest of a long JSON body, such as "80 more lines".
  final String Function(int count) moreLines;

  /// Beside a heading whose body, or headers, were empty.
  final String emptyBody;

  /// `3 of 12`, when a filter hides some.
  final String Function(int shown, int total) someOf;

  /// `2 failed`.
  final String Function(int count) failedCount;

  /// `1 pending`.
  final String Function(int count) pendingCount;

  /// `avg 120ms`, given the formatted time.
  final String Function(String time) average;

  /// `median 90ms`, given the formatted time.
  final String Function(String time) median;

  /// `slowest 2.1s`, given the formatted time.
  final String Function(String time) slowest;

  /// The errors-only filter chip.
  final String errorsFilter;

  /// The pending-only filter chip.
  final String pendingFilter;

  /// Clears every filter.
  final String clearFilters;

  // Network tile
  /// Tile field label.
  final String graphQLLabel;

  /// Tile field label.
  final String eventLabel;

  /// Tile field label.
  final String pageLabel;

  /// Tile field label.
  final String statusLabel;

  /// Tile field label.
  final String receivedAtLabel;

  /// Tile field label.
  final String sentAtLabel;

  /// Tile field label.
  final String tookLabel;

  /// Tile field label.
  final String simulatedLabel;

  /// Tile field label.
  final String errorLabel;

  /// A request still waiting, on its tile.
  final String waitingForAnswer;

  /// Marks an entry restored from the saved log.
  final String fromPreviousSession;

  /// `4s ago`, given the formatted time.
  final String Function(String time) ago;

  // Request details
  /// The details page's title.
  final String requestInfo;

  /// The resend button.
  final String resend;

  /// The note after resending.
  final String sentAgain;

  /// Copy menu item.
  final String copyAsMarkdown;

  /// Copy menu item.
  final String copyAsCurl;

  /// Section title.
  final String error;

  /// Section title.
  final String requestHeaders;

  /// Section title.
  final String requestBody;

  /// Section title.
  final String responseHeaders;

  /// Section title.
  final String responseBody;

  /// A request still waiting, on its details page.
  final String waitingForAnswerLong;

  /// Section title.
  final String namespace;

  /// Section title.
  final String receivedData;

  /// Section title.
  final String callSite;

  // Simulate
  /// The Simulate page's title.
  final String simulateTitle;

  /// Resets the simulator.
  final String turnEverythingOff;

  /// Opens the rule editor.
  final String addRule;

  /// The offline switch.
  final String offline;

  /// Explains [offline].
  final String offlineHint;

  /// The global delay setting.
  final String delayEveryRequest;

  /// No delay.
  final String none;

  /// The rules heading.
  final String rules;

  /// The Simulate page with no rules.
  final String noRules;

  /// A rule for any method.
  final String anyMethod;

  /// A rule for every URL.
  final String everyUrl;

  /// A rule with nothing set.
  final String doesNothing;

  /// The rule editor's title.
  final String newRule;

  /// The URL field's label.
  final String urlContains;

  /// The URL field's hint.
  final String urlContainsHint;

  /// The method chooser's label.
  final String method;

  /// Any method, in the editor.
  final String any;

  /// The status field's label.
  final String answerWithStatus;

  /// The body field's label.
  final String answerWithBody;

  /// Shown when the body isn't JSON.
  final String bodyIsText;

  /// Explains the body field.
  final String bodyHint;

  /// `Extra delay: 2.0s`, given the formatted time.
  final String Function(String time) extraDelay;

  /// Explains a rule's offline switch.
  final String offlineRuleHint;

  /// What a rule does, under its URL on the Simulate page. When `null`, its
  /// [PocketLogSimulationRule.label] (`503 + body · +2.0s`), or [doesNothing].
  final String Function(PocketLogSimulationRule rule)? ruleSummary;

  /// What screen readers say for the mark on the floating button while a
  /// simulation is on.
  final String simulationOn;

  // Console
  /// The console search field's hint.
  final String searchLogs;

  /// Search navigation.
  final String previousMatch;

  /// Search navigation.
  final String nextMatch;

  /// Search navigation.
  final String closeSearch;

  /// Clears the console.
  final String clearConsole;

  /// Jumps to the newest line.
  final String scrollToNewest;

  /// The level filter button.
  final String minimumLevel;

  /// The level filter's no-filter choice.
  final String allLevels;

  /// `warning and above`, given the level's name.
  final String Function(String level) levelAndAbove;

  /// The console with every line filtered out, given the level's name.
  final String Function(String level) noLinesAtLevel;

  /// A level's name.
  final String Function(PocketLogLevel level) levelName;

  /// The console with nothing logged.
  final String consoleEmpty;

  // Routes
  /// The Routes page with nothing tracked.
  final String noRoutes;

  /// A page route.
  final String page;

  /// A popup route.
  final String dialogOrSheet;

  /// Marks the route on top.
  final String top;

  // App info
  /// The note after copying the app info.
  final String copiedAppInfo;

  static String _copied(String what) => 'Copied $what';
  static String _hide(String name) => 'Hide $name';
  static String _toolFailed(String title, Object error) =>
      '"$title" failed: $error';
  static String _exportFailed(Object error) => 'Export failed: $error';
  static String _moreLines(int count) =>
      count == 1 ? '1 more line' : '$count more lines';
  static String _entryCount(int count) =>
      count == 1 ? '1 entry' : '$count entries';
  static String _someOf(int shown, int total) => '$shown of $total';
  static String _failedCount(int count) => '$count failed';
  static String _pendingCount(int count) => '$count pending';
  static String _average(String time) => 'avg $time';
  static String _median(String time) => 'median $time';
  static String _slowest(String time) => 'slowest $time';
  static String _ago(String time) => '$time ago';
  static String _extraDelay(String time) => 'Extra delay: $time';
  static String _levelAndAbove(String level) => '$level and above';
  static String _noLinesAtLevel(String level) => 'No lines at $level or above';
  static String _levelName(PocketLogLevel level) => level.name;
}
