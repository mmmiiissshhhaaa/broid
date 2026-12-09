import XCTest
@testable import BroidCore

private func comment(_ position: Double, _ text: String, by author: String = "someone") -> Comment {
    Comment(author: author, text: text, position: position)
}

private func named(_ artist: String, _ title: String, confident: Bool = true, _ ids: [Int]) -> NamedTrack {
    NamedTrack(artist: artist, title: title, confident: confident, note: "", comments: ids)
}

private func clip(_ offset: Double, _ artist: String, _ title: String,
                  skew: Double = 0, speed: Double = 1) -> ClipResult {
    ClipResult(offset: offset, speed: speed, match: .init(artist: artist, title: title, skew: skew, link: nil))
}

final class LinkTests: XCTestCase {
    func testTrackingParametersAreDropped() {
        XCTAssertEqual(
            SoundCloudLink.clean("https://soundcloud.com/a/b?in_system_playlist=x%3Ame&si=1#t=2")?.absoluteString,
            "https://soundcloud.com/a/b")
    }
    func testSecretTokenSurvivesAndShareTextWorks() {
        XCTAssertEqual(
            SoundCloudLink.clean("listen! SoundCloud.com/a/b/?secret_token=s-1&si=2")?.absoluteString,
            "https://soundcloud.com/a/b?secret_token=s-1")
    }
    func testShortLinksAndRubbish() {
        XCTAssertTrue(SoundCloudLink.isShort(SoundCloudLink.clean("https://on.soundcloud.com/abc")!))
        XCTAssertNil(SoundCloudLink.clean("https://notsoundcloud.com/a/b"))
        XCTAssertNil(SoundCloudLink.clean("hello"))
    }
}

final class ScanPlanTests: XCTestCase {
    private let comments = [comment(65, "a - b"), comment(130, "a - b"), comment(2000, "a - b")]

    func testALateMentionDoesNotStretchThePlay() {
        XCTAssertEqual(ScanPlan.mainPlay(named("a", "b", [0, 1, 2]), in: comments), 65...130)
    }
    func testSegmentsWithANameAreSkipped() {
        let offsets = ScanPlan.offsets(duration: 200, named: [named("a", "b", [0, 1])], comments: comments)
        XCTAssertEqual(offsets, [0, 30, 150, 180])
    }
    func testGuessesDoNotBlockShazam() {
        let offsets = ScanPlan.offsets(duration: 100, named: [named("a", "b", confident: false, [0])],
                                       comments: comments)
        XCTAssertEqual(offsets, [0, 30, 60])
    }
}

final class CommentTests: XCTestCase {
    private let comments = [comment(10, "its Janeret - Feelin"),
                            comment(20, "unreleased track of mine called \"The Message Is Clear\"", by: "CHRIS STASSY")]

