//
//  PullHaptics.swift
//  BuddyFeatureMap
//
//  Created by Soongyu Kwon on 30/12/2026.
//

import CoreHaptics
import os

private let logger = Logger(subsystem: "org.sparcs.soap", category: "CampusMap")

/// The feel of a thread drawn tight: grains so close together that they run into one another, firmer
/// and crisper with the tension, then a snap. They follow the finger, so a thread held still is quiet.
@MainActor
final class PullHaptics {
  private var engine: CHHapticEngine?
  /// The grain the thread is at, of `grainCount` up to where it snaps.
  private var grain = 0

  private static let grainCount = 40
  /// Turns the grains up or down, keeping their feel. Low, for the snap to stand out.
  private static let volume: Float = 0.45
  /// Long enough to reach the next grain at an easy pull.
  private static let grainDuration: TimeInterval = 0.05

  /// Wakes the engine, so that the first grain isn't late.
  func prepare() {
    guard CHHapticEngine.capabilitiesForHardware().supportsHaptics else { return }
    do {
      if engine == nil {
        let engine = try CHHapticEngine()
        engine.playsHapticsOnly = true
        engine.isAutoShutdownEnabled = true
        self.engine = engine
      }
      engine?.start(completionHandler: nil)
    } catch {
      logger.error("Haptics unavailable: \(error.localizedDescription, privacy: .public)")
    }
  }

  /// Follows the pull, where 1 is as far as the thread goes.
  func pull(to tension: Double) {
    let next = min(Int(tension * Double(Self.grainCount)), Self.grainCount)
    guard next != grain else { return }
    let isTightening = next > grain
    grain = next

    if next == Self.grainCount {
      play(Self.snap)
    } else if next > 0 {
      play(Self.grain(at: Float(next) / Float(Self.grainCount), isTightening: isTightening))
    }
  }

  func release() {
    grain = 0
  }

  private func play(_ events: [CHHapticEvent]) {
    guard let engine else { return }
    do {
      let player = try engine.makePlayer(with: CHHapticPattern(events: events, parameters: []))
      try player.start(atTime: CHHapticTimeImmediate)
    } catch {
      // The system can stop the engine at any time; the next pull starts it again.
      logger.debug("Haptic not played: \(error.localizedDescription, privacy: .public)")
    }
  }

  /// A tick for the thread's texture, over a hum that fills the time to the next one.
  private static func grain(at tension: Float, isTightening: Bool) -> [CHHapticEvent] {
    let strength = isTightening ? volume : volume / 2
    return [
      event(.hapticTransient, intensity: (0.3 + 0.4 * tension) * strength, sharpness: 0.3 + 0.4 * tension),
      event(.hapticContinuous, intensity: (0.25 + 0.45 * tension) * strength, sharpness: 0.1 + 0.4 * tension, duration: grainDuration),
    ]
  }

  /// The thread snaps: as hard as the phone can hit, with a body to it, and at full strength
  /// whatever the volume of the pull.
  private static let snap = [
    event(.hapticTransient, intensity: 1, sharpness: 0.6),
    event(.hapticContinuous, intensity: 1, sharpness: 0.4, duration: 0.05),
    event(.hapticContinuous, intensity: 0.4, sharpness: 0.2, at: 0.05, duration: 0.06),
  ]

  private static func event(
    _ type: CHHapticEvent.EventType,
    intensity: Float,
    sharpness: Float,
    at time: TimeInterval = 0,
    duration: TimeInterval = 0
  ) -> CHHapticEvent {
    CHHapticEvent(
      eventType: type,
      parameters: [
        CHHapticEventParameter(parameterID: .hapticIntensity, value: intensity),
        CHHapticEventParameter(parameterID: .hapticSharpness, value: sharpness),
      ],
      relativeTime: time,
      duration: duration
    )
  }
}
