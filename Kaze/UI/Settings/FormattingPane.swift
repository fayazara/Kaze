import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct FormattingPane: View {
    @Environment(AppModel.self) private var app
    /// The provider whose API key is being entered.
    @State private var addingKeyFor: CleanUpEngine?

    private var ready: Bool { app.models.isCleanUpReady(app.preferences.cleanUpEngine) }

    var body: some View {
        @Bindable var prefs = app.preferences
        SettingsPage {
            Section {
                Toggle(isOn: Binding(get: { prefs.formattingEnabled && ready }, set: { prefs.formattingEnabled = $0 })) {
                    Text("Clean up what I say")
                    Text(ready ? "Removes fillers and false starts, and writes numbers, dates and emails properly." : "Set up a model below to turn this on.")
                }
                .disabled(!ready)
                if let error = app.dictation.cleanUpError {
                    Label("Your last dictation was pasted as spoken. \(error)", systemImage: "exclamationmark.triangle.fill")
                        .font(.callout)
                        .foregroundStyle(.orange)
                }
            }

            Section("Model") {
                ForEach(CleanUpEngine.allCases) { engine in
                    CleanUpEngineRow(engine: engine, addingKeyFor: $addingKeyFor)
                    if addingKeyFor == engine, let account = app.models.keyAccount(for: engine), !account.hasKey {
                        APIKeyField(account: account, engine: engine)
                    }
                }
                modelOptions
            }

            if prefs.formattingEnabled, ready {
                Section("Style") {
                    PillPicker(label: "Style", options: FormatStyle.allCases, selection: $prefs.formatStyle, title: \.title)
                    Text(prefs.formatStyle.example)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Toggle("Turn spoken lists into bullets", isOn: $prefs.allowLists)
                    Toggle("Lay out emails in mail apps", isOn: $prefs.emailInMailApps)
                }

                AppStylesSection()

                Section("Try it") { TryCleanUp() }
            }
        }
        .motion(value: prefs.formattingEnabled && ready)
        .motion(value: addingKeyFor)
    }

    /// Settings of the model in use.
    @ViewBuilder
    private var modelOptions: some View {
        @Bindable var prefs = app.preferences
        if ready {
            switch prefs.cleanUpEngine {
            case .chatGPT: ChatGPTOptions(account: app.models.chatGPT)
            case .claude: CloudModelPicker(provider: .anthropic, selection: $prefs.claudeModel)
            case .gemini: CloudModelPicker(provider: .google, selection: $prefs.geminiModel)
            case .instant, .s1Mini: EmptyView()
            }
        }
    }
}

/// One Clean Up model, with whatever it takes to set it up.
private struct CleanUpEngineRow: View {
    let engine: CleanUpEngine
    @Binding var addingKeyFor: CleanUpEngine?

    @Environment(AppModel.self) private var app
    @State private var confirmDelete = false

    private var account: ChatGPTAccount { app.models.chatGPT }
    private var keyAccount: APIKeyAccount? { app.models.keyAccount(for: engine) }
    private var isReady: Bool { app.models.isCleanUpReady(engine) }

    var body: some View {
        ChoiceRow(
            logo: logo,
            title: engine.title,
            detail: problem ?? detail,
            needsAttention: problem != nil,
            isSelected: isReady && app.preferences.cleanUpEngine == engine,
            select: select
        ) { control }
        .confirmationDialog("Delete \(engine.title)?", isPresented: $confirmDelete) {
            Button("Delete", role: .destructive) { app.models.deleteFormatter() }
        } message: {
            Text("You can download it again at any time.")
        }
    }

    private var logo: Image {
        switch engine {
        case .instant: Image(systemName: "bolt.fill")
        case .s1Mini: Theme.superwhisperLogo
        case .chatGPT: Image("openai-icon")
        case .claude: Image("anthropic-icon")
        case .gemini: Image("gemini-icon")
        }
    }

    private var detail: String {
        switch engine {
        case .instant: return "Simple rules, no AI. English only."
        case .s1Mini:
            if case .downloading(let fraction) = app.models.formatterState {
                return "Downloading, \(fraction.formatted(.percent.precision(.fractionLength(0))))."
            }
            return "By \(engine.vendor). Runs on your Mac. English only."
        case .chatGPT:
            if account.status == .signingIn { return "Finish signing in in your browser." }
            return account.email.map { "Signed in as \($0)." } ?? "Uses your ChatGPT plan. Sends transcripts to \(engine.vendor)."
        case .claude, .gemini:
            return "Uses your \(engine.vendor) API key. Sends transcripts to \(engine.vendor)."
        }
    }

    private var problem: String? {
        switch engine {
        case .instant: return nil
        case .s1Mini: if case .failed(let message) = app.models.formatterState { return message } else { return nil }
        case .chatGPT: if case .failed(let message) = account.status { return message } else { return nil }
        case .claude, .gemini: return keyAccount?.error
        }
    }