    func testInventedNamesAreDropped() {
        let kept = CommentExtractor.verified([
            named("Janeret", "Feelin", [0]), named("Daft Punk", "One More Time", [0]),
            named("Chris Stussy", "The Message Is Clear", [1]), named("Janeret", "Feelin", []),
            named("Janeret", "Feelin", [99]),
        ], comments: comments)
        XCTAssertEqual(kept.map(\.title), ["Feelin", "The Message Is Clear"])
    }
    func testParsesTheAnswerAndRejectsRefusals() throws {
        let answer = #"{"tracks":[{"artist":"a","title":"b","confident":true,"note":"","comment_ids":[1]}]}"#
        let reply: [String: Any] = ["stop_reason": "end_turn", "content": [
            ["type": "thinking", "thinking": ""], ["type": "text", "text": answer]]]
        let tracks = try CommentExtractor.parse(JSONSerialization.data(withJSONObject: reply))
        XCTAssertEqual(tracks, [named("a", "b", [1])])
        XCTAssertThrowsError(try CommentExtractor.parse(Data(#"{"stop_reason":"refusal","content":[]}"#.utf8)))
    }
    func testParsesYtDlpOutputInPositionOrder() throws {
        let json = #"{"id":"1","title":"t","uploader":"u","webpage_url":"https://soundcloud.com/a/b","duration":100,"comments":[{"author":"x","text":"late","start_time":50},{"author":"y","text":"early","start_time":5},{"author":"z","text":"nowhere"}]}"#
        let info = try Fetcher.parse(Data(json.utf8))
        XCTAssertEqual(info.comments.map(\.text), ["early", "late"])
    }
}

final class AssemblerTests: XCTestCase {
    func testTrustNeedsAMatchHalfAMinuteLater() {
        let entries = Assembler.runs([
            clip(0, "A", "one", skew: 0.001),
            clip(300, "B", "two", skew: 0.04),
            clip(600, "C", "three", skew: -0.03), clip(630, "C", "three", skew: -0.03),
            clip(900, "D", "four", speed: 1.04),
        ])
        XCTAssertEqual(entries.map(\.trusted), [false, false, true, false])
        XCTAssertEqual(entries.map(\.listed), [false, false, true, false])
        XCTAssertEqual(entries[2].end, 642)
    }
    func testListensTooCloseTogetherProveNothing() {
        XCTAssertEqual(Assembler.runs([clip(0, "A", "one"), clip(15, "A", "one")]).map(\.trusted), [false])
    }
    func testAnEnclosedOneOffIsHidden() {
        let list = Assembler.tracklist(named: [], comments: [], clips: [
            clip(0, "A", "one"), clip(30, "B", "two"), clip(60, "A", "one"),
        ], duration: 90)
        XCTAssertEqual(list.filter(\.listed).map(\.title), ["one"])
    }
    func testSongPositionPlacesTheChangeWhenItFits() {
        func at(_ offset: Double, _ title: String, position: Double) -> ClipResult {
            ClipResult(offset: offset, speed: 1,
                       match: .init(artist: "x", title: title, skew: 0, link: nil, position: position))
        }
        func start(position: Double) -> Double {
            Assembler.tracklist(named: [], comments: [], clips: [
                clip(0, "A", "one"), clip(30, "A", "one"),
                at(150, "two", position: position), at(180, "two", position: position + 30),
            ], duration: 240).filter(\.listed)[1].from
        }
        XCTAssertEqual(start(position: 60), 90)   // began between the two
        XCTAssertEqual(start(position: 140), 96)  // implausible: halfway instead
    }
    func testAgreementMergesAndKeepsTheListenersName() {
        let list = Assembler.tracklist(
            named: [named("S.A.M.", "Spotlight (S.A.M. Edit)", [0])],
            comments: [comment(100, "S.A.M. Spotlight")],
            clips: [clip(150, "hTb", "Spotlight", skew: 0.03)], duration: 200)
        XCTAssertEqual(list.count, 1)
        XCTAssertEqual(list[0].source, .both)
        XCTAssertEqual(list[0].artist, "S.A.M.")
        XCTAssertTrue(list[0].note.contains("hTb"))
    }
    func testDisagreementShowsBothAndLongGapsAreUnknown() {
        let list = Assembler.tracklist(
            named: [named("A", "one", [0])], comments: [comment(400, "A - one")],
            clips: [clip(420, "B", "two"), clip(450, "B", "two")], duration: 900)
        XCTAssertEqual(list.map(\.source), [.unknown, .listener, .shazam, .unknown])
    }
    func testRepliesGroupUnderTheCommentAtTheSameMoment() {
        let threads = Threads.group([
            Comment(author: "a", text: "id?", position: 100),
            Comment(author: "b", text: "@a Artist - Title", position: 100),
            Comment(author: "c", text: "@b thanks", position: 100),
            Comment(author: "d", text: "great set", position: 100),
            Comment(author: "e", text: "@zed hello", position: 900),
        ])
        XCTAssertEqual(threads.map { $0.comments.count }, [3, 1, 1])
    }
    func testATrackNamedByOneCommentGetsALength() {
        // Comment at 1000 s; the next track starts at 1200 s, so it runs until then.
        let list = Assembler.tracklist(
            named: [named("A", "one", [0])], comments: [comment(1000, "A - one")],
            clips: [clip(1200, "B", "two"), clip(1230, "B", "two")], duration: 3000)
        let one = list.first { $0.title == "one" }!
        XCTAssertEqual(one.from, one.start)
        XCTAssertEqual(one.to, 1200)
        // With nothing after it, it runs for the usual length, not to the end.
        let alone = Assembler.tracklist(
            named: [named("A", "one", [0])], comments: [comment(1000, "A - one")],
            clips: [], duration: 3000)
        XCTAssertEqual(alone.first { $0.title == "one" }!.end, 1240)
        XCTAssertEqual(alone.last?.source, .unknown)
    }
    func testATrackThatComesBackAfterABlendIsListedOnce() {
        let list = Assembler.tracklist(named: [], comments: [], clips: [
            clip(0, "A", "one"), clip(30, "A", "one"),
            clip(60, "B", "two"), clip(90, "B", "two"),
            clip(180, "A", "one"), clip(210, "A", "one"),
        ], duration: 240)
        XCTAssertEqual(list.map(\.title), ["one", "two"])
        XCTAssertEqual(list[0].end, 222)
    }
    func testTracksChangeOverHalfwayAndFillTheSet() {
        let list = Assembler.tracklist(named: [], comments: [], clips: [
            clip(30, "A", "one"), clip(60, "A", "one"),
            clip(100, "C", "chance"),
            clip(132, "B", "two"), clip(162, "B", "two"),
        ], duration: 200).filter(\.listed)
        XCTAssertEqual(list.map(\.from), [0, 102])
        XCTAssertEqual(list.map(\.to), [102, 200])
    }
    func testSavedSetsRoundTrip() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = SetStore(folder: folder)
        let info = SetInfo(id: "7", title: "t", uploader: "u", url: "x", duration: 60, comments: [])
        try store.save(SavedSet(info: info, named: [], clips: [clip(0, "a", "b")]))
        XCTAssertEqual(store.load(id: "7")?.clips, [clip(0, "a", "b")])
        XCTAssertEqual(store.all().count, 1)
    }
}
