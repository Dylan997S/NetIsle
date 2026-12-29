import AVFAudio
import XCTest
@testable import NetIsle

final class InterfaceSoundTests: XCTestCase {
    @MainActor func testPlaybackRequiresActiveOptInAndQuietInterval() {
        XCTAssertTrue(InterfaceSounds.permitted(enabled: true, active: true, elapsed: 0.35))
        XCTAssertFalse(InterfaceSounds.permitted(enabled: false, active: true, elapsed: 20))
        XCTAssertFalse(InterfaceSounds.permitted(enabled: true, active: false, elapsed: 20))
        XCTAssertFalse(InterfaceSounds.permitted(enabled: true, active: true, elapsed: 0.34))
    }

    @MainActor func testShortSoundResourcesAreBundledAndDecodable() throws {
        for cue in InterfaceSounds.Cue.allCases {
            let url = try XCTUnwrap(Bundle.main.url(forResource: cue.rawValue, withExtension: "wav"))
            let player = try AVAudioPlayer(contentsOf: url)
            XCTAssertEqual(player.numberOfChannels, 1)
            XCTAssertGreaterThan(player.duration, 0.05)
            XCTAssertLessThan(player.duration, 0.2)
        }
    }
}
