import SwiftUI

struct StartView: View {
    @ObservedObject var model: AppModel
    @State private var link = ""
    @FocusState private var focused: Bool

    var body: some View {
        VStack(spacing: 18) {
            Text("What’s in the set?").font(.broid(28, .bold))
            Text("Paste a SoundCloud link to get the tracklist.").foregroundStyle(.secondary)
            HStack(spacing: 8) {
                TextField("https://soundcloud.com/…", text: $link)
                    .textFieldStyle(.plain)
                    .font(.broid(14))
                    .focused($focused)
                    .onSubmit(find)
                    .accessibilityLabel("SoundCloud link")
                Button("Find tracks", action: find)
                    .font(.broid(13, .semibold))
                    .foregroundStyle(model.job == nil && !link.isEmpty ? Color.onTeal : .secondary)
                    .buttonStyle(.glassProminent)
                    .controlSize(.large)
                    .disabled(model.job != nil || link.isEmpty)
            }
            .padding(.leading, 18)
            .padding([.trailing, .vertical], 8)
            .glassEffect(.regular, in: Capsule())
            .frame(maxWidth: 560)
            status
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear { focused = true }
    }

    @ViewBuilder private var status: some View {
        if let job = model.job {
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text(job.id == nil ? job.stage : "Another set is being scanned. Stop it or wait.")
                    .foregroundStyle(.secondary)
            }
        } else if let error = model.error {
            Text(error)
                .foregroundStyle(.red)
                .multilineTextAlignment(.center)
                .textSelection(.enabled)
                .frame(maxWidth: 520)
        } else {
            Text("Comments are read first, then Shazam fills the gaps. A long set takes about 15 minutes.")
                .font(.broid(12)).foregroundStyle(.secondary)
        }
    }

    private func find() {
        guard model.job == nil, !link.isEmpty else { return }
        if SoundCloudLink.clean(link) == nil {
            model.error = "That doesn’t contain a SoundCloud link."
        } else {
            model.start(link)
        }
    }
}
