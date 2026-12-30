import SwiftUI

/// Whether a row in a pick-one list is the current choice.
struct SelectionMark: View {
    let isOn: Bool

    var body: some View {
        Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
            .font(.system(size: 15))
            .foregroundStyle(isOn ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.tertiary))
            .accessibilityHidden(true)
    }
}

/// The shared layout of a model in Settings and onboarding: choice, logo,
/// name over one line of detail, then its control.
struct ChoiceRow<Trailing: View>: View {
    let logo: Image
    let title: String
    let detail: String
    var tag: String?
    var needsAttention = false
    /// Off for things that have to be set up before they can be chosen.
    var showsMark = true
    let isSelected: Bool
    let select: () -> Void
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(spacing: 12) {
            if showsMark { SelectionMark(isOn: isSelected) }
            LogoMark(image: logo, size: 17)
                .foregroundStyle(.primary)
                .frame(width: 22)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(title)
                    if let tag { Tag(text: tag) }
                }
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(needsAttention ? AnyShapeStyle(.orange) : AnyShapeStyle(.secondary))
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 12)
            trailing
        }
        .padding(.vertical, 2)
        .contentShape(Rectangle())
        .onTapGesture(perform: select)
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityAction(named: "Use \(title)", select)
    }
}

/// A download in flight: how far along it is, and a way out.
struct DownloadProgress: View {
    let fraction: Double
    let cancel: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            ProgressView(value: fraction)
                .frame(width: 90)
            Button(action: cancel) {
                Image(systemName: "xmark.circle.fill")
                    .foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .help("Cancel download")
        }
    }
}

/// A quiet "…" menu for a row's rarely needed actions.
struct MoreMenu<Content: View>: View {
    let help: String
    @ViewBuilder var content: Content

    var body: some View {
        Menu { content } label: {
            Image(systemName: "ellipsis")
                .foregroundStyle(.secondary)
                .frame(width: 20, height: 20)
                .contentShape(Rectangle())
        }
        .menuStyle(.button)
        .menuIndicator(.hidden)
        .buttonStyle(.plain)
        .fixedSize()
        .help(help)
    }
}

/// One speech model, with its download and delete controls.
struct ModelRow: View {
    let model: SpeechModel
    var tag: String?

    @Environment(AppModel.self) private var app
    @State private var confirmDelete = false

    private var state: InstallState { app.models.state(of: model) }
    private var isSelected: Bool { state.isInstalled && app.preferences.speechModel == model }

    var body: some View {
        ChoiceRow(
            logo: Theme.logo(for: model.family),
            title: model.title,
            detail: detail,
            tag: tag,
            needsAttention: { if case .failed = state { true } else { false } }(),
            showsMark: state.isInstalled,
            isSelected: isSelected,
            select: select
        ) {
            HStack(spacing: 10) {
                if !state.isBusy {
                    Text(facts)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .fixedSize()
                }
                control
            }
        }
        .confirmationDialog("Delete \(model.title)?", isPresented: $confirmDelete) {
            Button("Delete", role: .destructive) { app.models.delete(model) }
        } message: {
            Text("You can download it again at any time.")
        }
    }

    private var detail: String {
        let switching = app.models.switchWhenReady == model
        switch state {
        case .downloading(let fraction):
            return "Downloading, \(fraction.formatted(.percent.precision(.fractionLength(0))))." + (switching ? " Kaze will switch to it when it's ready." : "")
        case .preparing: return "Optimizing for this Mac. This happens once and can take a few minutes."
        case .failed(let message): return message
        case .unavailable(let reason): return reason
        default: return model.summary
        }
    }

    private var facts: String {
        let size = state.isInstalled ? app.models.diskUsageText(for: model.rawValue) ?? model.downloadSize : model.downloadSize
        return [model.languages, size].compactMap { $0 }.joined(separator: " · ")
    }

    @ViewBuilder
    private var control: some View {
        switch state {
        case .checking, .preparing:
            ProgressView().controlSize(.small)
        case .notInstalled, .failed:
            Button("Get", action: select)
                .help(model.requiresDownload ? "Download and use \(model.title)" : "Install the language files from Apple")
        case .downloading(let fraction):
            DownloadProgress(fraction: fraction) { app.models.cancelDownload(model) }
        case .installed where model.requiresDownload:
            MoreMenu(help: "More") {
                Button("Delete…", role: .destructive) { confirmDelete = true }
            }
        case .installed, .unavailable:
            EmptyView()
        }
    }

    private func select() {
        switch state {
        case .checking, .unavailable: break
        default: app.selectSpeechModel(model)
        }
    }
}
