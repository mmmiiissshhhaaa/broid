import Foundation

/// A comment and the replies under it.
struct CommentThread: Identifiable {
    let id: Int
    let comments: [Comment]
    var position: Double { comments[0].position }
}

enum Threads {
    /// SoundCloud doesn't say which comment a reply belongs to. Replies start
    /// with @name and sit at the same moment as the comment they answer, so
    /// they are grouped under the comment before them at that moment.
    static func group(_ comments: [Comment]) -> [CommentThread] {
        var threads: [[Comment]] = []
        for comment in comments.sorted(by: { $0.position < $1.position }) {
            let reply = comment.text.trimmingCharacters(in: .whitespaces).hasPrefix("@")
            if reply, let last = threads.last, abs(last[0].position - comment.position) <= 5 {
                threads[threads.count - 1].append(comment)
            } else {
                threads.append([comment])
            }
        }
        return threads.enumerated().map { CommentThread(id: $0.offset, comments: $0.element) }
    }
}
