// Reading settings, kept per device: theme, font, size, spacing, margins, pages or scrolling.

import ReadiumNavigator
import ReadiumShared
import SharedUI
import StacksKit
import SwiftUI

struct ReaderSettings: Codable, Equatable {
    enum ThemeChoice: String, Codable, CaseIterable { case night, midnight, paper, system }
    enum FontChoice: String, Codable, CaseIterable { case publisher, literata, atkinson, serif, sans, accessible }

    var theme: ThemeChoice = .night
    var font: FontChoice = .publisher
    var fontSize: Double = 1.0
    var lineHeight: Double? = nil
    var margins: Double = 1.0
    var scroll = false
    /// One page or two side by side; optional so settings saved before it still load (nil: one page).
    var columns: ColumnCount? = nil

    static let key = "reader-settings"

    static func load(_ store: LocalStore) -> ReaderSettings {
        guard let s = try? store.setting(key), let d = s.data(using: .utf8), let v = try? JSONDecoder().decode(ReaderSettings.self, from: d) else {
            return ReaderSettings()
        }
        return v
    }

    func save(_ store: LocalStore) {
        if let d = try? JSONEncoder().encode(self) { try? store.setSetting(Self.key, String(decoding: d, as: UTF8.self)) }
    }

    /// The SharedUI theme and appearance for the chosen theme: Night and Paper are the Stacks theme's dark and
    /// light sides; "system" follows light or dark mode.
    func look(dark: Bool) -> ReaderLook {
        switch theme {
        case .night: ReaderLook(theme: .stacks, scheme: .dark)
        case .midnight: ReaderLook(theme: .midnightSun, scheme: .dark)
        case .paper: ReaderLook(theme: .stacks, scheme: .light)
        case .system: ReaderLook(theme: .stacks, scheme: dark ? .dark : .light)
        }
    }

    func epub(dark: Bool) -> EPUBPreferences {
        let t = look(dark: dark)
        let family: FontFamily? = switch font {
        case .publisher: nil
        case .literata: .literata
        case .atkinson: .atkinsonHyperlegible
        case .serif: .serif
        case .sans: .sansSerif
        case .accessible: .accessibleDfA
        }
        return EPUBPreferences(
            backgroundColor: t.readium(.background),
            columnCount: columns ?? .one,
            fontFamily: family,
            fontSize: fontSize,
            lineHeight: lineHeight,
            pageMargins: margins,
            publisherStyles: font == .publisher && lineHeight == nil ? nil : false,
            scroll: scroll,
            textColor: t.readium(.text)
        )
    }

    func pdf(dark: Bool) -> PDFPreferences {
        PDFPreferences(backgroundColor: look(dark: dark).readium(.background), scroll: scroll)
    }
}

/// What the reader draws with: a SharedUI theme pinned to one appearance. SwiftUI takes it from the environment
/// (ReaderScreen sets both); Readium, UIKit and the scroll reader's CSS read the numbers here.
struct ReaderLook: Equatable {
    let theme: SharedTheme
    let scheme: ColorScheme

    /// The role's value; prints as "#rrggbb".
    subscript(role: ColorRole) -> RGB { theme.swatch(for: scheme)[role] }

    func readium(_ role: ColorRole) -> ReadiumNavigator.Color { ReadiumNavigator.Color(rawValue: Int(self[role].hex)) }
}

extension HighlightColor {
    /// The highlight's tint in the Stacks theme (the same on Night, Paper and Midnight Sun).
    var extra: ThemeExtra { ThemeExtra(extraName) }
    var tint: RGB { SharedTheme.stacks.extras[extraName]?.dark ?? SharedTheme.stacks.dark.accent }
    private var extraName: String { "highlight" + rawValue.capitalized }
}