    @ViewBuilder
    private var control: some View {
        switch engine {
        case .instant:
            EmptyView()
        case .s1Mini:
            switch app.models.formatterState {
            case .installed:
                MoreMenu(help: "More") {
                    Button("Delete…", role: .destructive) { confirmDelete = true }
                }
            case .checking, .preparing:
                ProgressView().controlSize(.small)
            case .downloading(let fraction):
                DownloadProgress(fraction: fraction) { app.models.cancelFormatterDownload() }
            default:
                HStack(spacing: 10) {
                    Text(FormatterModel.downloadSize)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Button("Get", action: select)
                }
            }
        case .chatGPT:
            switch account.status {
            case .signedIn:
                MoreMenu(help: "ChatGPT account") {
                    Button("Sign Out", role: .destructive) { account.signOut() }
                }
            case .signingIn:
                Button("Cancel") { account.cancelSignIn() }
            case .signedOut, .failed:
                Button("Sign In", action: select)
            }
        case .claude, .gemini:
            if let keyAccount, keyAccount.hasKey {
                MoreMenu(help: "\(engine.vendor) API key") {
                    Link("Manage Keys…", destination: keyAccount.provider.consoleURL)
                    Divider()
                    Button("Remove Key", role: .destructive) { keyAccount.removeKey() }
                }
            } else {
                Button(addingKeyFor == engine ? "Cancel" : "Add Key") {
                    addingKeyFor = addingKeyFor == engine ? nil : engine
                }
            }
        }
    }

    /// Uses the model, or starts setting it up. Until that's done, the
    /// current model stays in use.
    private func select() {
        if isReady {
            addingKeyFor = nil
            app.preferences.useCleanUp(engine)
            return
        }
        switch engine {
        case .instant: break
        case .s1Mini: if !app.models.formatterState.isBusy { app.models.downloadFormatter() }
        case .chatGPT: if account.status != .signingIn { account.signIn() }
        case .claude, .gemini: addingKeyFor = engine
        }
    }
}

private struct ChatGPTOptions: View {
    let account: ChatGPTAccount
    @Environment(AppModel.self) private var app

    var body: some View {
        @Bindable var prefs = app.preferences
        Picker("Version", selection: $prefs.chatGPTModel) {
            Text("Automatic" + (account.resolvedModel(preferred: nil).map { " (\($0.displayName))" } ?? "")).tag(String?.none)
            if !account.models.isEmpty { Divider() }
            ForEach(account.models) { Text($0.displayName).tag(String?.some($0.slug)) }
        }
        if let model = account.resolvedModel(preferred: prefs.chatGPTModel), model.reasoningLevels.count > 1 {
            Picker("Thinking", selection: $prefs.chatGPTReasoning) {
                Text("Lowest").tag(String?.none)
                Divider()
                ForEach(model.reasoningLevels, id: \.self) { Text(Self.levelName($0)).tag(String?.some($0)) }
            }
            .help("Clean Up is simple work; the lowest level is fastest and uses the least of your plan.")
        }
    }

    private static func levelName(_ effort: String) -> String {
        switch effort {
        case "xhigh": "Extra High"
        default: effort.prefix(1).uppercased() + effort.dropFirst()
        }
    }
}

/// Picks among a key provider's models; `nil` means the lightest.
private struct CloudModelPicker: View {
    let provider: KeyProvider
    @Binding var selection: String?

    var body: some View {
        Picker("Version", selection: $selection) {
            Text("Automatic (\(provider.models[0].name))").tag(String?.none)
            Divider()
            ForEach(provider.models) { Text("\($0.name) · \($0.note)").tag(String?.some($0.id)) }
        }
        .help("Clean Up is simple work; the lightest model is fastest and cheapest.")
    }
}

/// Paste-in field for a provider API key, verified before it's saved.
struct APIKeyField: View {
    let account: APIKeyAccount
    let engine: CleanUpEngine
    @State private var draft = ""

    var body: some View {
        HStack(spacing: 8) {
            SecureField("API key", text: $draft, prompt: Text(account.provider.keyPlaceholder))
                .labelsHidden()
                .textFieldStyle(.roundedBorder)
                .onSubmit(save)
            if account.isVerifying {
                ProgressView().controlSize(.small)
            } else {
                Button("Save", action: save)
                    .disabled(draft.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            Link("Get a key", destination: account.provider.consoleURL)
                .fixedSize()
        }
    }

    private func save() {
        account.save(draft, turnOnFor: engine)
    }
}

// MARK: - Per app

/// Apps that get their own style.
private struct AppStylesSection: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        let rules = app.preferences.appStyles
        let suggestions = AppStyleSuggestions.available(excluding: rules)
        Section {
            ForEach(rules) { AppStyleRow(rule: $0) }
            HStack {
                AddAppMenu(taken: Set(rules.map(\.bundleID)), add: add)
                if !suggestions.isEmpty {
                    Button("Add Suggested (\(suggestions.count))") {
                        app.preferences.appStyles.append(contentsOf: suggestions)
                    }
                    .help(suggestions.map { "\($0.name): \($0.style.title)" }.joined(separator: "\n"))
                }
            }
        } header: {
            Text("Per app")
        } footer: {
            Text("Use a different style in some apps, such as Relaxed in chats or Code in your editor.")
        }
    }

