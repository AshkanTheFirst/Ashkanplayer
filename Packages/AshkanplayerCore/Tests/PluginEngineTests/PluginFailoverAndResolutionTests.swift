import XCTest
import AshkanplayerCore
@testable import PluginEngine

final class MockURLProtocol: URLProtocol {
    static var handler: ((URLRequest) throws -> (HTTPURLResponse, Data))?

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let handler = Self.handler else {
            client?.urlProtocol(self, didFailWithError: URLError(.badURL))
            return
        }
        do {
            let (response, data) = try handler(request)
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}

    static func makeSession() -> URLSession {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MockURLProtocol.self]
        return URLSession(configuration: config)
    }
}

final class PluginFailoverAndResolutionTests: XCTestCase {
    override func tearDown() {
        MockURLProtocol.handler = nil
        super.tearDown()
    }

    func testPipedFailsOverOn503ToHealthyInstance() async throws {
        var attemptedHosts: [String] = []
        MockURLProtocol.handler = { request in
            let url = request.url!
            attemptedHosts.append(url.host ?? "")
            if url.host == "down.piped.example" {
                let resp = HTTPURLResponse(url: url, statusCode: 503, httpVersion: nil, headerFields: nil)!
                return (resp, Data())
            }
            let json = """
            {
              "audioStreams": [
                {"url": "https://cdn.example/audio160.webm", "codec": "opus", "mimeType": "audio/webm", "bitrate": 160000},
                {"url": "https://cdn.example/audio256.m4a", "codec": "mp4a.40.2", "mimeType": "audio/mp4", "bitrate": 256000}
              ]
            }
            """
            let resp = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (resp, Data(json.utf8))
        }

        let plugin = PipedInvidiousPlugin(
            instances: [
                URL(string: "https://down.piped.example")!,
                URL(string: "https://healthy.piped.example")!
            ],
            session: MockURLProtocol.makeSession()
        )
        let track = Track(id: "yt:abc123", title: "Test Song", artist: "Artist", duration: 200, sourceKind: .youtubeMusic, sourceID: "abc123")
        let stream = try await plugin.resolveStream(for: track, preferredQuality: .veryHigh)

        XCTAssertEqual(attemptedHosts, ["down.piped.example", "healthy.piped.example"])
        XCTAssertEqual(stream.url.absoluteString, "https://cdn.example/audio256.m4a")
        XCTAssertEqual(stream.bitrateKbps, 256)
        XCTAssertEqual(stream.codec, "aac")
        XCTAssertFalse(stream.isLossless)
    }

    func testLosslessPreferenceSelectsJamendoFLACWhenExactTrackMatches() async throws {
        MockURLProtocol.handler = { request in
            let url = request.url!
            let json: String
            if url.host == "api.jamendo.com" {
                json = """
                {
                  "results": [{
                    "id": "j1",
                    "name": "Starlight",
                    "duration": 210,
                    "artist_name": "Nova",
                    "audio": "https://cdn.jamendo.com/j1.flac"
                  }]
                }
                """
            } else if url.host == "archive.org" {
                json = """{"response":{"docs":[]}}"""
            } else {
                json = """{"audioStreams":[{"url":"https://cdn.example/a.opus","codec":"opus","bitrate":160000}]}"""
            }
            let resp = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (resp, Data(json.utf8))
        }

        let session = MockURLProtocol.makeSession()
        let registry = PluginRegistry(
            pipedPlugin: PipedInvidiousPlugin(instances: [URL(string: "https://piped.example")!], session: session),
            jamendoPlugin: JamendoPlugin(session: session),
            archivePlugin: InternetArchivePlugin(session: session),
            session: session
        )

        let track = Track(id: "yt:s1", title: "Starlight", artist: "Nova", duration: 211, sourceKind: .youtubeMusic, sourceID: "s1")
        let stream = try await registry.resolveBestStream(for: track, preferredQuality: .lossless)

        XCTAssertTrue(stream.isLossless)
        XCTAssertEqual(stream.codec, "FLAC")
        XCTAssertEqual(stream.sourceKind, .jamendo)
    }

    func testStudioTrackDoesNotMismatchToLiveBootlegOnArchive() async throws {
        MockURLProtocol.handler = { request in
            let url = request.url!
            let json: String
            if url.host == "api.jamendo.com" {
                json = """{"results":[]}"""
            } else if url.host == "archive.org" && url.path.contains("advancedsearch") {
                json = """
                {
                  "response": {
                    "docs": [{
                      "identifier": "bootleg123",
                      "title": "Echoes",
                      "creator": "Space Band"
                    }]
                  }
                }
                """
            } else {
                json = """
                {
                  "audioStreams": [{
                    "url": "https://cdn.yt.example/studio.opus",
                    "codec": "opus",
                    "mimeType": "audio/webm",
                    "bitrate": 160000
                  }]
                }
                """
            }
            let resp = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)!
            return (resp, Data(json.utf8))
        }

        let studio = Track(id: "yt:e1", title: "Echoes", artist: "Space Band", duration: 210, sourceKind: .youtubeMusic, sourceID: "e1")
        let liveBootleg = Track(id: "archive:b1", title: "Echoes", artist: "Space Band", duration: 620, sourceKind: .internetArchive, sourceID: "b1")
        XCTAssertFalse(PluginRegistry.isStrictMetadataMatch(target: studio, candidate: liveBootleg))

        let session = MockURLProtocol.makeSession()
        let registry = PluginRegistry(
            pipedPlugin: PipedInvidiousPlugin(instances: [URL(string: "https://piped.example")!], session: session),
            jamendoPlugin: JamendoPlugin(session: session),
            archivePlugin: InternetArchivePlugin(session: session),
            session: session
        )
        let resolved = try await registry.resolveBestStream(for: studio, preferredQuality: .lossless)
        XCTAssertEqual(resolved.sourceKind, .youtubeMusic)
        XCTAssertFalse(resolved.isLossless)
    }
}
