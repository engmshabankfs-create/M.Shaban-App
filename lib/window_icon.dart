import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';

/// Sets the window's own icon, the one Windows draws in the title bar.
///
/// Explorer, Start and the taskbar take their picture from the exe itself and
/// cannot be changed while the app runs, so they keep the fixed Polished Metal
/// icon; the title bar is the one place where the app can show the icon that
/// matches the theme it is in, and it switches as soon as the theme does.
///
/// No plugin and no C++: three calls into user32 through dart:ffi. Every step
/// fails quietly, because a title-bar picture is never worth losing the app.
void setWindowIcon(String assetPath) {
  if (!Platform.isWindows) return;
  try {
    final user32 = DynamicLibrary.open('user32.dll');
    final kernel32 = DynamicLibrary.open('kernel32.dll');

    final findWindow = user32.lookupFunction<
        IntPtr Function(Pointer<Utf16>, Pointer<Utf16>),
        int Function(Pointer<Utf16>, Pointer<Utf16>)>('FindWindowW');
    final loadImage = user32.lookupFunction<
        IntPtr Function(IntPtr, Pointer<Utf16>, Uint32, Int32, Int32, Uint32),
        int Function(int, Pointer<Utf16>, int, int, int, int)>('LoadImageW');
    final sendMessage = user32.lookupFunction<
        IntPtr Function(IntPtr, Uint32, IntPtr, IntPtr),
        int Function(int, int, int, int)>('SendMessageW');
    final getModule = kernel32.lookupFunction<IntPtr Function(Pointer<Utf16>),
        int Function(Pointer<Utf16>)>('GetModuleHandleW');

    final title = 'M.Shaban'.toNativeUtf16();
    final hwnd = findWindow(nullptr, title);
    calloc.free(title);
    if (hwnd == 0) return;

    final exeDir = File(Platform.resolvedExecutable).parent.path;
    final file = '$exeDir\\data\\flutter_assets\\$assetPath'
        .replaceAll('/', '\\');
    if (!File(file).existsSync()) return;

    const imageIcon = 1;
    const lrLoadFromFile = 0x00000010;
    const lrShared = 0x00008000;
    const wmSetIcon = 0x0080;
    const iconSmall = 0;
    const iconBig = 1;

    final path = file.toNativeUtf16();
    final handle = loadImage(getModule(nullptr), path, imageIcon, 0, 0,
        lrLoadFromFile | lrShared);
    calloc.free(path);
    if (handle == 0) return;

    sendMessage(hwnd, wmSetIcon, iconBig, handle);
    sendMessage(hwnd, wmSetIcon, iconSmall, handle);
  } catch (_) {
    // Windows is not obliged to accept a new picture; the app carries on.
  }
}
