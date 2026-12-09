import SwiftUI

struct TracklistView: View {
    @ObservedObject var model: AppModel
    let set: SavedSet
    @State private var open: Int?
    @State private var showAll = false
    @State private var copied = false
    @State private var showComments = false

    private var job: AppModel.Job? { model.job(for: set.info.id) }
    private var scanning: Bool { job != nil }
    private var error: String? { model.errors[set.info.id] }
    private static let timeWidth: CGFloat = 128

    var body: some View {
        let entries = set.tracklist
        let shown = showAll ? entries : entries.filter(\.listed)
        let tracks = entries.filter { $0.listed && $0.source != .unknown }
        let hidden = entries.filter { !$0.listed }.count

        VStack(spacing: 12) {
            header(tracks)
            status
            HStack(spacing: 12) {
                Text("Played").frame(width: Self.timeWidth, alignment: .leading)
                Text("Track")
                Spacer()
                Text("Found by").frame(width: 76, alignment: .leading)
            }
            .font(.broid(11, .semibold))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 14)
            ScrollView {
                LazyVStack(spacing: 2) {
                    ForEach(Array(shown.enumerated()), id: \.offset) { index, entry in
                        row(index, entry)
                    }
                    if hidden > 0 {
                        Button(showAll ? "Hide one-off matches" : "Show \(hidden) one-off matches") {
                            showAll.toggle()
                            open = nil
                        }
                        .buttonStyle(.link)
                        .padding(.vertical, 10)
                    }
                }
                .padding(.bottom, 8)
            }
        }
        .padding([.horizontal, .top], 18)
        .sheet(isPresented: $showComments) {
            CommentsView(title: set.info.title, comments: set.info.comments)
        }
    }

    private func header(_ tracks: [Entry]) -> some View {
        HStack(spacing: 14) {
            cover
            VStack(alignment: .leading, spacing: 2) {
                Text(set.info.title).font(.broid(22, .bold)).lineLimit(1)
                Text("\(tracks.count) tracks · \(clock(set.info.duration))")
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            Menu {
                Button("Comments (\(set.info.comments.count))") { showComments = true }
                Button("Read comments again") { model.start(set.info.url, refresh: true) }
                    .disabled(scanning)
                Button("Open on SoundCloud") { open(set.info.url) }
            } label: {
                Image(systemName: "ellipsis").foregroundStyle(Color.onTeal)
            }
            .menuIndicator(.hidden)
            .buttonStyle(.glassProminent)
            .fixedSize()
            .accessibilityLabel("More")
            Button(copied ? "Copied" : "Copy tracklist IDs") {
                copy(tracks.map { "\(clock($0.from))  \(name($0))" }.joined(separator: "\n"))
                copied = true
            }
            .font(.broid(13, .semibold))
            .foregroundStyle(Color.onTeal)
            .buttonStyle(.glassProminent)
        }
        .controlSize(.large)
    }

    private var cover: some View { Cover(url: set.info.artwork, size: 72) }

    @ViewBuilder private var status: some View {
        if let job {
            panel {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(job.stage).font(.broid(12, .semibold))
                        Spacer()
                        if job.total > 0 {
                            Text(["\(job.done) of \(job.total)", job.timeLeft].compactMap { $0 }.joined(separator: " · "))
                                .font(.broid(12)).foregroundStyle(.secondary)
                        }
                    }
                    if job.total > 0 {
                        ProgressView(value: Double(job.done), total: Double(job.total))
                    } else {
                        ProgressView().progressViewStyle(.linear)
                    }
                }
                Button("Stop") { model.stop(set.info.id) }
                    .buttonStyle(.glass)
                    .disabled(job.stopping)
            }
        } else if set.finished != true {
            panel {
                Text(error ?? "This scan isn’t finished.").foregroundStyle(.secondary)
                Spacer()
                Button("Resume") { model.start(set.info.url) }
                    .buttonStyle(.glass)
            }
        } else if let error {
            panel {
                Text(error).foregroundStyle(.red).textSelection(.enabled)
                Spacer()
                Button("Dismiss") { model.errors[set.info.id] = nil }.buttonStyle(.glass)
            }
        }
    }

    private func panel(@ViewBuilder _ content: () -> some View) -> some View {
        HStack(spacing: 14, content: content)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 16))
    }

    private func row(_ index: Int, _ entry: Entry) -> some View {
        let unknown = entry.source == .unknown
        let isOpen = open == index
        return VStack(spacing: 0) {
            Button {
                withAnimation(.smooth(duration: 0.2)) { open = isOpen ? nil : index }
            } label: {
                HStack(spacing: 12) {
                    Text("\(clock(entry.from)) – \(clock(entry.to))")
                        .font(.broid(12)).monospacedDigit().foregroundStyle(.secondary)
                        .frame(width: Self.timeWidth, alignment: .leading)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(unknown ? "Unknown ID" : entry.title.isEmpty ? "Title unknown" : entry.title)
                            .font(.broid(13, .semibold))
                            .foregroundStyle(unknown ? .secondary : .primary)
                        Text(unknown ? (scanning ? "Not identified yet" : "Nothing recognised") : entry.artist)
                            .font(.broid(12)).foregroundStyle(.secondary)
                    }
                    .lineLimit(1)
                    Spacer(minLength: 0)
                    found(entry).frame(width: 76, alignment: .leading)
                        .opacity(isOpen ? 0 : 1)
                }
                .padding(.horizontal, 14)
                .frame(minHeight: 46)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .overlay(alignment: .trailing) {
            if isOpen && !unknown {
                HStack(spacing: 10) {
                    Button("Copy ID") { copy(name(entry)) }
                        .foregroundStyle(Color.onTeal)
                        .buttonStyle(.glassProminent)
                    Button("Search SoundCloud") { search(entry) }
                        .foregroundStyle(Color.onTeal)
                        .buttonStyle(.glassProminent)
                }
                .padding(.trailing, 10)
            }
        }
        .background(Color.primary.opacity(isOpen ? 0.07 : 0), in: RoundedRectangle(cornerRadius: 12))
    }

    private func found(_ entry: Entry) -> some View {
        let text = switch entry.source {
        case .both: "Both"
        case .listener: entry.trusted ? "Comments" : "Unsure"
        case .shazam: entry.trusted ? "Shazam" : "One-off"
        case .unknown: ""
        }
        return Text(text).font(.broid(11, .semibold)).foregroundStyle(.secondary)
    }

    private func name(_ entry: Entry) -> String {
        [entry.artist, entry.title].filter { !$0.isEmpty }.joined(separator: " - ")
    }

    private func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    private func search(_ entry: Entry) {
        var parts = URLComponents(string: "https://soundcloud.com/search/sounds")!
        parts.queryItems = [URLQueryItem(name: "q", value: "\(entry.artist) \(entry.title)")]
        if let url = parts.url { NSWorkspace.shared.open(url) }
    }

    private func open(_ link: String) {
        if let url = URL(string: link) { NSWorkspace.shared.open(url) }
    }
}

/// A set's cover picture, or a plain square while it loads.
struct Cover: View {
    let url: String?
    let size: CGFloat

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.2)
        AsyncImage(url: url.flatMap(URL.init)) { image in
            image.resizable().scaledToFill()
        } placeholder: {
            Color.primary.opacity(0.08)
        }
        .frame(width: size, height: size)
        .clipShape(shape)
        .overlay(shape.strokeBorder(Color.primary.opacity(0.12)))
        .accessibilityHidden(true)
    }
}
