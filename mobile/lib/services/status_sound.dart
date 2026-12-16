import 'status_sound_stub.dart'
    if (dart.library.js_interop) 'status_sound_web.dart'
    if (dart.library.io) 'status_sound_io.dart'
    as impl;

/// Plays a subtle platform-native chime on success and haptic feedback.
Future<void> playStatusSound({required bool isSuccess}) =>
    impl.playStatusSound(isSuccess: isSuccess);
