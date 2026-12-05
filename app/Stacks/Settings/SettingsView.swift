import SharedUI
import StacksKit
import SwiftUI

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var server = ""

    var body: some View {
        @Bindable var model = model
        NavigationStack {
            Form {
                Section("Reading") {
                    Stepper("Daily goal: \(model.goalMinutes) min", value: $model.goalMinutes, in: 1...120).foregroundStyle(ThemeColor.text)
                    Text("A day counts when you read at least this long.").textRole(.footnote).foregroundStyle(ThemeColor.dim)
                }
                .listRowBackground(ThemeColor.card.view)
                Section("Server") {
                    TextField("https://…", text: $server)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                        .foregroundStyle(ThemeColor.text)
                    Button("Use this server") { model.serverURL = server.trimmingCharacters(in: .whitespaces) }
                        .disabled(URL(string: server) == nil || server == model.serverURL)
                    Text("Stacks talks to its server over Tailscale. Keep Tailscale on to sync.").textRole(.footnote).foregroundStyle(ThemeColor.dim)
                }
                .listRowBackground(ThemeColor.card.view)
                Section("This device") {
                    LabeledContent("Name", value: model.device).foregroundStyle(ThemeColor.text)
                    LabeledContent("Books on this device", value: "\(model.books.filter { model.localFile($0) != nil }.count) of \(model.books.count)")
                        .foregroundStyle(ThemeColor.text)
                    Button("Sync now") { Task { await model.sync() } }
                    if let at = model.lastSynced {
                        LabeledContent("Last synced", value: at.formatted(date: .abbreviated, time: .shortened)).foregroundStyle(ThemeColor.text)
                    }
                    if let e = model.syncError { Label(e, systemImage: "exclamationmark.triangle").textRole(.footnote).foregroundStyle(ThemeColor.danger) }
                }
                .listRowBackground(ThemeColor.card.view)
            }
            .listSurface()
            .navigationTitle("Settings")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .onAppear { server = model.serverURL }
        }
        .sharedTheme(.stacks)
    }
}
