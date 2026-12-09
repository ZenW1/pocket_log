/// PocketLog: an in-app debug tool for Flutter apps.
///
/// Start with [PocketLogOverlay] in `MaterialApp.builder`, add
/// [PocketLog.instance]'s `navigatorObserver`, and a [PocketLogDioInterceptor] to
/// your Dio. See the README for the rest.
library;

export 'src/core/json.dart' show prettyJson;
export 'src/core/observable_list.dart'
    show ObservableList, ObservableListBuilder;
export 'src/core/sanitizer.dart' show PocketLogSanitizer;