    private func add(bundleID: String, name: String) {
        guard !app.preferences.appStyles.contains(where: { $0.bundleID == bundleID }) else { return }
        app.preferences.appStyles.append(AppStyleRule(bundleID: bundleID, name: name, style: AppStyle(app.preferences.formatStyle)))
    }
}

private struct AppStyleRow: View {
    let rule: AppStyleRule
    @Environment(AppModel.self) private var app

    var body: some View {
        HStack(spacing: 10) {
            AppIcon(image: rule.icon, size: 22)
            Text(rule.name)
                .lineLimit(1)
            Spacer()
            Picker(rule.name, selection: style) {
                ForEach(AppStyle.allCases) { Text($0.title).tag($0) }
            }
            .labelsHidden()
            .fixedSize()
            Button {
                app.preferences.appStyles.removeAll { $0.bundleID == rule.bundleID }
            } label: {
                Image(systemName: "minus.circle")
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .help("Use the default style in \(rule.name)")
        }
    }

    private var style: Binding<AppStyle> {
        Binding {
            rule.style
        } set: { new in
            guard let index = app.preferences.appStyles.firstIndex(where: { $0.bundleID == rule.bundleID }) else { return }
            app.preferences.appStyles[index].style = new
        }
    }
}

/// Adds an open app, or any app picked from disk.
private struct AddAppMenu: View {
    let taken: Set<String>
    let add: (_ bundleID: String, _ name: String) -> Void

    var body: some View {
        Menu("Add App") {
            let running = runningApps
            if !running.isEmpty {
                Section("Open Apps") {
                    ForEach(running, id: \.bundleID) { candidate in
                        Button(candidate.name) { add(candidate.bundleID, candidate.name) }
                    }
                }
                Divider()
            }
            Button("Choose App…", action: chooseApp)
        }
        .fixedSize()
    }

    private var runningApps: [(bundleID: String, name: String)] {
        NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular }
            .compactMap { running in
                guard let id = running.bundleIdentifier, id != Bundle.main.bundleIdentifier, !taken.contains(id) else { return nil }
                return (id, running.localizedName ?? id)
            }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    private func chooseApp() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.application]
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.prompt = "Add"
        guard panel.runModal() == .OK, let url = panel.url, let id = Bundle(url: url)?.bundleIdentifier else { return }
        add(id, AppStyleSuggestions.appName(at: url))
    }
}

struct AppIcon: View {
    let image: NSImage?
    let size: CGFloat

    var body: some View {
        Group {
            if let image {
                Image(nsImage: image).resizable()
            } else {
                Image(systemName: "app.dashed").resizable().foregroundStyle(.secondary)
            }
        }
        .frame(width: size, height: size)
    }
}

// MARK: - Try it

/// Type something the way you'd say it and run it through the current model.
private struct TryCleanUp: View {
    @Environment(AppModel.self) private var app
    @State private var sample = "so um i need to like send the report by uh friday no wait make that thursday and cc sarah at kaze dot app"
    @State private var output = ""
    @State private var isRunning = false
    @State private var elapsed: TimeInterval?

    var body: some View {
        TextField("Try it", text: $sample, prompt: Text("Type something the way you'd say it"), axis: .vertical)
            .textFieldStyle(.plain)
            .labelsHidden()
            .lineLimit(2...4)
            .multilineTextAlignment(.leading)
            .onSubmit { Task { await run() } }
        if !output.isEmpty {
            Text(output)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        HStack {
            Button("Clean Up") { Task { await run() } }
                .disabled(isRunning || sample.isEmpty)
            if isRunning { ProgressView().controlSize(.small) }
            Spacer()
            if let elapsed, !isRunning {
                Text("\(elapsed, format: .number.precision(.fractionLength(2))) s")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func run() async {
        guard !isRunning else { return }
        isRunning = true
        defer { isRunning = false }
        let started = Date()
        do {
            let prefs = app.preferences
            let cleaner = app.models.cleaner(for: prefs.cleanUpEngine)
            output = try await cleaner.format(sample, style: prefs.formatStyle, allowLists: prefs.allowLists, context: .general)
            if prefs.cleanUpEngine == .s1Mini { cleaner.unload() }
            if output.isEmpty { output = "(Nothing. Text that's only filler is dropped.)" }
        } catch {
            output = error.localizedDescription
        }
        elapsed = Date().timeIntervalSince(started)
    }
}
