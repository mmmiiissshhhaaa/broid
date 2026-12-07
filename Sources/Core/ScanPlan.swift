import Foundation

/// Decides which parts of a set Shazam needs to hear.
enum ScanPlan {
    static let step = 30.0
    static let clipLength = 12.0
    /// A Shazam track counts once it has been heard at points this far apart;
    /// closer listens mostly re-read the same audio.
    static let proofGap = 30.0
    /// How far from a one-off match to listen again.
    static let recheck = 45.0
    /// Mentions further apart than this are separate plays (or a late comment).
    static let playGap = 300.0

    static func plays(_ times: [Double]) -> [[Double]] {
        var groups: [[Double]] = []
        for time in times.sorted() {
            if let last = groups.last?.last, time - last <= playGap {
                groups[groups.count - 1].append(time)
            } else {
                groups.append([time])
            }
        }
        return groups
    }

    /// The best-supported run of mentions: where the track most likely plays.
    static func mainPlay(_ track: NamedTrack, in comments: [Comment]) -> ClosedRange<Double>? {
        let times = track.comments.filter(comments.indices.contains).map { comments[$0].position }
        var best: [Double] = []
        for group in plays(times) where group.count > best.count { best = group }
        guard let first = best.first, let last = best.last else { return nil }
        return first...last
    }

    /// Start times of the clips to check: every 30 s segment that no confident
    /// comment name falls in.
    static func offsets(duration: Double, named: [NamedTrack], comments: [Comment]) -> [Double] {
        let covered = named.filter(\.confident).compactMap { mainPlay($0, in: comments) }
        return stride(from: 0, through: duration - clipLength, by: step).filter { start in
            !covered.contains { $0.lowerBound < start + step && $0.upperBound >= start }
        }
    }
}
