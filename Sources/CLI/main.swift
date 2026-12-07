// Usage: broid <soundcloud link> [--refresh] [--all]
import Foundation

setvbuf(stdout, nil, _IOLBF, 0)
var arguments = Array(CommandLine.arguments.dropFirst())
let refresh = arguments.contains("--refresh")
let all = arguments.contains("--all")
arguments.removeAll { $0 == "--refresh" || $0 == "--all" }
guard !arguments.isEmpty else {
    print("usage: broid <soundcloud link> [--refresh] [--all]")
    exit(1)
}

let engine = Engine(
    script: Bundle.main.url(forResource: "scdl", withExtension: "sh")!,
    apiKey: {
        // Read through `security`, which saved it, so macOS doesn't prompt.
        let data = try? await Tools.run("/usr/bin/security",
                                        ["find-generic-password", "-s", "broid-anthropic", "-w"])
        let key = String(decoding: data ?? Data(), as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else {
            throw BroidError(#"No API key. Run: security add-generic-password -a "$USER" -s broid-anthropic -w"#)
        }
        return key
    })

do {
    let set = try await engine.run(arguments.joined(separator: " "), refresh: refresh) { progress in
        switch progress {
        case .fetching: print("Fetching the set…")
        case .readingComments(let count): print("Reading \(count) comments…")
        case .named(let set):
            let cost = set.commentCost.map { String(format: " (Claude cost $%.3f)", $0) } ?? ""
            print("Comments name \(set.named?.count ?? 0) tracks\(cost).")
        case .gettingAudio(let downloading): print(downloading ? "Downloading the audio…" : "Using the copy in Downloads.")
        case .scanning(let done, let total, _) where done % 10 == 0 || done == total:
            print("Shazam \(done)/\(total)")
        case .retrying(let done, let total, _) where done % 5 == 0 || done == total:
            print("Retrying at other speeds \(done)/\(total)")
        case .confirming(let done, let total, _) where done % 10 == 0 || done == total:
            print("Double-checking one-off matches \(done)/\(total)")
        default: break
        }
    }
    print("\n\(set.info.title)\n")
    let entries = set.tracklist
    for entry in entries where all || entry.listed {
        let name = entry.source == .unknown ? "ID"
            : "\(entry.artist.isEmpty ? "?" : entry.artist) - \(entry.title.isEmpty ? "?" : entry.title)"
        let source = entry.source == .unknown ? "" : "  [\(entry.source.rawValue)\(entry.trusted ? "" : ", possible")]"
        print("\(clock(entry.from)) – \(clock(entry.to))  \(name)\(source)")
    }
    let hidden = entries.filter { !$0.listed }.count
    if !all && hidden > 0 { print("\n\(hidden) one-off matches hidden (--all shows them).") }
} catch {
    FileHandle.standardError.write(Data("error: \(error.localizedDescription)\n".utf8))
    exit(1)
}
