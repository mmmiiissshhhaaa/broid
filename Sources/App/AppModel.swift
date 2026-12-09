import SwiftUI

/// What the window shows, and every scan that is running. Scans run side by
/// side, each with its own pace, and are told apart by a token because a set's
/// id is only known once its details arrive.
@MainActor
final class AppModel: ObservableObject {
    struct Job: Equatable {
        var token = UUID()
        /// nil until the set's details have arrived.
        var id: String?
        var stage = "Fetching the set…"
        var done = 0
        var total = 0
        var stopping = false

        /// 0...1 once the number of clips is known.
        var fraction: Double? { total > 0 ? Double(done) / Double(total) : nil }

        /// Shazam is asked about one clip about every 0.9 s.
        var timeLeft: String? {
            guard total > done, done > 0 else { return nil }
            let seconds = Double(total - done) * 0.9
            return seconds < 90 ? "about a minute left" : "about \(Int((seconds / 60).rounded(.up))) min left"
        }
    }

    @Published private(set) var sets: [SavedSet]
    /// The set on screen; nil shows the paste field.
    @Published var selection: String?
    @Published private(set) var jobs: [UUID: Job] = [:]
    /// Why a set's last scan stopped, by set id.
    @Published var errors: [String: String] = [:]
    /// A link that failed before its set was known.
    @Published var startError: String?

    private let store = SetStore.standard
    private var tasks: [UUID: Task<Void, Never>] = [:]

    init() {
        sets = store.all()
        selection = sets.first?.info.id
    }

    var selected: SavedSet? { sets.first { $0.info.id == selection } }

    func job(for id: String) -> Job? { jobs.values.first { $0.id == id } }
    /// Scans still fetching a set's details, which have no row in the list yet.
    var fetching: [Job] { jobs.values.filter { $0.id == nil } }

    func start(_ link: String, refresh: Bool = false) {
        startError = nil
        let token = UUID()
        jobs[token] = Job(token: token)
        let engine = Engine.standard
        tasks[token] = Task {
            do {
                let set = try await engine.run(link, refresh: refresh) { progress in
                    // A queue keeps the updates in order.
                    DispatchQueue.main.async { self.apply(progress, token) }
                }
                DispatchQueue.main.async {
                    self.upsert(set)
                    self.finish(token)
                }
            } catch {
                DispatchQueue.main.async {
                    if !(error is CancellationError) {
                        if let id = self.jobs[token]?.id {
                            self.errors[id] = error.localizedDescription
                        } else {
                            self.startError = error.localizedDescription
                        }
                    }
                    self.finish(token)
                }
            }
        }
    }

    func stop(_ id: String) {
        guard let token = job(for: id)?.token else { return }
        tasks[token]?.cancel()
        jobs[token]?.stage = "Stopping…"
        jobs[token]?.stopping = true
    }

    func delete(_ id: String) {
        guard job(for: id) == nil else { return }
        store.delete(id: id)
        errors[id] = nil
        sets.removeAll { $0.info.id == id }
        if selection == id { selection = nil }
    }

    private func finish(_ token: UUID) {
        jobs[token] = nil
        tasks[token] = nil
    }

    private func upsert(_ set: SavedSet) {
        if let i = sets.firstIndex(where: { $0.info.id == set.info.id }) {
            sets[i] = set
        } else {
            sets.insert(set, at: 0)
        }
    }

    private func apply(_ progress: Engine.Progress, _ token: UUID) {
        guard jobs[token] != nil else { return }
        func update(_ stage: String, _ done: Int, _ total: Int, _ set: SavedSet) {
            guard jobs[token] != nil, jobs[token]?.stopping != true else {
                upsert(set)
                return
            }
            jobs[token]?.id = set.info.id
            jobs[token]?.stage = stage
            jobs[token]?.done = done
            jobs[token]?.total = total
            upsert(set)
        }
        switch progress {
        case .fetching:
            jobs[token]?.stage = "Fetching the set…"
        case .readingComments(let count):
            jobs[token]?.stage = "Reading \(count) comments…"
        case .named(let set):
            // The same set pasted twice: keep the scan that is already running.
            if let other = job(for: set.info.id), other.token != token {
                tasks[token]?.cancel()
                finish(token)
                if selection == nil { selection = set.info.id }
                return
            }
            update("Getting ready to listen…", 0, 0, set)
            errors[set.info.id] = nil
            // Only follow it if the paste screen is still showing.
            if selection == nil { selection = set.info.id }
        case .gettingAudio(let downloading):
            jobs[token]?.stage = downloading ? "Downloading the audio…" : "Opening the audio…"
        case .scanning(let done, let total, let set):
            update("Listening with Shazam", done, total, set)
        case .retrying(let done, let total, let set):
            update("Trying other speeds", done, total, set)
        case .confirming(let done, let total, let set):
            update("Double-checking matches", done, total, set)
        }
    }
}
