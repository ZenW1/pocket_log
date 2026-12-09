/// PocketLog's browser storage, for saving the log on the web. Import
/// alongside `package:pocket_log/pocket_log.dart`. Off the web,
/// [PocketLogWebStore] keeps nothing, so shared code still compiles.
library;

export 'src/export/web_store_stub.dart'
    if (dart.library.js_interop) 'src/export/web_store.dart'
    show PocketLogWebStore;
