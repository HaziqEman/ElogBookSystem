package com.example.elogbook_mobile

import android.media.AudioAttributes
import android.media.AudioFormat
import android.media.AudioManager
import android.media.AudioTrack
import android.media.ToneGenerator
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import kotlin.concurrent.thread
import kotlin.math.PI
import kotlin.math.exp
import kotlin.math.min
import kotlin.math.sin

class MainActivity : FlutterActivity() {
  override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
    super.configureFlutterEngine(flutterEngine)
    MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "elogbook/sound")
      .setMethodCallHandler { call, result ->
        when (call.method) {
          "playSuccess" -> {
            playSuccessChime()
            result.success(null)
          }
          "playError" -> {
            result.success(null)
          }
          else -> result.notImplemented()
        }
      }
  }

  private fun playSuccessChime() {
    thread(start = true) {
      var track: AudioTrack? = null
      try {
        val sampleRate = 44100
        val firstCount = (sampleRate * 0.095).toInt()
        val secondCount = (sampleRate * 0.155).toInt()
        val totalSamples = firstCount + secondCount
        val pcm = ShortArray(totalSamples)
        for (i in 0 until totalSamples) {
          val inFirst = i < firstCount
          val localIndex = if (inFirst) i else i - firstCount
          val localCount = if (inFirst) firstCount else secondCount
          val freq = if (inFirst) 659.25 else 880.0
          val t = localIndex.toDouble() / sampleRate
          val norm = localIndex.toDouble() / localCount
          val attack = min(1.0, localIndex.toDouble() / (sampleRate * 0.012))
          val decay = exp(-3.5 * norm)
          val value = sin(2.0 * PI * freq * t) * 0.30 * attack * decay
          pcm[i] = (value * 32767.0).toInt().coerceIn(-32767, 32767).toShort()
        }

        track = AudioTrack.Builder()
          .setAudioAttributes(
            AudioAttributes.Builder()
              .setUsage(AudioAttributes.USAGE_ASSISTANCE_SONIFICATION)
              .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
              .build()
          )
          .setAudioFormat(
            AudioFormat.Builder()
              .setEncoding(AudioFormat.ENCODING_PCM_16BIT)
              .setSampleRate(sampleRate)
              .setChannelMask(AudioFormat.CHANNEL_OUT_MONO)
              .build()
          )
          .setTransferMode(AudioTrack.MODE_STATIC)
          .setBufferSizeInBytes(pcm.size * 2)
          .build()

        track.write(pcm, 0, pcm.size)
        track.play()
        Thread.sleep(280)
        track.stop()
      } catch (_: Exception) {
        try {
          val tone = ToneGenerator(AudioManager.STREAM_NOTIFICATION, 45)
          tone.startTone(ToneGenerator.TONE_PROP_ACK, 160)
          Thread.sleep(200)
          tone.release()
        } catch (_: Exception) {}
      } finally {
        try {
          track?.release()
        } catch (_: Exception) {}
      }
    }
  }
}
