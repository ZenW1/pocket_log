## 0.3.0

- **The look of 0.1.1 is back, with the icons of 0.2.0.** Tinted home tiles,
  request cards with one labelled fact a line, a black Console and the app's
  own theme; the icons keep their coloured squares and blue buttons.
- **Changed since 0.2.0:** `themeMode` is `inherit` by default again and
  `seedColor` is `Colors.indigo`, as in 0.1.1. `PocketLogThemeMode.auto`
  stays as an option. JSON has its 0.1.1 colours. A custom tile's `color`
  tints the whole tile again as well as the square behind its icon.
- **Long text is no longer hidden.** A request's page shows the full URL,
  event name and source. Network cards shorten the middle of a long URL, not
  its end. Home tiles grow to fit their title and keep their number of
  columns with large text. The Console's search has a row of its own, and so
  does Network's on narrow screens or with large text.
- **JSON is easier to read.** Wrapped lines keep their indentation, long
  bodies build as you scroll, and every section of a request has its own copy
  button. An empty body says "Empty" instead of `null`.
- JSON strings of more than 50,000 characters were shown as raw, cut text.
  They are now formatted up to `maxJsonLength` (1 MB), a new field of
  `PocketLogSanitizer`. `maxTextLength` now only cuts text, and `maxDepth`
  is 32 instead of 12.
- **The Console formats JSON** inside a line, exactly as it was written, and
  opens long JSON on its own page. `console.log` stores a map or list as
  JSON.
- **Security fix:** with redaction on, the first secret of JSON after a
  prefix, such as `Response: {"token":"abc"}`, was not redacted in text.
  Redacted JSON also stays valid JSON now.
- `JsonView` has the optional `maxLines` and `title`; past 300 lines a row
  opens the rest. New strings: `emptyBody` and `moreLines`.
- README: a recipe for logging `dart_meteor` method calls, subscriptions
  and connection status, with no new dependency for PocketLog. A test runs
  it against a fake Meteor server, so it stays correct.

## 0.2.0

- **A new look, after iOS.** The panel has its own theme with Apple's
  system colours (as the Human Interface Guidelines list them, June 2025)
  in light and dark: grouped grey backgrounds with white cards (black and
  charcoal in dark), a blue accent, green switches.
- Home tiles show each tool's icon on a coloured rounded square, as in the
  iOS Settings app. A custom tile's `color` fills that square; Apple's
  system colours switch to their dark variants in dark mode.
- **Network rows are easier to scan:** an inset grouped list; the method in
  a tinted capsule (GET blue, POST green, PUT orange, PATCH purple, DELETE
  red), then the path, with host and screen underneath; status and duration
  right-aligned with tabular figures. Failed rows get a faint red tint.
  Screen readers hear the full request, status and timing.
- The Console follows the panel's light or dark theme instead of a fixed
  black terminal; only warnings and errors are coloured, tags are indigo.
  JSON uses Xcode's syntax colours. Simulate and the other pages use the
  same grouped cards.
- **Behaviour change:** `PocketLogThemeMode.auto` is the new default: the
  tool's own theme, light or dark to match the app. Use `inherit` for the
  app's theme as before; `style.theme` is still used when given.
  `seedColor` is now the accent of that theme and defaults to Apple's blue.
- The "Clear filters" button stays in view instead of scrolling off with the
  chips.

## 0.1.1

- Fix: with `snapSheetSizes` set, every rebuild of the panel made the sheet
  snap again, and could throw `Null check operator used on a null value`
  from `DraggableScrollableSheet` while a page was opening.
- Demo GIF and screenshots of the example app, on the package page and in the
  README.

## 0.1.0

First release of PocketLog.

- `PocketLogOverlay`: a draggable floating button and a bottom sheet of tools.
- Network log for Dio (`PocketLogDioInterceptor`), plus manual HTTP, socket and
  event logging. Search, hide by kind, copy as Markdown or cURL.
- Console mirroring `debugPrint` and uncaught errors, with search.
- Route stack page (`PocketLogNavigatorObserver`) and App Info page.
- Custom tiles (`PocketLogItem`) and pages (`PocketLogPage`).
- `PocketLogSanitizer` for detached copies and optional redaction.
- `PocketLogTrigger` to open the tool with a run of taps.
- Works in any host app: `MaterialApp`, `GetMaterialApp`, `MaterialApp.router`,
  `CupertinoApp`, or wrapped around the whole app. The overlay supplies its own
  media query, Material localizations and Escape binding when the host has
  none.
