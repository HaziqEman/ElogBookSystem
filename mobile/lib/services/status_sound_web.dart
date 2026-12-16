import 'dart:js_interop';

import 'package:web/web.dart' as web;

web.AudioContext? _audioContext;

Future<void> playStatusSound({required bool isSuccess}) async {
  if (!isSuccess) return;
  try {
    final ctx = _audioContext ??= web.AudioContext();
    if (ctx.state == 'suspended') {
      await ctx.resume().toDart;
    }
    final now = ctx.currentTime;
    _scheduleTone(ctx, freq: 659.25, start: now, duration: 0.11, peakGain: 0.14);
    _scheduleTone(
      ctx,
      freq: 880.0,
      start: now + 0.085,
      duration: 0.17,
      peakGain: 0.16,
    );
  } catch (_) {
    // Ignore autoplay/Web Audio restrictions gracefully.
  }
}

void _scheduleTone(
  web.AudioContext ctx, {
  required double freq,
  required double start,
  required double duration,
  required double peakGain,
}) {
  final osc = ctx.createOscillator();
  final gain = ctx.createGain();
  osc.type = 'sine';
  osc.frequency.setValueAtTime(freq, start);

  gain.gain.setValueAtTime(0.0001, start);
  gain.gain.exponentialRampToValueAtTime(peakGain, start + 0.015);
  gain.gain.exponentialRampToValueAtTime(0.0001, start + duration);

  osc.connect(gain);
  gain.connect(ctx.destination);
  osc.start(start);
  osc.stop(start + duration + 0.01);
}
