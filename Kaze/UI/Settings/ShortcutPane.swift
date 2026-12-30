import SwiftUI

struct ShortcutPane: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        @Bindable var prefs = app.preferences
        SettingsPage {
            Section {
                LabeledContent {
                    ShortcutRecorderView(shortcut: prefs.shortcut) { app.setShortcut($0) }
                } label: {
                    Text("Dictation shortcut")
                    Text("Works in every app.")
                }
                LabeledContent("Suggestions") {
                    HStack(spacing: 6) {
                        ForEach(Shortcut.suggestions.filter { $0 != prefs.shortcut }, id: \.self) { suggestion in
                            Button(suggestion.displayName) { app.setShortcut(suggestion) }
                                .controlSize(.small)
                        }
                    }
                }
                if !app.permissions.accessibility {
                    Label("The shortcut needs Accessibility permission. Allow it in General.", systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                        .font(.callout)
                }
            }

            Section {
                ForEach(ActivationMode.allCases) { mode in
                    ActivationModeRow(mode: mode, isSelected: prefs.activationMode == mode) {
                        prefs.activationMode = mode
                    }
                }
            } header: {
                Text("Recording")
            }

            Section {
                Toggle(isOn: $prefs.escapeToCancel) {
                    Text("Press esc to cancel")
                    Text("Cancelled by accident? Kaze's menu can bring your last recording back.")
                }
            }

            if prefs.shortcut.usesFnKey {
                Section { FnKeyTip() }
            }
        }
    }
}

struct ActivationModeRow: View {
    let mode: ActivationMode
    let isSelected: Bool
    let select: () -> Void

    var body: some View {
        Button(action: select) {
            HStack(spacing: 12) {
                SelectionMark(isOn: isSelected)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(mode.title)
                        if mode == .automatic { Tag(text: "Recommended") }
                    }
                    Text(mode.detail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// macOS runs its own action (emoji picker, Dictation, input source) when the
/// Globe/fn key is released on its own, which steals focus from the paste.
struct FnKeyTip: View {
    var body: some View {
        LabeledContent {
            Button("Open Keyboard Settings…") { AVPermissions.openKeyboardSettings() }
        } label: {
            Text("Set the fn key to do nothing")
            Text("Otherwise macOS may open the emoji picker when you let go of fn. In Keyboard settings, set **Press 🌐 key to** → **Do Nothing**.")
        }
    }
}
