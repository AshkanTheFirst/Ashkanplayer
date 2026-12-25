import Foundation

public struct LyricWord: Identifiable, Codable, Hashable, Sendable {
    public let id: String
    public let text: String
    public let startTime: TimeInterval
    public let endTime: TimeInterval?

    public init(id: String = UUID().uuidString, text: String, startTime: TimeInterval, endTime: TimeInterval? = nil) {
        self.id = id
        self.text = text
        self.startTime = startTime
        self.endTime = endTime
    }
}

public struct LyricLine: Identifiable, Codable, Hashable, Sendable {
    public let id: String
    public let startTime: TimeInterval
    public var endTime: TimeInterval?
    public let text: String
    public let words: [LyricWord]

    public init(
        id: String = UUID().uuidString,
        startTime: TimeInterval,
        endTime: TimeInterval? = nil,
        text: String,
        words: [LyricWord] = []
    ) {
        self.id = id
        self.startTime = startTime
        self.endTime = endTime
        self.text = text
        self.words = words
    }

    public var hasWordTimings: Bool {
        !words.isEmpty
    }
}

public struct LyricDocument: Identifiable, Codable, Hashable, Sendable {
    public let id: String
    public let lines: [LyricLine]
    public let plainLyrics: String?
    public let isSynced: Bool
    public let isEnhanced: Bool
    public let source: String

    public init(
        id: String = UUID().uuidString,
        lines: [LyricLine],
        plainLyrics: String? = nil,
        isSynced: Bool,
        isEnhanced: Bool = false,
        source: String = "LRCLIB"
    ) {
        self.id = id
        self.lines = lines
        self.plainLyrics = plainLyrics
        self.isSynced = isSynced
        self.isEnhanced = isEnhanced
        self.source = source
    }

    /// Returns the index of the active lyric line for a given playback timestamp,
    /// or nil if playback is before the first timestamped line or document is unsynced.
    public func activeLineIndex(at time: TimeInterval) -> Int? {
        guard isSynced, !lines.isEmpty else { return nil }
        guard time >= lines[0].startTime else { return nil }

        var low = 0
        var high = lines.count - 1
        var best = 0
        while low <= high {
            let mid = (low + high) / 2
            if lines[mid].startTime <= time {
                best = mid
                low = mid + 1
            } else {
                high = mid - 1
            }
        }
        return best
    }

    public func activeWordIndex(in lineIndex: Int, at time: TimeInterval) -> Int? {
        guard lines.indices.contains(lineIndex) else { return nil }
        let words = lines[lineIndex].words
        guard !words.isEmpty, time >= words[0].startTime else { return nil }
        var best = 0
        for (idx, word) in words.enumerated() {
            if word.startTime <= time {
                best = idx
            } else {
                break
            }
        }
        return best
    }
}
