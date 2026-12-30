import AppKit
import SwiftUI

// Settings use standard macOS controls. Onboarding is dressier, with Liquid
// Glass in the system accent color. Motion everywhere is short and settles
// without bouncing.

extension Color {
    /// Pure black in light mode, pure white in dark. `.primary` inside a
    /// button picks up the window tint, and `.labelColor` is translucent.
    static let solidLabel = Color(nsColor: NSColor(name: nil) { $0.isDark ? .white : .black })
    /// The chosen tab in a `PillPicker`.
    static let pill = Color(nsColor: NSColor(name: nil) { $0.isDark ? NSColor(white: 1, alpha: 0.18) : .white })
}

private extension NSAppearance {
    var isDark: Bool { bestMatch(from: [.aqua, .darkAqua]) == .darkAqua }
}

extension Animation {
    /// For things that appear, part and settle.
    static let kaze = Animation.smooth(duration: 0.28)
    /// For presses, hovers and small state flips.
    static let kazeQuick = Animation.smooth(duration: 0.16)
}

private struct MotionModifier<Value: Equatable>: ViewModifier {
    let animation: Animation
    let value: Value
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content.animation(reduceMotion ? nil : animation, value: value)
    }
}

extension View {
    /// Animates changes to `value` Kaze's way, respecting Reduce Motion.
    func motion<Value: Equatable>(_ animation: Animation = .kaze, value: Value) -> some View {
        modifier(MotionModifier(animation: animation, value: value))
    }

    /// A quiet rounded surface for cards and groups.
    func surface(selected: Bool = false, radius: CGFloat = 14) -> some View {
        background(.primary.opacity(selected ? 0.08 : 0.04), in: RoundedRectangle(cornerRadius: radius, style: .continuous))
    }
}

enum Theme {
    /// The vendor's logo, as a template image that takes the current ink.
    static func logo(for family: SpeechModel.Family) -> Image {
        switch family {
        case .apple: Image(systemName: "apple.logo")
        case .parakeet: Image("nvidia-icon")
        case .phonon: Image("fermion-icon")
        case .tinyASR: Image("telegram-icon")
        case .whisper: Image("openai-icon")
        }
    }

    static let superwhisperLogo = Image("superwhisper-icon")
}

/// A vendor logo drawn in solid ink at a given size.
struct LogoMark: View {
    let image: Image
    var size: CGFloat

    var body: some View {
        image
            .renderingMode(.template)
            .resizable()
            .aspectRatio(contentMode: .fit)
            .frame(width: size, height: size)
    }
}

// MARK: - Glass controls

/// A round clear-glass icon button. Pass `morph` to let it melt in and out of
/// its neighbours inside a `GlassEffectContainer`.
struct GlassIconButton: View {
    let systemImage: String
    let help: String
    var size: CGFloat = 32
    var symbolSize: CGFloat = 12
    var tint: Color? = nil
    var morph: (id: String, namespace: Namespace.ID)?
    let action: () -> Void
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: symbolSize, weight: .medium))
                .foregroundStyle(tint == nil ? Color.solidLabel.opacity(isEnabled ? 0.9 : 0.3) : Color.white)
                .contentTransition(.symbolEffect(.replace))
                .frame(width: size, height: size)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .glassEffect(tint.map { .regular.tint($0).interactive(isEnabled) } ?? .regular.interactive(isEnabled), in: .circle)
        .modifier(GlassMorph(morph: morph))
        .help(help)
        .accessibilityLabel(help)
    }
}

/// A clear-glass capsule button with a label. `isProminent` fills it with the accent
/// the primary action of a screen.
struct GlassCapsuleButton: View {
    let title: String
    var systemImage: String?
    var isProminent = false
    var height: CGFloat = 34
    var morph: (id: String, namespace: Namespace.ID)?
    let action: () -> Void
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .contentTransition(.symbolEffect(.replace))
                }
                Text(title)
                    .contentTransition(.numericText())
            }
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(isProminent ? Color.white : Color.solidLabel.opacity(isEnabled ? 0.9 : 0.3))
            .padding(.horizontal, 16)
            .frame(height: height)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .glassEffect(isProminent ? .regular.tint(.accentColor).interactive(isEnabled) : .regular.interactive(isEnabled), in: .capsule)
        .modifier(GlassMorph(morph: morph))
        .fixedSize()
        .accessibilityLabel(title)
    }
}

/// A glass capsule that doubles as a progress bar: it fills with the accent as
/// work proceeds, with the label shown in reverse over the filled part.
/// Tapping while running cancels.
struct GlassProgressButton: View {
    let title: String
    var systemImage: String?
    /// `nil` when idle; 0...1 while running.
    let progress: Double?
    var runningTitle: String = "Downloading"
    var width: CGFloat = 150
    var height: CGFloat = 30
    var morph: (id: String, namespace: Namespace.ID)?
    let start: () -> Void
    let cancel: () -> Void
    @State private var hovering = false

