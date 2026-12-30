import SwiftUI

struct ModelsPane: View {
    @Environment(AppModel.self) private var app
    @State private var appleLanguages: [Locale] = []

    var body: some View {
        let ready = SpeechModel.pickerOrder.filter { app.models.state(of: $0).isInstalled }
        let others = SpeechModel.pickerOrder.filter { !app.models.state(of: $0).isInstalled }
        SettingsPage {
            if !ready.isEmpty {
                Section("On this Mac") {
                    ForEach(ready) { ModelRow(model: $0, tag: tag(for: $0)) }
                }
            }

            languageSection

            if !others.isEmpty {
                Section("Available") {
                    ForEach(others) { ModelRow(model: $0, tag: tag(for: $0)) }
                }
            }

            Section {} footer: {
                Text("Every model runs entirely on your Mac. Your voice never leaves it.")
            }
        }
        .motion(value: ready)
        .task {
            app.models.refresh()
            appleLanguages = await AppleSpeechEngine.supportedLanguages()
        }
    }

    private func tag(for model: SpeechModel) -> String? {
        model == .parakeetV2 ? "Best for English" : nil
    }

    // MARK: - Language

    @ViewBuilder
    private var languageSection: some View {
        let model = app.preferences.speechModel
        Section {
            if model.isEnglishOnly {
                LabeledContent("Language", value: "English")
            } else if model.family == .parakeet {
                LabeledContent("Language", value: "Detected automatically")
            } else {
                let options = languageOptions(for: model)
                Picker("Language", selection: Binding(get: { selectedLanguage(in: options) }, set: { app.setLanguage($0) })) {
                    Text(automaticTitle(for: model)).tag(String?.none)
                    Divider()
                    ForEach(options, id: \.id) { Text($0.name).tag(String?.some($0.id)) }
                }
            }
        }
    }

    private func automaticTitle(for model: SpeechModel) -> String {
        if model.family == .whisper { return "Detect automatically" }
        return "System (\(Locale.current.localizedString(forLanguageCode: Locale.current.language.languageCode?.identifier ?? "en") ?? "English"))"
    }

    private func languageOptions(for model: SpeechModel) -> [(id: String, name: String)] {
        let ids = model.family == .whisper ? WhisperEngine.languageCodes : appleLanguages.map(\.identifier)
        var options = ids.map { (id: $0, name: name(of: $0)) }
        // Chosen for another model and missing here; show it rather than a
        // blank picker.
        if let current = app.preferences.language, match(current, in: options) == nil {
            options.append((current, "\(name(of: current)) (not supported)"))
        }
        return options.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    private func name(of id: String) -> String {
        Locale.current.localizedString(forIdentifier: id == "jw" ? "jv" : id) ?? id
    }

    private func selectedLanguage(in options: [(id: String, name: String)]) -> String? {
        app.preferences.language.flatMap { match($0, in: options) }
    }

    /// The same language under this model's own identifier, so switching
    /// between Apple's `pt_BR` and Whisper's `pt` keeps the choice.
    private func match(_ language: String, in options: [(id: String, name: String)]) -> String? {
        let code = WhisperEngine.languageCode(for: language)
        return options.first { $0.id == language }?.id
            ?? options.first { WhisperEngine.languageCode(for: $0.id) == code }?.id
    }
}
