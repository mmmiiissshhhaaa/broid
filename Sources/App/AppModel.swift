import SwiftUI

/// What the window shows, and the one scan that may be running.
@MainActor
final class AppModel: ObservableObject {
    struct Job: Equatable {
        /// nil until the set's details have arrived.
        var id: String?
        var stage = "Fetching the set…"
        var done = 0
        var total = 0

        /// Shazam is asked about one clip every second or so.
        var timeLeft: String? {
            guard total > done, done > 0 else { return nil }
            let minutes = Int((Double(total - done) * 1.4 / 60).rounded(.up))
            return "about \(minutes) min left"
        }
    }

    @Published private(set) var sets: [SavedSet]
    /// The set on screen; nil shows the paste field.
    @Published var selection: String?
    @Published private(set) var job: Job?
    @Published var error: String?

    private let engine = Engine.standard
    private var task: Task<Void, Never>?

    init() {
        sets = engine.store.all()
        selection = sets.first?.info.id
    }

    var selected: SavedSet? { sets.first { $0.info.id == selection } }

    /// One at a time: two scans at once would get Shazam requests refused.
    func start(_ link: String, refresh: Bool = false) {
        guard job == nil else { return }
        error = nil
        job = Job()
        task = Task { [engine] in
            do {
                let set = try await engine.run(link, refresh: refresh) { progress in
                    // A queue keeps the updates in order.
                    DispatchQueue.main.async { self.apply(progress) }
                }
                DispatchQueue.main.async {
                    self.upsert(set)
                    self.job = nil
                }
            } catch {
                DispatchQueue.main.async {
                    if !Task.isCancelled && !(error is CancellationError) {
                        self.error = error.localizedDescription
                    }
                    self.job = nil
                }
            }
        }
    }

    func stop() {
        task?.cancel()
        job?.stage = "Stopping…"
    }

    func delete(_ id: String) {
        guard job?.id != id else { return }
        engine.store.delete(id: id)
        sets.removeAll { $0.info.id == id }
        if selection == id { selection = nil }
    }

    private func upsert(_ set: SavedSet) {
        if let i = sets.firstIndex(where: { $0.info.id == set.info.id }) {
            sets[i] = set
        } else {
            sets.insert(set, at: 0)
        }
    }

    private func apply(_ progress: Engine.Progress) {
        guard job != nil else { return }
        func update(_ stage: String, _ done: Int, _ total: Int, _ set: SavedSet) {
            job = Job(id: set.info.id, stage: stage, done: done, total: total)
            upsert(set)
        }
        switch progress {
        case .fetching:
            job?.stage = "Fetching the set…"
        case .readingComments(let count):
            job?.stage = "Reading \(count) comments…"
        case .named(let set):
            update("Getting ready to listen…", 0, 0, set)
            selection = set.info.id
        case .gettingAudio(let downloading):
            job?.stage = downloading ? "Downloading the audio…" : "Opening the audio…"
        case .scanning(let done, let total, let set):
            update("Listening with Shazam", done, total, set)
        case .retrying(let done, let total, let set):
            update("Trying other speeds", done, total, set)
        case .confirming(let done, let total, let set):
            update("Double-checking matches", done, total, set)
        }
    }
}
