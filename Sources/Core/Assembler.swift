import Foundation

/// Combines comment names and Shazam results into one tracklist.
/// Comments win; Shazam fills in around them.
enum Assembler {
    /// Matches of one track this close together are one play.
    private static let joinGap = 90.0
    /// Comment positions are rough, so "the same moment" is generous.
    private static let slack = 180.0
    /// Stretches longer than this with nothing named are listed as unknown.
    private static let unknownAfter = 180.0
    /// A comment marks one moment, not a whole track. Named only by that
    /// moment, a track is taken to play on for up to this long, or until the
    /// next track starts. What is left stays unknown rather than guessed.
    private static let commentPlay = 240.0

    static func tracklist(named: [NamedTrack], comments: [Comment],
                          clips: [ClipResult], duration: Double) -> [Entry] {
        var entries: [Entry] = named.compactMap { track in
            guard let play = ScanPlan.mainPlay(track, in: comments) else { return nil }
            return Entry(start: play.lowerBound, end: play.upperBound,
                         artist: track.artist, title: track.title, source: .listener,
                         trusted: track.confident, note: track.note, link: nil,
                         quote: quote(track, comments: comments, near: play))
        }
        for hit in runs(clips) {
            if let i = entries.firstIndex(where: { entry in
                entry.source != .shazam && sameTitle(entry.title, hit.title)
                    && hit.start <= entry.end + slack && hit.end >= entry.start - slack
            }) {
                // Two independent sources agree. Keep the listener's spelling.
                entries[i].source = .both
                entries[i].trusted = true
                entries[i].start = min(entries[i].start, hit.start)
                entries[i].end = max(entries[i].end, hit.end)
                entries[i].link = entries[i].link ?? hit.link
                entries[i].began = entries[i].began ?? hit.began
                if key(entries[i].artist) != key(hit.artist) {
                    let other = "Shazam says \(hit.artist) - \(hit.title)."
                    if !entries[i].note.contains(other) {
                        entries[i].note = [entries[i].note, other].filter { !$0.isEmpty }.joined(separator: " ")
                    }
                }
            } else {
                entries.append(hit)
            }
        }
        entries = deduped(entries.sorted { ($0.start, $0.end) < ($1.start, $1.end) })
        entries = lengthened(entries, duration: duration)
        entries += unknowns(entries, duration: duration)
        return estimated(entries.sorted { ($0.start, $0.end) < ($1.start, $1.end) },
                         duration: duration)
    }

    /// Estimates when each listed track played. The change to the next one is
    /// where Shazam's position in the track says it began, if that falls between
    /// the two; otherwise halfway between the last sign of one and the first
    /// sign of the next. (A DJ can start a track partway in, so check first.)
    private static func estimated(_ entries: [Entry], duration: Double) -> [Entry] {
        var rows = entries
        for i in rows.indices {
            (rows[i].from, rows[i].to) = (rows[i].start, rows[i].end)
        }
        let listed = rows.indices.filter { rows[$0].listed }
        guard let first = listed.first, let last = listed.last else { return rows }
        rows[first].from = 0
        rows[last].to = duration
        for (a, b) in zip(listed, listed.dropFirst()) {
            let (last, next) = (rows[a].end, rows[b].start)
            var change = next
            if last < next {
                change = (last + next) / 2
                if let began = rows[b].began, (last...next).contains(began) { change = began }
            }
            rows[a].to = change
            rows[b].from = change
        }
        return rows
    }

    /// The cited comment that best shows where the name came from.
    private static func quote(_ track: NamedTrack, comments: [Comment],
                              near play: ClosedRange<Double>) -> String? {
        let title = key(track.title.isEmpty ? track.artist : track.title)
        let cited = track.comments.filter(comments.indices.contains).map { comments[$0] }
        let best = cited.first { play.contains($0.position) && key($0.text).contains(title) } ?? cited.first
        return best.map { "Listener at \(clock($0.position)): “\($0.text)”" }
    }