- No context needed: `open(feature:)`, `open(page:)`, `appNavigator`,
  `appContext`.
- `PocketLogStyle`: bottom sheet, full screen, side panel or adaptive
  presentation; grid or list home; inherited, light or dark theme; sheet
  sizes and snapping; barrier colour and dismissal.
- `PocketLogButtonStyle`: icon, size, colours, start position, edge snapping,
  idle fade, and a badge counting failed requests.
- Ctrl/⌘+Shift+D toggles the panel; Escape steps back.
- Robustness: one overlay per tool even when mounted twice, app state kept
  when the tool is toggled, logging failures never reach the request,
  throwing custom tools are reported instead of crashing the panel.
- `PocketLog.enabled` (default `kDebugMode`) switches
  the whole tool. While off, nothing is recorded, the Dio interceptor passes
  requests through untouched, and the overlay hides. `PocketLogOverlay.enabled`
  is optional and follows it when omitted.
- `PocketLogSanitizer.redact` defaults to on outside
  debug builds.
- Large values are capped before they are stored: `maxTextLength`, `maxItems`
  and `maxNodes` on `PocketLogSanitizer`, so a huge response can't stall a
  frame.
- `PocketLogHttpClient` logs the `http` package; bodies still stream.
- Resend a request from its details (`PocketLogDioInterceptor(dio: dio)`, or
  any plain `http` request).
- Network page: filter chips (errors, pending, method, host) and a timing
  summary (count, failures, average, median, slowest).
- Simulate page and `PocketLogSimulator`: offline, a delay for every request,
  and per-URL rules that add a delay or fake a status code. Applied by both
  clients, marked in the log.
- Export the session as HAR (Chrome DevTools) or JSON; copy it, or share it
  through `PocketLog.onExport`.
- `PocketLog.persistTo(store)` keeps the log across launches and crashes;
  `PocketLogFileStore` in `package:pocket_log/pocket_log_io.dart`.
- Entries and console lines convert to and from JSON (`toJson`, `fromJson`).
- `PocketLogFeature.simulate` among the built-in tiles.
- Saving is incremental and bounded: each finished entry is encoded once;
  `persistTo` gains `maxBytes` (1 MB, counted in UTF-8), `keepBodyChars`
  (8000) and `keepSimulation` (off). An entry too big on its own is skipped
  instead of emptying the save. Restored entries get new, unique numbers.
  The previous session loads once, however often `persistTo` is called; a
  failure is saved with its error at once; `flushLogs` and `stopPersisting`
  wait for a write already running; and one unreadable line doesn't discard
  the whole restore.
- `PocketLogWebStore` (`package:pocket_log/pocket_log_web.dart`) saves the log
  in the browser's `localStorage`.
- Console levels: `PocketLogLevel` (debug, info, warning, error), and
  `console.log(level:, tag:, error:, stackTrace:)`. `isError: true` means
  `error`. The Console page filters by minimum level and
  colours lines. captured `debugPrint` lines are
  `debug`. README recipes connect `package:logging` and `package:logger`.
- GraphQL requests show their operation (`query GetUser`) in the list,
  search, Markdown and hiding; `HttpLogEntry.graphQL`. Persisted queries are
  named from `operationName`. a GraphQL entry's
  `title` and hide key use the operation, so hiding `GetUser` doesn't hide
  every call to `/graphql`.
- `network.logIncoming` / `logOutgoing` log any `Stream` or `StreamSink`
  (a WebSocket channel), passing everything through. A broadcast stream is
  logged once, however many listen.
- Simulate: rules can answer with a custom body from the editor (JSON or
  text), `PocketLogSimulationRule` has `toJson`/`fromJson` and a `copyWith`
  for every field, and the floating button shows a mark while any simulation
  is on. a `String` body is sent as it is, as
  `text/plain`, not JSON-encoded. With Dio, the fake answer follows the
  request's `responseType` (`plain`, `bytes`, `stream`).
- `PocketLogStrings` makes the panel's text translatable, including what
  screen readers say, through `PocketLogOverlay(strings:)`.
  `PocketLogOverlay.title` is optional and falls back to
  `strings.title`. Rows don't overflow with long translations.
- Every public API has a doc comment (`public_member_api_docs` is on).
- CI on stable and Flutter 3.27; tests also run in Chrome. The example builds
  for web and macOS.
