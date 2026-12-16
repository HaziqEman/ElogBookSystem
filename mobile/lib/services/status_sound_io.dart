import 'package:flutter/services.dart';

const _channel = MethodChannel('elogbook/sound');

Future<void> playStatusSound({required bool isSuccess}) async {
  try {
    await (isSuccess
        ? HapticFeedback.lightImpact()
        : HapticFeedback.heavyImpact());
  } catch (_) {}
  try {
    await _channel.invokeMethod<void>(isSuccess ? 'playSuccess' : 'playError');
  } on MissingPluginException {
    // Expected in headless widget tests and unsupported desktop shells.
  } catch (_) {}
}
