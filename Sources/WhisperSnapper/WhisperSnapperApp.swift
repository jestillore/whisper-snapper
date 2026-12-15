import AppKit
import SwiftUI

@main
struct WhisperSnapperApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        Window("Whisper Snapper", id: "main") {
            ContentView(model: appDelegate.model)
                .frame(minWidth: 860, minHeight: 560)
        }
        .commands { FileCommands(model: appDelegate.model) }
    }
}

/// File menu items. A separate type so it observes the model and enables/disables live.
private struct FileCommands: Commands {
    @ObservedObject var model: TranscriptionViewModel

    var body: some Commands {
        CommandGroup(after: .help) {
            Button("Third-Party Notices") { openBundled("THIRD-PARTY-NOTICES", ext: "md") }
            Button("License") { openBundled("LICENSE", ext: nil) }
        }
        CommandGroup(replacing: .newItem) {
            Button("New Transcription") { model.requestNewTranscription() }
                .keyboardShortcut("n")
                .disabled(!model.canStartOver)
            Button("Open Audio File…") { model.chooseFile() }
                .keyboardShortcut("o")
                .disabled(model.isBusy)
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let model = TranscriptionViewModel()

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Leftovers from a previous session (e.g. after a crash) are never exported: clear them.
        model.store.purgeAll()
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard model.hasUnexportedResult || model.isBusy else { return .terminateNow }
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = model.isBusy ? "A transcription is still running." : "You haven't exported the transcript."
        alert.informativeText = "If you quit now, it will be deleted."
        alert.addButton(withTitle: "Quit Anyway")
        alert.addButton(withTitle: "Cancel")
        return alert.runModal() == .alertFirstButtonReturn ? .terminateNow : .terminateCancel
    }

    func applicationWillTerminate(_ notification: Notification) {
        model.store.purgeAll()
    }
}

/// Opens a text file shipped in the app bundle (license texts) in TextEdit.
@MainActor
private func openBundled(_ name: String, ext: String?) {
    guard let url = Bundle.main.url(forResource: name, withExtension: ext) else { return }
    let textEdit = URL(fileURLWithPath: "/System/Applications/TextEdit.app")
    NSWorkspace.shared.open([url], withApplicationAt: textEdit, configuration: NSWorkspace.OpenConfiguration())
}
