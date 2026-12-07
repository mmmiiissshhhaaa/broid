// Test: does ShazamKit work with this signing setup, and what does it find?
// Usage: ShazamTest <audio file> <seconds> [<seconds> ...]
import AVFoundation
import ShazamKit

func signature(_ file: AVAudioFile, at seconds: Double) throws -> SHSignature {
    let source = file.processingFormat
    file.framePosition = AVAudioFramePosition(seconds * source.sampleRate)
    let input = AVAudioPCMBuffer(pcmFormat: source, frameCapacity: AVAudioFrameCount(12 * source.sampleRate))!
    try file.read(into: input)
    let mono = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1)!
    let output = AVAudioPCMBuffer(pcmFormat: mono, frameCapacity: AVAudioFrameCount(12.5 * 44_100))!
    var fed = false
    var failure: NSError?
    AVAudioConverter(from: source, to: mono)!.convert(to: output, error: &failure) { _, status in
        status.pointee = fed ? .endOfStream : .haveData
        defer { fed = true }
        return fed ? nil : input
    }
    if let failure { throw failure }
    output.frameLength = min(output.frameLength, AVAudioFrameCount(11.9 * 44_100))
    let generator = SHSignatureGenerator()
    try generator.append(output, at: nil)
    return generator.signature()
}

func clock(_ s: Double) -> String { String(format: "%d:%02d:%02d", Int(s) / 3600, Int(s) % 3600 / 60, Int(s) % 60) }

setvbuf(stdout, nil, _IOLBF, 0)
let arguments = CommandLine.arguments
let file = try AVAudioFile(forReading: URL(fileURLWithPath: arguments[1]))
let session = SHSession()
for seconds in arguments.dropFirst(2).compactMap(Double.init) {
    let query = try signature(file, at: seconds)
    // Apple refuses the odd request (error 202), so wait longer and try again.
    var waits = [10.0, 30, 60]
    var result = await session.result(from: query)
    while case .error(let error, _) = result, !waits.isEmpty {
        let wait = waits.removeFirst()
        print(clock(seconds), "error \((error as NSError).code), retrying in \(Int(wait)) s")
        try await Task.sleep(for: .seconds(wait))
        result = await session.result(from: query)
    }
    switch result {
    case .match(let match):
        let item = match.mediaItems.first
        print(clock(seconds), "MATCH", item?.artist ?? "?", "-", item?.title ?? "?",
              String(format: "(skew %+.3f)", item?.frequencySkew ?? 0))
    case .noMatch:
        print(clock(seconds), "no match")
    case .error:
        print(clock(seconds), "gave up")
    }
    try await Task.sleep(for: .seconds(3.2))
}
