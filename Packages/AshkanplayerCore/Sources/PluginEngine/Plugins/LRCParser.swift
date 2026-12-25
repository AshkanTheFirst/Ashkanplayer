import Foundation
import AshkanplayerCore

public enum LRCParser {
    private static let lineTagRegex = try! NSRegularExpression(pattern: #"\[(\d{1,3}):(\d{2})(?:[\.:](\d{1,3}))?\]"#)
    private static let wordTagRegex = try! NSRegularExpression(pattern: #"<(\d{1,3}):(\d{2})(?:[\.:](\d{1,3}))?>\s*([^<\r\n]*)"#)

    public static func parse(_ rawLRC: String, plainFallback: String? = nil, source: String = "LRCLIB") -> LyricDocument {
        var parsedLines: [LyricLine] = []
        var foundEnhanced = false

        let rawLines = rawLRC.components(separatedBy: .newlines)
        for rawLine in rawLines {
            let trimmed = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }

            let nsLine = trimmed as NSString
            let tagMatches = lineTagRegex.matches(in: trimmed, range: NSRange(location: 0, length: nsLine.length))
            guard !tagMatches.isEmpty else { continue }

            // Collect all leading timestamps (supports multi-timestamp chorus lines like [00:10.00][01:20.00]Text).
            var timestamps: [TimeInterval] = []
            var contentStart = 0
            for match in tagMatches {
                if match.range.location == contentStart {
                    if let seconds = parseTime(nsString: nsLine, match: match) {
                        timestamps.append(seconds)
                    }
                    contentStart = match.range.location + match.range.length
                } else {
                    break
                }
            }
            guard !timestamps.isEmpty else { continue }

            let content = nsLine.substring(from: contentStart).trimmingCharacters(in: .whitespaces)
            guard !content.isEmpty else { continue }

            let enhanced = parseEnhancedWords(from: content)
            if !enhanced.words.isEmpty {
                foundEnhanced = true
            }
            let displayText = enhanced.words.isEmpty ? content : enhanced.cleanText

            for ts in timestamps {
                let offset = ts - timestamps[0]
                let adjustedWords = enhanced.words.map { word in
                    LyricWord(
                        text: word.text,
                        startTime: word.startTime + offset,
                        endTime: word.endTime.map { $0 + offset }
                    )
                }
                parsedLines.append(LyricLine(startTime: ts, text: displayText, words: adjustedWords))
            }
        }

        if parsedLines.isEmpty {
            let fallbackText = plainFallback?.trimmingCharacters(in: .whitespacesAndNewlines)
            let plainLines = (fallbackText ?? "")
                .components(separatedBy: .newlines)
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
                .enumerated()
                .map { LyricLine(startTime: TimeInterval($0.offset), text: $0.element) }
            return LyricDocument(
                lines: plainLines,
                plainLyrics: fallbackText,
                isSynced: false,
                isEnhanced: false,
                source: source
            )
        }

        parsedLines.sort { lhs, rhs in
            lhs.startTime < rhs.startTime
        }

        for idx in 0..<parsedLines.count {
            if idx + 1 < parsedLines.count {
                parsedLines[idx].endTime = parsedLines[idx + 1].startTime
            }
        }

        let plainText = plainFallback ?? parsedLines.map(\.text).joined(separator: "\n")
        return LyricDocument(
            lines: parsedLines,
            plainLyrics: plainText,
            isSynced: true,
            isEnhanced: foundEnhanced,
            source: source
        )
    }

    private static func parseEnhancedWords(from content: String) -> (words: [LyricWord], cleanText: String) {
        let ns = content as NSString
        let matches = wordTagRegex.matches(in: content, range: NSRange(location: 0, length: ns.length))
        guard !matches.isEmpty else { return ([], content) }

        var rawWords: [(time: TimeInterval, text: String)] = []
        for match in matches {
            guard let ts = parseTime(nsString: ns, match: match) else { continue }
            let wordText = ns.substring(with: match.range(at: 4)).trimmingCharacters(in: .whitespaces)
            guard !wordText.isEmpty else { continue }
            rawWords.append((ts, wordText))
        }

        guard !rawWords.isEmpty else { return ([], content) }
        var words: [LyricWord] = []
        for idx in 0..<rawWords.count {
            let end = idx + 1 < rawWords.count ? rawWords[idx + 1].time : nil
            words.append(LyricWord(text: rawWords[idx].text, startTime: rawWords[idx].time, endTime: end))
        }
        return (words, words.map(\.text).joined(separator: " "))
    }

    private static func parseTime(nsString: NSString, match: NSTextCheckingResult) -> TimeInterval? {
        guard let minutes = Double(nsString.substring(with: match.range(at: 1))),
              let seconds = Double(nsString.substring(with: match.range(at: 2))) else {
            return nil
        }
        var fraction: Double = 0
        let fracRange = match.range(at: 3)
        if fracRange.location != NSNotFound {
            let fracString = nsString.substring(with: fracRange)
            if let value = Double(fracString) {
                switch fracString.count {
                case 1: fraction = value / 10.0
                case 2: fraction = value / 100.0
                default: fraction = value / pow(10.0, Double(fracString.count))
                }
            }
        }
        return minutes * 60.0 + seconds + fraction
    }
}
