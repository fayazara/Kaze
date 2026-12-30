import SwiftUI

enum SettingsPane: String, CaseIterable, Identifiable {
    case general, shortcut, models, formatting, voiceEdits, vocabulary, history, about

    var id: String { rawValue }

    var title: String {
        switch self {
        case .general: "General"
        case .shortcut: "Shortcut"
        case .models: "Speech Models"
        case .formatting: "Clean Up"
        case .voiceEdits: "Voice Edits"
        case .vocabulary: "Vocabulary"
        case .history: "History"
        case .about: "About"
        }
    }

    var symbol: String {
        switch self {
        case .general: "gearshape"
        case .shortcut: "keyboard"
        case .models: "waveform"
        case .formatting: "wand.and.sparkles"
        case .voiceEdits: "pencil.line"
        case .vocabulary: "character.book.closed"
        case .history: "clock"
        case .about: "info.circle"
        }
    }

    /// Sidebar order, in groups.
    static let groups: [[SettingsPane]] = [
        [.general, .shortcut],
        [.models, .formatting, .voiceEdits, .vocabulary],
        [.history, .about],
    ]
}

@Observable
final class SettingsNavigation {
    var selection: SettingsPane = .general
}

struct SettingsView: View {
    @Bindable var navigation: SettingsNavigation
    @Environment(AppModel.self) private var app

    var body: some View {
        NavigationSplitView {
            List(selection: Binding(get: { navigation.selection }, set: { if let value = $0 { navigation.selection = value } })) {
                ForEach(SettingsPane.groups, id: \.self) { group in
                    Section {
                        ForEach(group) { Label($0.title, systemImage: $0.symbol).tag($0) }
                    }
                }
            }
            .navigationSplitViewColumnWidth(min: 190, ideal: 200, max: 240)
            .safeAreaInset(edge: .bottom) { statusFooter }
        } detail: {
            detail
                .navigationTitle(navigation.selection.title)
                .environment(navigation)
                .buttonBorderShape(.capsule)
        }
    }

    @ViewBuilder
    private var detail: some View {
        switch navigation.selection {
        case .general: GeneralPane()
        case .shortcut: ShortcutPane()
        case .models: ModelsPane()
        case .formatting: FormattingPane()
        case .voiceEdits: VoiceEditsPane()
        case .vocabulary: VocabularyPane()
        case .history: HistoryPane()
        case .about: AboutPane()
        }
    }

    /// Readiness at a glance. When something's missing, clicking goes to it.
    private var statusFooter: some View {
        let problem = problem
        return Button { if let problem { navigation.selection = problem.pane } } label: {
            HStack(spacing: 8) {
                Circle()
                    .fill(problem == nil ? Color.green : Color.orange)
                    .frame(width: 7, height: 7)
                VStack(alignment: .leading, spacing: 1) {
                    Text(problem == nil ? "Ready" : "Needs attention")
                        .font(.callout)
                    Text(problem?.hint ?? "\(app.preferences.shortcut.displayName) · \(app.preferences.speechModel.title)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .allowsHitTesting(problem != nil)
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    private var problem: (hint: String, pane: SettingsPane)? {
        let model = app.preferences.speechModel
        if !app.permissions.microphone { return ("Allow microphone access", .general) }
        if !app.permissions.accessibility { return ("Allow Accessibility", .general) }
        if !app.models.state(of: model).isInstalled {
            return (app.models.state(of: model).isBusy ? "Downloading \(model.title)" : "Download \(model.title)", .models)
        }
        return nil
    }
}

/// Consistent page scaffold: grouped form, standard insets.
struct SettingsPage<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        Form { content }
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
    }
}
