import SwiftUI

struct TracklistView: View {
    @ObservedObject var model: AppModel
    let set: SavedSet
    @State private var open: Int?
    @State private var showAll = false
    @State private var copied = false

    private var scanning: Bool { model.job?.id == set.info.id }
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
    }

    private func header(_ tracks: [Entry]) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(set.info.title).font(.broid(22, .bold)).lineLimit(1)
                Text("\(tracks.count) tracks · \(clock(set.info.duration)) · \(set.info.comments.count) comments read")
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            Menu {
                Button("Read comments again") { model.start(set.info.url, refresh: true) }
                    .disabled(model.job != nil)
                Button("Open on SoundCloud") { open(set.info.url) }
            } label: {
                Image(systemName: "ellipsis")
            }
            .menuIndicator(.hidden)
            .buttonStyle(.glass)
            .fixedSize()
            .accessibilityLabel("More")
            Button(copied ? "Copied" : "Copy tracklist") {
                copy(tracks.map { "\(clock($0.from))  \(name($0))" }.joined(separator: "\n"))
                copied = true
            }
            .font(.broid(13, .semibold))
            .buttonStyle(.glass)
        }
        .controlSize(.large)
    }

    @ViewBuilder private var status: some View {
        if scanning, let job = model.job {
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
                Button("Stop") { model.stop() }.buttonStyle(.glass)
            }
        } else if set.finished != true {
            panel {
                Text(model.error ?? "This scan isn’t finished.").foregroundStyle(.secondary)
                Spacer()
                Button("Resume") { model.start(set.info.url) }
                    .buttonStyle(.glass)
                    .disabled(model.job != nil)
            }
        } else if let error = model.error {
            panel {
                Text(error).foregroundStyle(.red).textSelection(.enabled)
                Spacer()
                Button("Dismiss") { model.error = nil }.buttonStyle(.glass)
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
                        Text(unknown ? "Unknown ID" : entry.title.isEmpty ? "Untitled" : entry.title)
                            .font(.broid(13, .semibold))
                            .foregroundStyle(unknown ? .secondary : .primary)
                        Text(unknown ? (scanning ? "Not identified yet" : "Nothing recognised") : entry.artist)
                            .font(.broid(12)).foregroundStyle(.secondary)
                    }
                    .lineLimit(1)
                    Spacer(minLength: 0)
                    found(entry).frame(width: 76, alignment: .leading)
                }
                .padding(.horizontal, 14)
                .frame(minHeight: 46)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if isOpen && !unknown {
                HStack(alignment: .center, spacing: 10) {
                    Text(why(entry))
                        .font(.broid(12)).foregroundStyle(.secondary)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Button("Copy") { copy(name(entry)) }.buttonStyle(.glass)
                    Button("Search SoundCloud") { search(entry) }
                        .foregroundStyle(Color.onTeal)
                        .buttonStyle(.glassProminent)
                }
                .padding(.leading, Self.timeWidth + 26)
                .padding(.trailing, 14)
                .padding(.bottom, 12)
            }
        }
        .background(Color.primary.opacity(isOpen ? 0.07 : 0), in: RoundedRectangle(cornerRadius: 12))
    }

    private func found(_ entry: Entry) -> some View {
        let (text, color): (String, Color) = switch entry.source {
        case .both: ("Both", .teal_)
        case .listener: (entry.trusted ? "Comments" : "Unsure", .secondary)
        case .shazam: (entry.trusted ? "Shazam" : "One-off", .amber)
        case .unknown: ("", .secondary)
        }
        return Text(text).font(.broid(11, .semibold)).foregroundStyle(color)
    }

    private func why(_ entry: Entry) -> String {
        var parts = [entry.quote, entry.note.isEmpty ? nil : entry.note].compactMap { $0 }
        if entry.source == .shazam && entry.trusted { parts.insert("Heard by Shazam. No comment names it.", at: 0) }
        return parts.joined(separator: "\n")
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
