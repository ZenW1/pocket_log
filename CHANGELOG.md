## Unreleased

- **Behaviour change:** `PocketLog.enabled` (default `kDebugMode`) switches
  the whole tool. While off, nothing is recorded, the Dio interceptor passes
  requests through untouched, and the overlay hides. `PocketLogOverlay.enabled`
  is now optional and follows it when omitted.
- **Behaviour change:** `PocketLogSanitizer.redact` defaults to on outside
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
- `PocketLogFeature.simulate` added to the built-in tiles.
- Saving is incremental and bounded: each finished entry is encoded once;
  `persistTo` gains `maxBytes` (1 MB), `keepBodyChars` (8000) and
  `keepSimulation` (off). Restored entries get new, unique numbers.
- `PocketLogWebStore` (`package:pocket_log/pocket_log_web.dart`) saves the log
  in the browser's `localStorage`.
- Console levels: `PocketLogLevel` (debug, info, warning, error), and
  `console.log(level:, tag:, error:, stackTrace:)`. `isError: true` still
  works and means `error`. The Console page filters by minimum level and
  colours lines. **Behaviour change:** captured `debugPrint` lines are
  `debug`. README recipes connect `package:logging` and `package:logger`.
- GraphQL requests show their operation (`query GetUser`) in the list,
  search, Markdown and hiding; `HttpLogEntry.graphQL`.
- `network.logIncoming` / `logOutgoing` log any `Stream` or `StreamSink`
  (a WebSocket channel), passing everything through.
- Simulate: rules can answer with a custom body from the editor (JSON or
  text), `PocketLogSimulationRule` has `toJson`/`fromJson` and a full
  `copyWith`, and the floating button shows a mark while any simulation is on.
- `PocketLogStrings` makes every piece of panel text translatable, through
  `PocketLogOverlay(strings:)`. `PocketLogOverlay.title` is now optional and
  falls back to `strings.title`.
- Every public API has a doc comment (`public_member_api_docs` is on).
- CI on stable and Flutter 3.27; tests also run in Chrome. The example builds
  for web and macOS.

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
