import XCTest
import AshkanplayerCore
@testable import PluginEngine

final class RecommendationAndTasteTests: XCTestCase {
    func testExcludedPlaylistEventsDoNotAffectTopArtists() {
        let engine = OnDeviceTasteEngine()
        for _ in 0..<20 {
            engine.recordEvent(TasteEvent(
                trackID: "a1",
                title: "Sleep Rain",
                artist: "Artist A",
                kind: .complete,
                durationListened: 180,
                excludedFromTasteProfile: true
            ))
        }
        for _ in 0..<3 {
            engine.recordEvent(TasteEvent(
                trackID: "b1",
                title: "Favorite Song",
                artist: "Artist B",
                kind: .complete,
                durationListened: 200,
                excludedFromTasteProfile: false
            ))
        }

        XCTAssertEqual(engine.topArtists(limit: 1), ["Artist B"])
        let wrapped = engine.computePersonalWrapped()
        XCTAssertEqual(wrapped.totalPlays, 3)
        XCTAssertEqual(wrapped.topArtists.first?.name, "Artist B")
    }

    func testFewerRepeatsDemotesRecentlyPlayedTracks() {
        let tracks = (1...10).map {
            Track(id: "t\($0)", title: "Track \($0)", artist: "Artist", sourceKind: .youtubeMusic, sourceID: "t\($0)")
        }
        let recent: Set<String> = ["t1", "t2", "t3"]

        let result = SmartShuffleEngine.buildQueue(
            tracks: tracks,
            recommendations: [],
            smartShuffle: false,
            fewerRepeats: true,
            recentTrackIDs: recent
        )

        XCTAssertEqual(result.count, 10)
        let firstSeven = result.prefix(7).map(\.id)
        for id in recent {
            XCTAssertFalse(firstSeven.contains(id))
        }
    }

    func testSmartShuffleInterleavesRecommendations() {
        let base = (1...6).map {
            Track(id: "b\($0)", title: "Base \($0)", artist: "BaseArtist", sourceKind: .youtubeMusic, sourceID: "b\($0)")
        }
        let recs = (1...4).map {
            Track(id: "r\($0)", title: "Rec \($0)", artist: "RecArtist", sourceKind: .youtubeMusic, sourceID: "r\($0)")
        }

        let result = SmartShuffleEngine.buildQueue(
            tracks: base,
            recommendations: recs,
            smartShuffle: true,
            fewerRepeats: false,
            recentTrackIDs: []
        )

        XCTAssertEqual(result.count, 10)
        XCTAssertTrue(result[0].id.hasPrefix("b"))
        XCTAssertTrue(result[2].id.hasPrefix("r"))
    }
}
