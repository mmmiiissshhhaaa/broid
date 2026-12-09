import Foundation

enum Fetcher {
    /// The set's details and comments. The audio isn't downloaded.
    static func info(for pasted: String) async throws -> SetInfo {
        guard var url = SoundCloudLink.clean(pasted) else {
            throw BroidError("That doesn't contain a SoundCloud link.")
        }
        if SoundCloudLink.isShort(url) {
            let (_, response) = try await URLSession.shared.data(from: url)
            guard let full = response.url.flatMap({ SoundCloudLink.clean($0.absoluteString) }) else {
                throw BroidError("Couldn't open that short link.")
            }
            url = full
        }
        let json = try await Tools.run("yt-dlp", [
            "--use-extractors", "soundcloud,SoundcloudEmbed",
            "--write-comments", "--skip-download", "-J", "--", url.absoluteString,
        ])
        return try parse(json)
    }

    static func parse(_ json: Data) throws -> SetInfo {
        struct Raw: Decodable {
            struct RawComment: Decodable {
                let author: String?
                let text: String?
                let start_time: Double?
            }
            let id: String
            let title: String
            let uploader: String?
            let webpage_url: String
            let duration: Double?
            let comments: [RawComment]?
            struct Picture: Decodable { let id: String?; let url: String? }
            let thumbnail: String?
            let thumbnails: [Picture]?
        }
        let raw = try JSONDecoder().decode(Raw.self, from: json)
        guard let duration = raw.duration else { throw BroidError("SoundCloud gave no length for this set.") }
        let comments = (raw.comments ?? []).compactMap { comment -> Comment? in
            guard let text = comment.text, let position = comment.start_time else { return nil }
            return Comment(author: comment.author ?? "?", text: text, position: position)
        }.sorted { $0.position < $1.position }
        let artwork = raw.thumbnails?.first { $0.id == "t500x500" }?.url ?? raw.thumbnail
        return SetInfo(id: raw.id, title: raw.title, uploader: raw.uploader ?? "",
                       url: raw.webpage_url, duration: duration, comments: comments,
                       artwork: artwork)
    }

    /// A copy already in the folder: an audio file whose tags carry the set's link.
    static func existingAudio(for url: String, in folder: URL) async -> URL? {
        let files = (try? FileManager.default.contentsOfDirectory(
            at: folder, includingPropertiesForKeys: nil)) ?? []
        for file in files where ["mp3", "m4a"].contains(file.pathExtension.lowercased()) {
            let tags = try? await Tools.run("ffprobe", [
                "-v", "error", "-show_entries", "format_tags=comment,purl",
                "-of", "default=nw=1:nk=1", file.path,
            ])
            let lines = String(decoding: tags ?? Data(), as: UTF8.self).split(separator: "\n")
            if lines.contains(where: { $0 == url }) { return file }
        }
        return nil
    }

    /// Downloads with DownCloud's script and returns the new file.
    static func download(_ url: String, to folder: URL, script: URL) async throws -> URL {
        let output = try await Tools.run("/bin/bash", [script.path, url, folder.path])
        guard let path = String(decoding: output, as: UTF8.self).split(separator: "\n").last else {
            throw BroidError("The download finished without a file.")
        }
        return URL(fileURLWithPath: String(path))
    }
}
