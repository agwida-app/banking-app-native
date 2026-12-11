// Browser-only helpers (reload the page, detect "installed" mode, platform);
// no-ops on Android/iOS.
export 'web_page_stub.dart' if (dart.library.js_interop) 'web_page_web.dart';
