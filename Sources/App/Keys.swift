import Foundation

/// The Anthropic key, kept in the Keychain. Read and written through
/// `security`, so the window and the command line share it without prompts.
enum Keys {
    private static let service = "broid-anthropic"

    static func read() async -> String? {
        let data = try? await Tools.run("/usr/bin/security", ["find-generic-password", "-s", service, "-w"])
        let key = String(decoding: data ?? Data(), as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        return key.isEmpty ? nil : key
    }

    static func save(_ key: String) throws {
        // Sent on standard input so the key never shows in the process list.
        let clean = key.filter { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/security")
        process.arguments = ["-i"]
        let input = Pipe()
        process.standardInput = input
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        input.fileHandleForWriting.write(Data(
            "add-generic-password -U -a \(NSUserName()) -s \(service) -w \(clean)\n".utf8))
        try input.fileHandleForWriting.close()
        process.waitUntilExit()
        guard process.terminationStatus == 0 else { throw BroidError("Couldn't save the key to the Keychain.") }
    }
}

extension Engine {
    static var standard: Engine {
        Engine(script: Bundle.main.url(forResource: "scdl", withExtension: "sh")!, apiKey: {
            guard let key = await Keys.read() else {
                throw BroidError("No Anthropic API key yet. Add it in Broid’s Settings (⌘,).")
            }
            return key
        })
    }
}
