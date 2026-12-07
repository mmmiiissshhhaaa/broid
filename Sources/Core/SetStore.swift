import Foundation

/// What is known about a set so far. Saved as work happens, so a rerun or an
/// interrupted scan never repeats a request.
struct SavedSet: Codable {
    var info: SetInfo
    /// nil until the comments have been read.
    var named: [NamedTrack]?
    /// What reading the comments cost, in dollars.
    var commentCost: Double?
    var clips: [ClipResult] = []

    var tracklist: [Entry] {
        Assembler.tracklist(named: named ?? [], comments: info.comments,
                            clips: clips, duration: info.duration)
    }
}

struct SetStore {
    let folder: URL

    static var standard: SetStore {
        SetStore(folder: FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Broid/sets"))
    }

    private func file(_ id: String) -> URL { folder.appendingPathComponent("\(id).json") }

    func load(id: String) -> SavedSet? {
        (try? Data(contentsOf: file(id))).flatMap { try? JSONDecoder().decode(SavedSet.self, from: $0) }
    }

    func all() -> [SavedSet] {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        return files.compactMap { load(id: $0.deletingPathExtension().lastPathComponent) }
    }

    func save(_ set: SavedSet) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try JSONEncoder().encode(set).write(to: file(set.info.id), options: .atomic)
    }
}
