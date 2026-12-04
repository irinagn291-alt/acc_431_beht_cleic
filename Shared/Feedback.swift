import AVFAudio
import CoreHaptics
import UIKit

enum Cue: String { case move, rewind, miss, win, feed, accent, crack }

@MainActor final class GameFeedback {
  static let shared = GameFeedback()
  private var players: [Cue: AVAudioPlayer] = [:]
  private var engine: CHHapticEngine?
  private var patterns: [String: CHHapticPattern] = [:]
  private let impact = UIImpactFeedbackGenerator(style: .rigid)
  private let notification = UINotificationFeedbackGenerator()

  private func pulses(_ cue: Cue, pitch: Int) -> [(Double, Float, Float)] {
    #if MOONBURROW
      let touch: Float = 0.32
      let edge: Float = 0.18
      let space = 0.085
    #elseif FINALTHIRD
      let touch: Float = 0.76
      let edge: Float = 0.70
      let space = 0.13
    #elseif RALLYECHO
      let touch: Float = 0.42
      let edge: Float = 0.35 + Float(pitch % 6) * 0.11
      let space = 0.068
    #else
      let touch: Float = 0.58
      let edge: Float = 0.27
      let space = 0.105
    #endif
    switch cue {
    case .move: return [(0, touch, edge)]
    case .accent: return [(0, touch, edge), (space, touch * 0.8, 0.92)]
    case .crack: return [(0, 0.74, 0.94), (0.035, 0.31, edge), (0.075, 0.18, edge)]
    case .feed: return [(0, touch * 0.53, edge)]
    case .rewind: return [(0, 0.35, edge), (space, 0.17, 0.12)]
    case .miss: return [(0, 0.68, 0.22), (space * 1.6, 0.57, 0.12)]
    case .win: return [(0, 0.33, edge), (space * 1.4, 0.52, edge), (space * 3.2, 0.85, 0.8)]
    }
  }

  private func vibrate(_ cue: Cue, pitch: Int) {
    let beats = pulses(cue, pitch: pitch)
    if CHHapticEngine.capabilitiesForHardware().supportsHaptics {
      do {
        if engine == nil {
          engine = try CHHapticEngine()
          engine?.isAutoShutdownEnabled = true
        }
        if let engine {
          try engine.start()
          let key = cue.rawValue + String(pitch % 6)
          if patterns[key] == nil {
            let events = beats.map { time, intensity, sharpness in
              CHHapticEvent(
                eventType: .hapticTransient,
                parameters: [
                  CHHapticEventParameter(parameterID: .hapticIntensity, value: intensity),
                  CHHapticEventParameter(parameterID: .hapticSharpness, value: sharpness),
                ], relativeTime: time)
            }
            patterns[key] = try CHHapticPattern(events: events, parameters: [])
          }
          if let pattern = patterns[key] {
            try engine.makePlayer(with: pattern).start(atTime: 0)
            return
          }
        }
      } catch { engine = nil }
    }
    switch cue {
    case .win: notification.notificationOccurred(.success)
    case .miss: notification.notificationOccurred(.warning)
    default: impact.impactOccurred(intensity: CGFloat(beats[0].1))
    }
  }
  func fire(_ cue: Cue, sound: Bool, haptics: Bool, pitch: Int = 0) {
    if haptics { vibrate(cue, pitch: pitch) }
    guard sound, ProcessInfo.processInfo.environment["ARCADE_SILENT_QA"] != "1" else { return }
    if players[cue] == nil,
      let url = Bundle.main.url(forResource: cue.rawValue, withExtension: "wav")
    {
      try? AVAudioSession.sharedInstance().setCategory(.ambient)
      players[cue] = try? AVAudioPlayer(contentsOf: url)
    }
    guard let player = players[cue] else { return }
    player.enableRate = true
    let scale = [0, 2, 4, 7, 9, 12]
    player.rate = Float(pow(2.0, Double(scale[pitch % 6]) / 12))
    player.currentTime = 0
    player.play()
  }
}