    /// One row per play: a track that comes back within a few minutes, say
    /// either side of a blend, never stopped. One-offs don't count either way.
    private static func deduped(_ entries: [Entry]) -> [Entry] {
        var rows: [Entry] = []
        for entry in entries {
            if entry.listed, let i = rows.lastIndex(where: {
                $0.listed && sameTitle($0.title, entry.title) && key($0.artist) == key(entry.artist)
                    && entry.start - $0.end <= ScanPlan.playGap
            }) {
                rows[i].end = max(rows[i].end, entry.end)
                rows[i].trusted = rows[i].trusted || entry.trusted
                if rows[i].source != entry.source { rows[i].source = .both }
            } else {
                rows.append(entry)
            }
        }
        return rows
    }

    /// Joins repeated matches into plays and judges how far to trust each.
    static func runs(_ clips: [ClipResult]) -> [Entry] {
        var open: [(entry: Entry, last: Double)] = []
        for clip in clips.sorted(by: { $0.offset < $1.offset }) {
            guard let match = clip.match else { continue }
            let end = clip.offset + ScanPlan.clipLength
            if let i = open.lastIndex(where: {
                key($0.entry.artist) == key(match.artist) && key($0.entry.title) == key(match.title)
                    && clip.offset - $0.entry.end <= joinGap
            }) {
                open[i].entry.end = end
                open[i].last = clip.offset
            } else {
                // The DJ's speed decides how long the track's first part took.
                let rate = (1 + match.skew) / clip.speed
                open.append((Entry(start: clip.offset, end: end, artist: match.artist,
                                   title: match.title, source: .shazam, trusted: false,
                                   note: "", link: match.link,
                                   began: match.position.map { clip.offset - $0 / rate }), clip.offset))
            }
        }
        return open.map { run in
            var entry = run.entry
            // Tracks play for minutes: a real one is still there half a minute
            // later, while a chance match on a loop or vocal is gone.
            entry.trusted = run.last - entry.start >= ScanPlan.proofGap
            if !entry.trusted { entry.note = "Heard once; probably a chance match." }
            return entry
        }
    }

    /// Gives a track known only from one comment a plausible length.
    private static func lengthened(_ entries: [Entry], duration: Double) -> [Entry] {
        var rows = entries
        for i in rows.indices where rows[i].source == .listener && rows[i].end - rows[i].start < unknownAfter {
            let next = rows[(i + 1)...].first { $0.trusted && $0.start > rows[i].start }?.start ?? duration
            rows[i].end = max(rows[i].end, min(rows[i].start + commentPlay, next))
        }
        return rows
    }

    private static func unknowns(_ entries: [Entry], duration: Double) -> [Entry] {
        var gaps: [Entry] = []
        var reached = 0.0
        func gap(until: Double) {
            if until - reached > unknownAfter {
                gaps.append(Entry(start: reached, end: until, artist: "", title: "ID",
                                  source: .unknown, trusted: false, note: "", link: nil))
            }
        }
        for entry in entries where entry.trusted {
            gap(until: entry.start)
            reached = max(reached, entry.end)
        }
        gap(until: duration)
        return gaps
    }

    /// Lowercased words only, so punctuation and spacing don't matter.
    static func key(_ text: String) -> String {
        text.lowercased().folding(options: .diacriticInsensitive, locale: nil)
            .split { !$0.isLetter && !$0.isNumber }.joined(separator: " ")
    }

    /// Titles match ignoring bracketed mix names: "Spotlight (S.A.M. Edit)".
    static func sameTitle(_ a: String, _ b: String) -> Bool {
        func base(_ title: String) -> String {
            key(title.replacingOccurrences(of: #"[\(\[][^\)\]]*[\)\]]"#, with: "", options: .regularExpression))
        }
        let (x, y) = (base(a), base(b))
        return !x.isEmpty && x == y
    }
}
