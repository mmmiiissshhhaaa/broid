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
    /// false or missing while a scan still has parts to listen to.
    var finished: Bool?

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

    /// Most recently worked on first.
    func all() -> [SavedSet] {
        let files = (try? FileManager.default.contentsOfDirectory(
            at: folder, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        func changed(_ file: URL) -> Date {
            (try? file.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast
        }
        return files.sorted { changed($0) > changed($1) }
            .compactMap { load(id: $0.deletingPathExtension().lastPathComponent) }
    }

    func delete(id: String) {
        try? FileManager.default.removeItem(at: file(id))
    }

    func save(_ set: SavedSet) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try JSONEncoder().encode(set).write(to: file(set.info.id), options: .atomic)
    }
}
