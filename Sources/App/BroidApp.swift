import SwiftUI

struct BroidApp: App {
    @StateObject private var model = AppModel()

    init() { Font.registerBroid() }

    var body: some Scene {
        Window("Broid", id: "main") {
            RootView(model: model)
                .frame(minWidth: 860, minHeight: 560)
                .font(.broid(13))
        }
        .defaultSize(width: 1060, height: 700)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("New Set") { model.selection = nil }.keyboardShortcut("n")
            }
        }
        Settings { SettingsView() }
    }
}

struct RootView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        NavigationSplitView {
            Sidebar(model: model)
                .navigationSplitViewColumnWidth(min: 200, ideal: 232, max: 300)
        } detail: {
            if let set = model.selected {
                TracklistView(model: model, set: set).id(set.info.id)
            } else {
                StartView(model: model)
            }
        }
    }
}

struct Sidebar: View {
    @ObservedObject var model: AppModel

    var body: some View {
        List(selection: $model.selection) {
            Button { model.selection = nil } label: {
                Label("New set", systemImage: "plus").font(.broid(13, .semibold))
            }
            .buttonStyle(.plain)
            .padding(.vertical, 4)

            Section("Recent") {
                ForEach(model.sets, id: \.info.id) { set in
                    HStack(spacing: 10) {
                        Cover(url: set.info.artwork, size: 36)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(set.info.title).font(.broid(13, .semibold)).lineLimit(1)
                            Text(subtitle(set))
                                .font(.broid(11)).foregroundStyle(.secondary).lineLimit(1)
                        }
                        Spacer(minLength: 0)
                        if let job = model.job(for: set.info.id) {
                            ring(job)
                        }
                    }
                    .padding(.vertical, 3)
                    .tag(set.info.id)
                    .contextMenu {
                        Button("Remove", role: .destructive) { model.delete(set.info.id) }
                            .disabled(model.job(for: set.info.id) != nil)
                    }
                }
            }
        }
    }
}

extension Sidebar {
    /// The scan's stage while it runs, otherwise who made the set.
    func subtitle(_ set: SavedSet) -> String {
        if let job = model.job(for: set.info.id) {
            if let fraction = job.fraction { return "\(job.stage) · \(Int(fraction * 100))%" }
            return job.stage
        }
        if set.finished != true { return "Not finished · \(clock(set.info.duration))" }
        return "\(set.info.uploader) · \(clock(set.info.duration))"
    }

    @ViewBuilder func ring(_ job: AppModel.Job) -> some View {
        if let fraction = job.fraction {
            ProgressView(value: fraction).progressViewStyle(.circular).controlSize(.small)
        } else {
            ProgressView().controlSize(.small)
        }
    }
}

struct SettingsView: View {
    @State private var key = ""
    @State private var status = ""

    var body: some View {
        Form {
            SecureField("Anthropic API key", text: $key)
            HStack {
                Text(status).foregroundStyle(.secondary)
                Spacer()
                Button("Save") {
                    do {
                        try Keys.save(key)
                        key = ""
                        status = "Saved to your Keychain."
                    } catch {
                        status = error.localizedDescription
                    }
                }
                .disabled(key.isEmpty)
            }
        }
        .padding(20)
        .frame(width: 420)
        .task { if await Keys.read() != nil { status = "A key is already saved." } }
    }
}
