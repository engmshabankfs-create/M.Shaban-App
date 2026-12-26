import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';

/// Borderless fullscreen for the app's own window, the way Windows can do it.
///
/// The lesson player draws its own fullscreen button, and on a phone the app
/// answers by hiding the system bars. On Windows the webview cannot do it at
/// all - the plugin's native side has no fullscreen handler, so the page's
/// requestFullscreen() lands nowhere and the button does nothing. The window
/// is the thing that can change here, so the app changes it: the caption and
/// the frame come off, the window covers the screen, and both are put back
/// exactly as they were on the way out.
///
/// The style and the rectangle are saved before the first change and restored
/// from the same place, so leaving the player - however it is left - returns
/// the window he had. Every step fails quietly: a button that does nothing is
/// bad, a window that loses its frame is worse.
class WindowFullscreen {
  WindowFullscreen._();

  static int _style = 0;
  static int _x = 0, _y = 0, _w = 0, _h = 0;
  static bool _saved = false;
  static bool _on = false;

  static bool get isOn => _on;

  static const int _gwlStyle = -16;
  static const int _wsCaption = 0x00C00000;
  static const int _wsThickFrame = 0x00040000;
  static const int _swpNoZOrder = 0x0004;
  static const int _swpFrameChanged = 0x0020;
  static const int _swpShowWindow = 0x0040;
  static const int _smCxScreen = 0;
  static const int _smCyScreen = 1;

  static void set(bool on) {
    if (!Platform.isWindows) return;
    if (on == _on) return;
    try {
      final user32 = DynamicLibrary.open('user32.dll');
      final findWindow = user32.lookupFunction<
          IntPtr Function(Pointer<Utf16>, Pointer<Utf16>),
          int Function(Pointer<Utf16>, Pointer<Utf16>)>('FindWindowW');
      final getWindowLong = user32.lookupFunction<IntPtr Function(IntPtr, Int32),
          int Function(int, int)>('GetWindowLongPtrW');
      final setWindowLong = user32.lookupFunction<
          IntPtr Function(IntPtr, Int32, IntPtr),
          int Function(int, int, int)>('SetWindowLongPtrW');
      final setWindowPos = user32.lookupFunction<
          Int32 Function(IntPtr, IntPtr, Int32, Int32, Int32, Int32, Uint32),
          int Function(int, int, int, int, int, int, int)>('SetWindowPos');
      final getWindowRect = user32.lookupFunction<Int32 Function(IntPtr, Pointer<Int32>),
          int Function(int, Pointer<Int32>)>('GetWindowRect');
      final getSystemMetrics =
          user32.lookupFunction<Int32 Function(Int32), int Function(int)>(
              'GetSystemMetrics');

      final title = 'M.Shaban'.toNativeUtf16();
      final hwnd = findWindow(nullptr, title);
      calloc.free(title);
      if (hwnd == 0) return;

      final style = getWindowLong(hwnd, _gwlStyle);
      if (on) {
        if (!_saved) {
          final rect = calloc<Int32>(4);
          if (getWindowRect(hwnd, rect) != 0) {
            _x = rect[0];
            _y = rect[1];
            _w = rect[2] - rect[0];
            _h = rect[3] - rect[1];
            _saved = true;
          }
          calloc.free(rect);
          _style = style;
        }
        final bare = style & ~_wsCaption & ~_wsThickFrame;
        setWindowLong(hwnd, _gwlStyle, bare);
        final sw = getSystemMetrics(_smCxScreen);
        final sh = getSystemMetrics(_smCyScreen);
        setWindowPos(hwnd, 0, 0, 0, sw, sh,
            _swpNoZOrder | _swpFrameChanged | _swpShowWindow);
        _on = true;
      } else {
        if (_saved) {
          setWindowLong(hwnd, _gwlStyle, _style);
          setWindowPos(hwnd, 0, _x, _y, _w, _h,
              _swpNoZOrder | _swpFrameChanged | _swpShowWindow);
        }
        _on = false;
      }
    } catch (_) {
      // Windows is not obliged to give up the frame; the player carries on.
    }
  }

  /// Called when the player closes: whatever happened on the way in, the
  /// window he had is the window he gets back.
  static void restore() {
    if (_on || _saved) set(false);
  }
}
