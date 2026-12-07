import Foundation

/// Runs the command line tools Broid leans on.
enum Tools {
    /// Apps opened from Finder don't inherit the shell's PATH.
    private static let path = "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin"

    static func run(_ tool: String, _ arguments: [String]) async throws -> Data {
        try await Task.detached {
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
            process.arguments = [tool] + arguments
            var environment = ProcessInfo.processInfo.environment
            environment["PATH"] = path
            process.environment = environment
            let output = Pipe()
            // Errors go to a file so a chatty tool can't fill a pipe and hang.
            let errors = FileManager.default.temporaryDirectory
                .appendingPathComponent("broid-\(UUID().uuidString).log")
            FileManager.default.createFile(atPath: errors.path, contents: nil)
            defer { try? FileManager.default.removeItem(at: errors) }
            process.standardOutput = output
            process.standardError = try FileHandle(forWritingTo: errors)
            try process.run()
            let data = output.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            guard process.terminationStatus == 0 else {
                let log = (try? String(contentsOf: errors, encoding: .utf8)) ?? ""
                let last = log.split(separator: "\n").suffix(2).joined(separator: " ")
                throw BroidError("\(URL(fileURLWithPath: tool).lastPathComponent) failed: \(last)")
            }
            return data
        }.value
    }
}
