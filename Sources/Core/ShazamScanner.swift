import AVFoundation
import ShazamKit

/// One question to Shazam, through the callback API. The async `result(from:)`
/// crashed after a dozen or so clips in a row.
private final class Request: NSObject, SHSessionDelegate, @unchecked Sendable {
    enum Answer {
        case match(SHMatch)
        case noMatch
        case failed(Error)
    }

    private let session = SHSession()
    private let lock = NSLock()
    private var waiting: CheckedContinuation<Answer, Never>?

    func result(for signature: SHSignature) async -> Answer {
        await withCheckedContinuation { continuation in
            lock.withLock { waiting = continuation }
            session.delegate = self
            session.match(signature)
        }
    }

    private func finish(_ answer: Answer) {
        let continuation = lock.withLock {
            defer { waiting = nil }
            return waiting
        }
        if continuation == nil { NSLog("Broid: Shazam answered one request twice") }
        continuation?.resume(returning: answer)
    }

    func session(_ session: SHSession, didFind match: SHMatch) {
        finish(.match(match))
    }

    func session(_ session: SHSession, didNotFindMatchFor signature: SHSignature, error: Error?) {
        finish(error.map(Answer.failed) ?? .noMatch)
    }
}

/// Asks Shazam about 12 s clips of an audio file, one at a time and politely.
final class ShazamScanner {
    /// Speeds to retry an unmatched clip at, undoing a DJ's pitch fader.
    static let retrySpeeds = [0.96, 1.04, 0.92, 1.08]
    private static let spacing = Duration.seconds(1.0)

    private let file: AVAudioFile
    private var lastRequest = ContinuousClock.now - spacing

    init(audio: URL) throws {
        file = try AVAudioFile(forReading: audio)
    }

    /// The clip played at `speed`: reading the samples as if recorded at a
    /// different rate changes pitch and tempo together, like a turntable.
    func signature(at offset: Double, speed: Double) throws -> SHSignature {
        let source = file.processingFormat
        let rate = source.sampleRate
        file.framePosition = AVAudioFramePosition(offset * rate)
        let wanted = AVAudioFrameCount(ScanPlan.clipLength * speed * rate)
        guard let read = AVAudioPCMBuffer(pcmFormat: source, frameCapacity: wanted),
              let retimed = AVAudioFormat(standardFormatWithSampleRate: rate * speed,
                                          channels: source.channelCount),
              let input = AVAudioPCMBuffer(pcmFormat: retimed, frameCapacity: wanted),
              let mono = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1),
              let output = AVAudioPCMBuffer(pcmFormat: mono, frameCapacity: 13 * 44_100),
              let converter = AVAudioConverter(from: retimed, to: mono)
        else { throw BroidError("Couldn't prepare audio at \(clock(offset)).") }
        try file.read(into: read, frameCount: wanted)
        input.frameLength = read.frameLength
        for channel in 0..<Int(source.channelCount) {
            input.floatChannelData![channel].update(from: read.floatChannelData![channel],
                                                    count: Int(read.frameLength))
        }
        var fed = false
        var failure: NSError?
        converter.convert(to: output, error: &failure) { _, status in
            status.pointee = fed ? .endOfStream : .haveData
            defer { fed = true }
            return fed ? nil : input
        }
        if let failure { throw failure }
        // Shazam rejects signatures over 12 s.
        output.frameLength = min(output.frameLength, AVAudioFrameCount(11.9 * 44_100))
        let generator = SHSignatureGenerator()
        try generator.append(output, at: nil)
        return generator.signature()
    }

    func check(offset: Double, speed: Double) async throws -> ClipResult {
        let query = try signature(at: offset, speed: speed)
        // Apple refuses the odd request (error 202), so wait longer and retry.
        var waits = [10.0, 30, 60]
        while true {
            try await ContinuousClock().sleep(until: lastRequest + Self.spacing)
            lastRequest = .now
            switch await Request().result(for: query) {
            case .match(let match):
                return ClipResult(offset: offset, speed: speed, match: Self.summary(match.mediaItems.first))
            case .noMatch:
                return ClipResult(offset: offset, speed: speed, match: nil)
            case .failed(let error):
                guard !waits.isEmpty else {
                    throw BroidError("Shazam kept refusing requests (\(error.localizedDescription)). "
                        + "Progress is saved; run it again later.")
                }
                try await Task.sleep(for: .seconds(waits.removeFirst()))
            }
        }
    }

    private static func summary(_ item: SHMatchedMediaItem?) -> ClipResult.Match {
        let artist: String = item?.artist ?? ""
        let title: String = item?.title ?? ""
        let skew: Float = item?.frequencySkew ?? 0
        let link: URL? = item?.appleMusicURL ?? item?.webURL
        return ClipResult.Match(artist: artist, title: title, skew: Double(skew), link: link?.absoluteString,
                                position: item?.matchOffset)
    }
}