    var body: some View {
        let running = progress != nil
        Button { running ? cancel() : start() } label: {
            GeometryReader { proxy in
                let filled = proxy.size.width * min(max(progress ?? 0, 0), 1)
                ZStack(alignment: .leading) {
                    if running {
                        Rectangle().fill(Color.accentColor).frame(width: filled)
                            .frame(maxHeight: .infinity)
                            .transition(.opacity)
                    }
                    label(running: running).foregroundStyle(Color.solidLabel.opacity(0.9))
                    if running {
                        label(running: running).foregroundStyle(Color.white)
                            .mask(alignment: .leading) { Rectangle().frame(width: filled) }
                    }
                }
                .frame(width: proxy.size.width, height: proxy.size.height, alignment: .leading)
                .clipShape(Capsule())
                .motion(.smooth(duration: 0.35), value: progress)
            }
            .frame(width: width, height: height)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .glassEffect(.regular.interactive(), in: .capsule)
        .modifier(GlassMorph(morph: morph))
        .onHover { hovering = $0 }
        .help(running ? "Cancel" : title)
    }

    private func label(running: Bool) -> some View {
        HStack(spacing: 6) {
            if running {
                Text(hovering ? "Cancel" : "\(runningTitle) \((progress ?? 0).formatted(.percent.precision(.fractionLength(0))))")
                    .monospacedDigit()
                    .contentTransition(.numericText())
            } else {
                if let systemImage { Image(systemName: systemImage) }
                Text(title)
            }
        }
        .font(.system(size: 12, weight: .semibold))
        .frame(maxWidth: .infinity)
    }
}

private struct GlassMorph: ViewModifier {
    let morph: (id: String, namespace: Namespace.ID)?
    func body(content: Content) -> some View {
        if let morph { content.glassEffectID(morph.id, in: morph.namespace) } else { content }
    }
}

// MARK: - Small pieces

/// A single keyboard key, drawn like a physical key cap.
struct KeyCap: View {
    let label: String
    var size: Size = .regular

    enum Size { case small, regular, large }

    private var fontSize: CGFloat {
        switch size {
        case .small: 11
        case .regular: 13
        case .large: 20
        }
    }

    var body: some View {
        Text(label)
            .font(.system(size: fontSize, weight: .semibold, design: .rounded))
            .foregroundStyle(Color.solidLabel)
            .padding(.horizontal, size == .large ? 14 : 7)
            .frame(minWidth: size == .large ? 48 : (size == .small ? 20 : 28),
                   minHeight: size == .large ? 48 : (size == .small ? 20 : 26))
            .background(.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: size == .large ? 12 : 6, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: size == .large ? 12 : 6, style: .continuous)
                    .strokeBorder(.primary.opacity(0.12))
            }
    }
}

struct ShortcutCaps: View {
    let shortcut: Shortcut
    var size: KeyCap.Size = .regular

    var body: some View {
        HStack(spacing: size == .large ? 8 : 4) {
            ForEach(Array(shortcut.keyCaps.enumerated()), id: \.offset) { _, cap in
                KeyCap(label: cap, size: size)
            }
        }
    }
}

/// A quiet pill label, e.g. "Recommended".
struct Tag: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold))
            .foregroundStyle(Color.solidLabel.opacity(0.75))
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(.primary.opacity(0.07), in: Capsule())
    }
}

/// Flat tabs: a soft grey capsule with a white pill behind the chosen option.
struct PillPicker<Value: Hashable>: View {
    let label: String
    let options: [Value]
    @Binding var selection: Value
    let title: (Value) -> String
    var symbol: ((Value) -> String)? = nil
    @Namespace private var pill

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options, id: \.self) { option in
                let selected = option == selection
                Button { selection = option } label: {
                    HStack(spacing: 6) {
                        if let symbol { Image(systemName: symbol(option)) }
                        Text(title(option))
                    }
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(Color.solidLabel.opacity(selected ? 1 : 0.7))
                    .lineLimit(1)
                    .fixedSize()
                    .padding(.horizontal, 13)
                    .frame(height: 28)
                    .background {
                        if selected {
                            Capsule()
                                .fill(Color.pill)
                                .matchedGeometryEffect(id: "pill", in: pill)
                        }
                    }
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(.primary.opacity(0.06), in: Capsule())
        .motion(.kazeQuick, value: selection)
        .accessibilityRepresentation {
            Picker(label, selection: $selection) {
                ForEach(options, id: \.self) { Text(title($0)).tag($0) }
            }
        }
    }
}
