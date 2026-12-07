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

    static func tracklist(named: [NamedTrack], comments: [Comment],
                          clips: [ClipResult], duration: Double) -> [Entry] {
        var entries: [Entry] = named.compactMap { track in
            guard let play = ScanPlan.mainPlay(track, in: comments) else { return nil }
            return Entry(start: play.lowerBound, end: play.upperBound,
                         artist: track.artist, title: track.title, source: .listener,
                         trusted: track.confident, note: track.note, link: nil)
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
        entries.sort { ($0.start, $0.end) < ($1.start, $1.end) }
        entries += unknowns(entries, duration: duration)
        return entries.sorted { ($0.start, $0.end) < ($1.start, $1.end) }
    }

    /// Joins repeated matches into plays and judges how far to trust each.
    static func runs(_ clips: [ClipResult]) -> [Entry] {
        var open: [(entry: Entry, count: Int)] = []
        for clip in clips.sorted(by: { $0.offset < $1.offset }) {
            guard let match = clip.match else { continue }
            let end = clip.offset + ScanPlan.clipLength
            if let i = open.lastIndex(where: {
                key($0.entry.artist) == key(match.artist) && key($0.entry.title) == key(match.title)
                    && clip.offset - $0.entry.end <= joinGap
            }) {
                open[i].entry.end = end
                open[i].count += 1
            } else {
                open.append((Entry(start: clip.offset, end: end, artist: match.artist,
                                   title: match.title, source: .shazam, trusted: false,
                                   note: "", link: match.link), 1))
            }
        }
        return open.map { run in
            var entry = run.entry
            // Tracks play for minutes: a real one is heard more than once,
            // while chance matches almost never repeat.
            entry.trusted = run.count >= 2
            if !entry.trusted { entry.note = "Heard once; probably a chance match." }
            return entry
        }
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
