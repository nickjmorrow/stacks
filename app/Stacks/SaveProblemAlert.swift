// Shows AppModel.saveProblem ("couldn't be saved… Try again") on whichever screen is on top: the library, a sheet or
// the reader. Each screen that can be on top adds `.showsSaveProblems()`; only the most recent one presents, since a
// screen under a sheet or the reader can't.

import StacksKit
import SwiftUI

struct SaveProblemAlert: ViewModifier {
    @Environment(AppModel.self) private var model
    @State private var id = UUID()

    func body(content: Content) -> some View {
        content
            .onAppear { model.saveProblemHosts.append(id) }
            .onDisappear { model.saveProblemHosts.removeAll { $0 == id } }
            .alert("Not saved", isPresented: Binding(
                get: { model.saveProblem != nil && model.saveProblemHosts.last == id },
                set: { if !$0 { model.saveProblem = nil } }
            ), presenting: model.saveProblem) { problem in
                if let retry = problem.retry {
                    Button("Try again") {
                        model.saveProblem = nil
                        retry()
                    }
                }
                Button("OK", role: .cancel) { model.saveProblem = nil }
            } message: { problem in
                Text(problem.message)
            }
    }
}

extension View {
    /// This screen shows a change that couldn't be saved, while it is the top one.
    func showsSaveProblems() -> some View { modifier(SaveProblemAlert()) }
}
