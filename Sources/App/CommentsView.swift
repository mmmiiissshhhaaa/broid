import SwiftUI

/// Every comment on the set, with the moment of the set it was left at.
struct CommentsView: View {
    let title: String
    let comments: [Comment]
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @FocusState private var searching: Bool

    /// Threads with a comment that has the typed text in its words or its author.
    private func matching(_ threads: [CommentThread]) -> [CommentThread] {
        let words = query.trimmingCharacters(in: .whitespaces)
        guard !words.isEmpty else { return threads }
        return threads.filter { thread in
            thread.comments.contains {
                $0.text.localizedCaseInsensitiveContains(words)
                    || $0.author.localizedCaseInsensitiveContains(words)
            }
        }
    }

    var body: some View {
        let all = Threads.group(comments)
        let threads = matching(all)
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Comments").font(.broid(20, .bold))
                    Text(query.isEmpty ? "\(comments.count) on “\(title)”"
                         : "\(threads.count) of \(all.count) threads match")
                        .foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer()
                Button { dismiss() } label: { Text("Done") }
                    .font(.broid(13, .semibold))
                    .foregroundStyle(Color.onTeal)
                    .buttonStyle(.glassProminent)
                    .keyboardShortcut(.defaultAction)
            }
            .padding(20)
            HStack(spacing: 8) {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("Search comments", text: $query)
                    .textFieldStyle(.plain)
                    .focused($searching)
                    .accessibilityLabel("Search comments")
                if !query.isEmpty {
                    Button { query = "" } label: { Image(systemName: "xmark.circle.fill") }
                        .buttonStyle(.plain).foregroundStyle(.secondary)
                        .accessibilityLabel("Clear search")
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .glassEffect(.regular, in: Capsule())
            .padding(.horizontal, 20)
            .padding(.bottom, 14)
            if comments.isEmpty {
                Text("Nobody has commented on this set.")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if threads.isEmpty {
                Text("No comments contain “\(query.trimmingCharacters(in: .whitespaces))”.")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 14) {
                        ForEach(threads) { thread in
                            HStack(alignment: .top, spacing: 14) {
                                Text(clock(thread.position))
                                    .font(.broid(12)).monospacedDigit().foregroundStyle(.secondary)
                                    .frame(width: 56, alignment: .leading)
                                VStack(alignment: .leading, spacing: 8) {
                                    ForEach(Array(thread.comments.enumerated()), id: \.offset) { index, comment in
                                        VStack(alignment: .leading, spacing: 1) {
                                            Text(comment.author).font(.broid(12, .semibold))
                                            Text(comment.text).textSelection(.enabled)
                                        }
                                        .padding(.leading, index == 0 ? 0 : 16)
                                    }
                                }
                                Spacer(minLength: 0)
                            }
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 20)
                }
            }
        }
        .frame(width: 640, height: 560)
        .onAppear { searching = true }
    }
}
