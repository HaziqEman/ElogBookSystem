import AVFoundation
import AudioToolbox
import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var statusPlayer: AVAudioPlayer?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)

    let channel = FlutterMethodChannel(
      name: "elogbook/sound",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    channel.setMethodCallHandler { [weak self] call, result in
      switch call.method {
      case "playSuccess":
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        self?.playSuccessChime()
        result(nil)
      case "playError":
        UINotificationFeedbackGenerator().notificationOccurred(.error)
        result(nil)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private func playSuccessChime() {
    do {
      try AVAudioSession.sharedInstance().setCategory(.ambient, options: .mixWithOthers)
      let wavData = Self.makeSuccessChimeWav()
      let player = try AVAudioPlayer(data: wavData)
      player.volume = 0.75
      player.prepareToPlay()
      statusPlayer = player
      if !player.play() {
        AudioServicesPlaySystemSound(1057)
      }
    } catch {
      AudioServicesPlaySystemSound(1057)
    }
  }

  private static func makeSuccessChimeWav() -> Data {
    let sampleRate = 44100
    let firstCount = Int(Double(sampleRate) * 0.095)
    let secondCount = Int(Double(sampleRate) * 0.155)
    let totalSamples = firstCount + secondCount
    let dataSize = totalSamples * 2

    var wav = Data(capacity: 44 + dataSize)
    func appendUInt32LE(_ value: UInt32) {
      var le = value.littleEndian
      wav.append(Data(bytes: &le, count: 4))
    }
    func appendUInt16LE(_ value: UInt16) {
      var le = value.littleEndian
      wav.append(Data(bytes: &le, count: 2))
    }

    wav.append("RIFF".data(using: .ascii)!)
    appendUInt32LE(UInt32(36 + dataSize))
    wav.append("WAVEfmt ".data(using: .ascii)!)
    appendUInt32LE(16)
    appendUInt16LE(1) // PCM
    appendUInt16LE(1) // Mono
    appendUInt32LE(UInt32(sampleRate))
    appendUInt32LE(UInt32(sampleRate * 2))
    appendUInt16LE(2)
    appendUInt16LE(16)
    wav.append("data".data(using: .ascii)!)
    appendUInt32LE(UInt32(dataSize))

    for i in 0..<totalSamples {
      let inFirst = i < firstCount
      let localIndex = inFirst ? i : (i - firstCount)
      let localCount = inFirst ? firstCount : secondCount
      let freq = inFirst ? 659.25 : 880.0
      let t = Double(localIndex) / Double(sampleRate)
      let norm = Double(localIndex) / Double(localCount)
      let attack = min(1.0, Double(localIndex) / (Double(sampleRate) * 0.012))
      let decay = exp(-3.5 * norm)
      let amplitude = 0.28 * attack * decay
      let sample = sin(2.0 * Double.pi * freq * t) * amplitude
      var intSample = Int16(max(-32767.0, min(32767.0, sample * 32767.0))).littleEndian
      wav.append(Data(bytes: &intSample, count: 2))
    }
    return wav
  }
}
