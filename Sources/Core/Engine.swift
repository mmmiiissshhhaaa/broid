import Foundation

/// The whole job: link in, tracklist out. The app and the command line share it.
struct Engine {
    enum Progress {
        case fetching
        case readingComments(count: Int)
        case named(SavedSet)
        case gettingAudio(downloading: Bool)
        case scanning(done: Int, total: Int, SavedSet)
        case retrying(done: Int, total: Int, SavedSet)
        case confirming(done: Int, total: Int, SavedSet)
    }

    var store = SetStore.standard
    var downloads = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask)[0]
    let script: URL
    let apiKey: () async throws -> String

    /// `refresh` fetches the comments again, as listeners add names over time.
    func run(_ pasted: String, refresh: Bool = false,
             progress: (Progress) -> Void) async throws -> SavedSet {
        progress(.fetching)
        let info = try await Fetcher.info(for: pasted)
        var set = store.load(id: info.id) ?? SavedSet(info: info)
        if set.info.artwork == nil { set.info.artwork = info.artwork }
        if refresh || set.named == nil {
            set.info = info
            set.named = nil
            progress(.readingComments(count: info.comments.count))
            set.named = []
            set.commentCost = 0
            if !info.comments.isEmpty {
                (set.named, set.commentCost) = try await CommentExtractor.tracks(
                    title: info.title, comments: info.comments, key: try await apiKey())
            }
            try store.save(set)
        }
        set.finished = false
        progress(.named(set))

        let offsets = ScanPlan.offsets(duration: set.info.duration, named: set.named ?? [],
                                       comments: set.info.comments)
        var scanner: ShazamScanner?
        // Answers already saved cost nothing; the audio is only fetched when
        // something new has to be asked.
        func check(_ offset: Double, _ speed: Double) async throws -> ClipResult {
            try Task.checkCancellation()
            if let saved = set.clips.first(where: { $0.offset == offset && $0.speed == speed }) {
                return saved
            }
            if scanner == nil {
                var audio = await Fetcher.existingAudio(for: set.info.url, in: downloads)
                progress(.gettingAudio(downloading: audio == nil))
                if audio == nil {
                    audio = try await Fetcher.download(set.info.url, to: downloads, script: script)
                }
                scanner = try ShazamScanner(audio: audio!)
            }
            let result = try await scanner!.check(offset: offset, speed: speed)
            set.clips.append(result)
            try store.save(set)
            return result
        }

        // First pass: every uncovered part at normal speed.
        var missed: [Double] = []
        for (index, offset) in offsets.enumerated() {
            if try await check(offset, 1).match == nil { missed.append(offset) }
            progress(.scanning(done: index + 1, total: offsets.count, set))
        }
        // Second pass: whatever had no match, at other speeds.
        for (index, offset) in missed.enumerated() {
            for speed in ShazamScanner.retrySpeeds {
                if try await check(offset, speed).match != nil { break }
            }
            progress(.retrying(done: index + 1, total: missed.count, set))
        }
        // Third pass: listen again a little way from each one-off match.
        let once = Assembler.runs(set.clips.filter { offsets.contains($0.offset) }).filter { !$0.trusted }
        for (index, run) in once.enumerated() {
            let speed = set.clips.first { $0.offset == run.start && $0.match != nil }?.speed ?? 1
            let later = run.start + ScanPlan.recheck
            _ = try await check(later <= set.info.duration - ScanPlan.clipLength
                                ? later : run.start - ScanPlan.recheck, speed)
            progress(.confirming(done: index + 1, total: once.count, set))
        }
        set.finished = true
        try store.save(set)
        return set
    }
}
