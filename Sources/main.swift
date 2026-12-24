import AppKit

// macOS itself reads "-AppleLanguages (ja)", which shows the app in another language.
let arguments = Array(CommandLine.arguments.dropFirst().prefix { $0 != "-AppleLanguages" })
if !arguments.isEmpty {
    CommandLineTool.run(arguments)
} else {
    // NSApplication does not keep its delegate alive.
    withExtendedLifetime(MainActor.assumeIsolated { StatusItem() }) {
        NSApplication.shared.delegate = $0
        NSApplication.shared.run()
    }
}
