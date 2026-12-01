// Writing an export (CSV/PDF) so it can be shared: a temporary file on the
// phone, an in-memory file on the web (shared or downloaded by the browser).
export 'export_file_io.dart' if (dart.library.js_interop) 'export_file_web.dart';
