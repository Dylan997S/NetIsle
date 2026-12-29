import AVFAudio
import UIKit

/// Feedback is attached to a completed manual action, never a refresh, notification or power event.
@MainActor final class InterfaceSounds {
    enum Cue: String, CaseIterable {
        case route = "switch"
        case saved = "confirm"
    }

    static let preference = "isle.interfaceSounds"
    static let shared = InterfaceSounds()

    private var players: [Cue: AVAudioPlayer] = [:]
    private var lastPlayed = -Double.infinity

    static func permitted(enabled: Bool, active: Bool, elapsed: TimeInterval) -> Bool {
        enabled && active && elapsed >= 0.35
    }

    func play(_ cue: Cue) {
        let enabled = UserDefaults.standard.object(forKey: Self.preference) as? Bool ?? true
        let now = ProcessInfo.processInfo.systemUptime
        guard Self.permitted(
            enabled: enabled, active: UIApplication.shared.applicationState == .active,
            elapsed: now - lastPlayed
        ) else { return }
        do {
            if players[cue] == nil {
                guard let url = Bundle.main.url(forResource: cue.rawValue, withExtension: "wav") else { return }
                // Ambient mixes with other apps and honors the iPhone's silent mode.
                try AVAudioSession.sharedInstance().setCategory(.ambient)
                players[cue] = try AVAudioPlayer(contentsOf: url)
            }
            if let player = players[cue] {
                player.currentTime = 0
                if player.play() { lastPlayed = now }
            }
        } catch {
            // A missing audio route must never block the user's operation.
        }
    }

    func stop() {
        for player in players.values where player.isPlaying { player.stop() }
    }
}
