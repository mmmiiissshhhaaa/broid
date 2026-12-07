import SwiftUI

/// A link on the command line runs without a window; otherwise open the app.
@main
enum Launcher {
    static func main() {
        let arguments = Array(CommandLine.arguments.dropFirst())
        if arguments.contains(where: { $0.lowercased().contains("soundcloud") }) {
            Task {
                await CLI.run(arguments)
                exit(0)
            }
            dispatchMain()
        }
        BroidApp.main()
    }
}
