import 'dart:js_interop';
import 'dart:js_interop_unsafe';

JSObject get _window => globalContext;

void reloadPage() {
  (_window['location'] as JSObject).callMethod('reload'.toJS);
}

bool get isInstalledWebApp {
  try {
    final mm = _window.callMethod<JSObject>('matchMedia'.toJS, '(display-mode: standalone)'.toJS);
    if ((mm['matches'] as JSBoolean).toDart) return true;
  } catch (_) {}
  try {
    final nav = _window['navigator'] as JSObject;
    final standalone = nav['standalone'];
    if (standalone != null && (standalone as JSBoolean).toDart) return true; // iOS Safari
  } catch (_) {}
  return false;
}

String get browserPlatform {
  try {
    final ua = ((_window['navigator'] as JSObject)['userAgent'] as JSString).toDart.toLowerCase();
    if (ua.contains('iphone') || ua.contains('ipad') || ua.contains('ipod')) return 'ios';
    if (ua.contains('android')) return 'android';
  } catch (_) {}
  return 'desktop';
}
