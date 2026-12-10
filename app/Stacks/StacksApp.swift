import SharedUI
import StacksKit
import SwiftUI

@main
struct StacksApp: App {
    @State private var model = AppModel()
    @Environment(\.scenePhase) private var phase

    /// Where no .sharedTheme reaches (sheets drawn apart, the Mac's menus), draw Stacks rather than SharedUI's default.
    init() { SharedTheme.appDefault = .stacks }

    var body: some Scene {
        WindowGroup {
            LibraryView()
                .showsSaveProblems()
                .environment(model)
                // The Stacks theme is Night in dark and Paper in light. The library is always Night; the reader
                // sets its own theme (ReaderSettings.look).
                .sharedTheme(.stacks)
                .preferredColorScheme(.dark)
                .task {
                    #if DEBUG
                        // `simctl launch <device> com.nicholai.stacks -openBook <bookId>` opens a book straight into
                        // the reader, so a simulator can be checked without tapping (and without iOS's "Open in" prompt).
                        if let id = UserDefaults.standard.string(forKey: "openBook") { model.open(.book(id)) }
                    #endif
                    await model.sync()
                }
                .onOpenURL { url in
                    if url.isFileURL { Task { await model.importFile(url) } }
                    else if let link = DeepLink(url: url) { model.open(link) }
                }
                .onChange(of: phase) { _, now in
                    if now == .active { Task { await model.sync() } }
                }
        }
        .commands {
            CommandGroup(replacing: .appSettings) {
                Button("Settings…") { model.showingSettings = true }
                    .keyboardShortcut(",", modifiers: .command)
            }
        }
    }
}
