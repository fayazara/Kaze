import SwiftUI

struct VoiceEditsPane: View {
    @Environment(AppModel.self) private var app
    @Environment(SettingsNavigation.self) private var navigation

    private static let examples = [
        "Make it friendlier",
        "Translate to Spanish",
        "Turn this into a list",
        "Write a reply saying I'll be ten minutes late",
    ]

    var body: some View {
        @Bindable var prefs = app.preferences
        let engines = CleanUpEngine.allCases.filter { $0.supportsVoiceEdits && app.models.isCleanUpReady($0) }
        SettingsPage {
            Section {
                Toggle(isOn: Binding(get: { prefs.editShortcut != nil }, set: { on in
                    app.setEditShortcut(on ? .suggestedEdit(avoiding: prefs.shortcut) : nil)
                })) {
                    Text("Edit with your voice")
                    Text("Select text in any app, hold the shortcut and say what to change. With nothing selected, Kaze writes new text.")
                }

                if let shortcut = prefs.editShortcut {
                    LabeledContent("Shortcut") {
                        ShortcutRecorderView(shortcut: shortcut) { app.setEditShortcut($0) }
                    }
                    if engines.isEmpty {
                        LabeledContent {
                            Button("Set Up…") { navigation.selection = .formatting }
                        } label: {
                            Text("Model")
                            Text("Needs ChatGPT, Claude or Gemini.")
                                .foregroundStyle(.orange)
                        }
                    } else {
                        let automatic = app.models.voiceEditEngine(preferred: nil, cleanUp: prefs.cleanUpEngine)
                        Picker("Model", selection: $prefs.editEngine) {
                            Text("Automatic" + (automatic.map { " (\($0.title))" } ?? "")).tag(CleanUpEngine?.none)
                            Divider()
                            ForEach(engines) { Text($0.title).tag(CleanUpEngine?.some($0)) }
                        }
                    }
                }
            } footer: {
                Text("The selected text and your instruction are sent to the model's provider.")
            }

            Section("Things to say") {
                ForEach(Self.examples, id: \.self) { example in
                    Text("“\(example)”")
                        .foregroundStyle(.secondary)
                }
            }
        }
        .motion(value: prefs.editShortcut)
    }
}
