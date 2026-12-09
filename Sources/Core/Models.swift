import Foundation

/// A listener comment and where in the set it was posted.
struct Comment: Codable, Equatable {
    let author: String
    let text: String
    let position: Double
}

struct SetInfo: Codable, Equatable {
    let id: String
    let title: String
    let uploader: String
    let url: String
    let duration: Double
    let comments: [Comment]
    /// The set's cover picture.
    var artwork: String? = nil
}

/// A track named in the comments. `comments` are indexes into the set's comments.
struct NamedTrack: Codable, Equatable {
    let artist: String
    let title: String
    let confident: Bool
    let note: String
    let comments: [Int]

    enum CodingKeys: String, CodingKey {
        case artist, title, confident, note
        case comments = "comment_ids"
    }
}

/// What Shazam said about the clip starting at `offset`, played at `speed`.
struct ClipResult: Codable, Equatable {
    let offset: Double
    let speed: Double
    /// nil when Shazam had no match.
    let match: Match?

    struct Match: Codable, Equatable {
        let artist: String
        let title: String
        /// How far the audio's pitch is from the released recording; 0 is exact.
        let skew: Double
        let link: String?
        /// Where in the released track the clip matched, in seconds.
        var position: Double? = nil
    }
}

enum Source: String, Codable {
    case listener = "listener"
    case shazam = "shazam"
    case both = "listener + shazam"
    case unknown = "unknown"
}

/// One row of the finished tracklist.
struct Entry: Codable, Equatable {
    /// First and last moment there's evidence for it.
    var start: Double
    var end: Double
    var artist: String
    var title: String
    var source: Source
    /// false for rows worth double-checking.
    var trusted: Bool
    var note: String
    var link: String?
    /// The listener comment that named it.
    var quote: String? = nil
    /// When the track would have begun, going by where in it Shazam matched.
    var began: Double? = nil
    /// Estimate of when it played, filled in once the whole list is known.
    var from = 0.0
    var to = 0.0

    /// Shazam one-offs are kept but left out of the tracklist.
    var listed: Bool { source != .shazam || trusted }
}

struct BroidError: LocalizedError {
    let errorDescription: String?
    init(_ message: String) { errorDescription = message }
}

func clock(_ seconds: Double) -> String {
    let s = Int(seconds)
    return String(format: "%d:%02d:%02d", s / 3600, s % 3600 / 60, s % 60)
}
