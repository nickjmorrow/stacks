// Who's who in the open book, as of where the reader is. The server has Claude write the list from the book's own
// text up to this point only, so it never mentions anything further on; opening it again later brings it up to date.

import SharedUI
import StacksKit
import SwiftUI

struct BookPeopleView: View {
    let bookId: String
    /// How far through the whole book the reader is, 0...1.
    let progression: Double
    /// The last list, kept while the reader is open so reopening shows it at once while a newer one loads.
    @Binding var last: BookPeople?
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var loading = false
    @State private var failure: String?

    var body: some View {
        NavigationStack {
            List {
                if let last, !last.people.isEmpty {
                    Section {
                        ForEach(last.people) { row($0) }
                    } header: {
                        Text(Self.coverage(last.upTo)).textRole(.caption)
                    }
                    .listRowBackground(ThemeColor.card.view)
                }
            }
            .listSurface()
            .overlay { placeholder }
            .navigationTitle("People")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
                if loading && last != nil {
                    ToolbarItem(placement: .cancellationAction) { ProgressView() }
                }
            }
            .task { await load() }
        }
    }

    @ViewBuilder private var placeholder: some View {
        if last?.people.isEmpty ?? true {
            if loading {
                VStack(spacing: Space.m) {
                    ProgressView()
                    Text("Reading up to your page…").textRole(.callout).foregroundStyle(ThemeColor.dim)
                }
            } else if let failure {
                EmptyState("Couldn't list people", systemImage: "person.2", message: failure)
            } else if last != nil {
                EmptyState("No one yet", systemImage: "person.2", message: "Read a little further and the people you meet will show up here.")
            }
        }
    }

    private func row(_ person: BookPeople.Person) -> some View {
        VStack(alignment: .leading, spacing: Space.xxs) {
            Text(person.name).titleFace(.headline).foregroundStyle(ThemeColor.text)
            if !person.role.isEmpty {
                Text(person.role).textRole(.caption).foregroundStyle(ThemeColor.dim)
            }
            Text(person.summary).textRole(.callout).foregroundStyle(ThemeColor.text)
                .padding(.top, Space.xxs)
        }
        .padding(.vertical, Space.xs)
        .accessibilityElement(children: .combine)
    }

    static func coverage(_ upTo: Double) -> String {
        "Up to \(Int((upTo * 100).rounded()))% of the book · nothing past your page"
    }

    private func load() async {
        loading = true
        defer { loading = false }
        do {
            last = try await model.api.people(bookId: bookId, upTo: progression)
            failure = nil
        } catch APIError.offline {
            failure = "Can't reach the Stacks server."
        } catch let APIError.server(status, message) {
            failure = status == 503 || status == 422 ? message : "The server couldn't write the list (\(status))."
        } catch is CancellationError {
            return
        } catch {
            failure = "Something went wrong."
        }
    }
}
