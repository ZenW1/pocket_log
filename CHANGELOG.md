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
