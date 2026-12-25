import XCTest
import AshkanplayerCore
@testable import PluginEngine

final class LRCParserTests: XCTestCase {
    func testEnhancedLRCSortsChronologicallyAndExtractsWords() {
        let raw = """
        [00:20.00]Second line
        [00:10.00]<00:10.10>First <00:10.50>word
        """
        let doc = LRCParser.parse(raw, plainFallback: nil)
        XCTAssertTrue(doc.isSynced)
        XCTAssertTrue(doc.isEnhanced)
        XCTAssertEqual(doc.lines.count, 2)
        XCTAssertEqual(doc.lines[0].text, "First word")
        XCTAssertEqual(doc.lines[0].words.map(\.text), ["First", "word"])
        XCTAssertEqual(doc.lines[0].words.first?.startTime ?? 0, 10.10, accuracy: 0.01)
        XCTAssertEqual(doc.activeLineIndex(at: 15.0), 0)
        XCTAssertEqual(doc.activeLineIndex(at: 21.0), 1)
        XCTAssertNil(doc.activeLineIndex(at: 5.0))
        XCTAssertEqual(doc.activeWordIndex(in: 0, at: 10.55), 1)
    }

    func testMultiTimestampAndThreeDigitMilliseconds() {
        let raw = """
        [00:10.250][01:20.500]Chorus line
        [00:15.00]Verse line
        """
        let doc = LRCParser.parse(raw)
        XCTAssertEqual(doc.lines.count, 3)
        XCTAssertEqual(doc.lines[0].startTime, 10.25, accuracy: 0.001)
        XCTAssertEqual(doc.lines[0].text, "Chorus line")
        XCTAssertEqual(doc.lines[1].text, "Verse line")
        XCTAssertEqual(doc.lines[2].startTime, 80.5, accuracy: 0.001)
        XCTAssertEqual(doc.lines[2].text, "Chorus line")
    }

    func testEmptyLinesAndPlainFallback() {
        let raw = """
        [ar:Artist]
        [00:05.00]
        """
        let plain = "Line one\nLine two"
        let doc = LRCParser.parse(raw, plainFallback: plain)
        XCTAssertFalse(doc.isSynced)
        XCTAssertEqual(doc.lines.map(\.text), ["Line one", "Line two"])
        XCTAssertNil(doc.activeLineIndex(at: 1.0))
    }
}