struct ReaderSettingsView: View {
    @Binding var settings: ReaderSettings
    let isPDF: Bool
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Theme", selection: $settings.theme) {
                        Text("Night").tag(ReaderSettings.ThemeChoice.night)
                        Text("Midnight Sun").tag(ReaderSettings.ThemeChoice.midnight)
                        Text("Paper").tag(ReaderSettings.ThemeChoice.paper)
                        Text("Match system").tag(ReaderSettings.ThemeChoice.system)
                    }
                    ToggleRow("Scroll instead of pages", isOn: $settings.scroll)
                    if !isPDF {
                        Picker("Pages", selection: Binding(get: { settings.columns ?? .one }, set: { settings.columns = $0 })) {
                            Text("One page").tag(ColumnCount.one)
                            Text("Two when wide").tag(ColumnCount.auto)
                            Text("Always two").tag(ColumnCount.two)
                        }
                        Picker("Font", selection: $settings.font) {
                            Text("The book's own").tag(ReaderSettings.FontChoice.publisher)
                            Text("Literata").tag(ReaderSettings.FontChoice.literata)
                            Text("Atkinson Hyperlegible").tag(ReaderSettings.FontChoice.atkinson)
                            Text("Serif").tag(ReaderSettings.FontChoice.serif)
                            Text("Sans serif").tag(ReaderSettings.FontChoice.sans)
                            Text("Accessible DfA").tag(ReaderSettings.FontChoice.accessible)
                        }
                        StepperRow("Text size", value: Binding(
                            get: { Int((settings.fontSize * 100).rounded()) }, set: { settings.fontSize = Double($0) / 100 }
                        ), in: 60...250, step: 10, format: { "\($0)%" })
                        // Line spacing in tenths; the step below 1.2 is the book's own.
                        StepperRow("Line spacing", value: Binding(
                            get: { settings.lineHeight.map { Int(($0 * 10).rounded()) } ?? 11 },
                            set: { settings.lineHeight = $0 <= 11 ? nil : Double($0) / 10 }
                        ), in: 11...22, format: { $0 <= 11 ? "Book's own" : String(format: "%.1f", Double($0) / 10) })
                        StepperRow("Margins", value: Binding(
                            get: { Int((settings.margins * 100).rounded()) }, set: { settings.margins = Double($0) / 100 }
                        ), in: 50...200, step: 25, format: { "\($0)%" })
                    }
                }
                .listRowBackground(ThemeColor.card.view)
            }
            .rowsInList()
            .listSurface()
            .navigationTitle("Reading")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .themedSheet()
    }
}

extension FontFamily {
    nonisolated(unsafe) static let literata: FontFamily = "Literata"
    nonisolated(unsafe) static let atkinsonHyperlegible: FontFamily = "Atkinson Hyperlegible"
}

/// Literata and Atkinson Hyperlegible ship in the app (Stacks/Fonts, SIL Open Font License).
@MainActor
enum BundledFonts {
    static var declarations: [AnyHTMLFontFamilyDeclaration] {
        guard let res = Bundle.main.resourceURL.flatMap({ FileURL(url: $0) }) else { return [] }
        func file(_ name: String) -> FileURL { res.appendingPath(name, isDirectory: false) }
        return [
            CSSFontFamilyDeclaration(fontFamily: .literata, fontFaces: [
                CSSFontFace(file: file("Literata.ttf"), style: .normal, weight: .variable(200...900)),
                CSSFontFace(file: file("Literata-Italic.ttf"), style: .italic, weight: .variable(200...900)),
            ]).eraseToAnyHTMLFontFamilyDeclaration(),
            CSSFontFamilyDeclaration(fontFamily: .atkinsonHyperlegible, fontFaces: [
                CSSFontFace(file: file("AtkinsonHyperlegible-Regular.ttf"), style: .normal, weight: .standard(.normal)),
                CSSFontFace(file: file("AtkinsonHyperlegible-Bold.ttf"), style: .normal, weight: .standard(.bold)),
                CSSFontFace(file: file("AtkinsonHyperlegible-Italic.ttf"), style: .italic, weight: .standard(.normal)),
                CSSFontFace(file: file("AtkinsonHyperlegible-BoldItalic.ttf"), style: .italic, weight: .standard(.bold)),
            ]).eraseToAnyHTMLFontFamilyDeclaration(),
        ]
    }
}
