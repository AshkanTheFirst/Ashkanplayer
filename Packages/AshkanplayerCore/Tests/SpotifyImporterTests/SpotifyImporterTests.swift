import XCTest
import AshkanplayerCore
@testable import SpotifyImporter

final class SpotifyImporterTests: XCTestCase {
    func testParseExportifyCSVHandlesQuotedCommasAndMissingISRC() throws {
        let csv = """
        "Track URI","Track Name","Album Name","Artist Name(s)","Release Date","Duration (ms)","Added By","Added At","Genres","Record Label","ISRC"
        "spotify:track:111","Hello, World","Debut Album","Nova, Guest","2024-01-01","210000","ashkan","2024-02-01","Pop","Label",""
        "spotify:track:222","Midnight","Night","Echo","2023-05-05","185000","ashkan","2024-02-02","Synth","Indie","USABC2300001"
        """
        let entries = try SpotifyExportParser.parseExportifyCSV(csv)
        XCTAssertEqual(entries.count, 2)
        XCTAssertEqual(entries[0].title, "Hello, World")
        XCTAssertEqual(entries[0].spotifyURI, "spotify:track:111")
        XCTAssertEqual(entries[0].durationSeconds ?? 0, 210.0, accuracy: 0.01)
        XCTAssertNil(entries[0].isrc)
        XCTAssertEqual(entries[1].isrc, "USABC2300001")
    }

    func testParseYourLibraryJSONExtractsLikedTracks() throws {
        let json = """
        {
          "tracks": [
            {"artist": "Artist One", "album": "Album One", "track": "Song One", "uri": "spotify:track:aaa"},
            {"artist": "Artist Two", "album": "Album Two", "track": "Song Two", "uri": "spotify:track:bbb"}
          ]
        }
        """
        let entries = try SpotifyExportParser.parseYourLibraryJSON(Data(json.utf8))
        XCTAssertEqual(entries.count, 2)
        XCTAssertEqual(entries[0].title, "Song One")
        XCTAssertEqual(entries[1].artist, "Artist Two")
        XCTAssertEqual(entries[1].spotifyURI, "spotify:track:bbb")
    }

    func testNonDestructiveMergePreservesOrderAndDeduplicates() {
        let a = Track(id: "1", title: "Alpha", artist: "Art", sourceKind: .youtubeMusic, sourceID: "1", spotifyURI: "spotify:track:a")
        let b = Track(id: "2", title: "Beta", artist: "Art", sourceKind: .youtubeMusic, sourceID: "2", spotifyURI: "spotify:track:b")
        let c = Track(id: "3", title: "Gamma", artist: "Art", sourceKind: .youtubeMusic, sourceID: "3", spotifyURI: "spotify:track:c")
        let bDup = Track(id: "99", title: "Beta (Remastered)", artist: "Art", sourceKind: .jamendo, sourceID: "99", spotifyURI: "spotify:track:b")

        let merged = PlaylistMergeService.merge(existing: [a, b], incoming: [bDup, c, a])
        XCTAssertEqual(merged.mergedTracks.map(\.title), ["Alpha", "Beta", "Gamma"])
        XCTAssertEqual(merged.addedCount, 1)
        XCTAssertEqual(merged.skippedDuplicateCount, 2)
    }

    func testTrackMatcherPrefersExactArtistTitleAndDurationWithinTolerance() {
        let entry = ImportedSpotifyEntry(title: "Sunset Drive", artist: "Mirage", durationSeconds: 200)
        let remix = Track(id: "r1", title: "Sunset Drive Live", artist: "Mirage", duration: 290, sourceKind: .youtubeMusic, sourceID: "r1")
        let exact = Track(id: "e1", title: "Sunset Drive (Official Audio)", artist: "Mirage", duration: 201, sourceKind: .youtubeMusic, sourceID: "e1")

        let match = TrackMatcher.match(entry, candidates: [remix, exact])
        XCTAssertEqual(match.bestMatch?.id, "e1")
        XCTAssertTrue(match.isHighConfidence)
    }

    func testPublicEmbedHTMLFlags100TrackCap() throws {
        let trackObjects = (1...100).map {
            #"{"title":"Track \#($0)","subtitle":"Artist","uri":"spotify:track:\#($0)","duration":180000}"#
        }.joined(separator: ",")
        let html = """
        <html><body><script id="__NEXT_DATA__" type="application/json">
        {"props":{"pageProps":{"state":{"data":{"entity":{"name":"Big Playlist","trackList":[\(trackObjects)]}}}}}}
        </script></body></html>
        """
        let result = try SpotifyExportParser.parsePublicEmbedHTML(html)
        XCTAssertEqual(result.name, "Big Playlist")
        XCTAssertEqual(result.entries.count, 100)
        XCTAssertTrue(result.isTruncatedAt100Cap)
    }
}
