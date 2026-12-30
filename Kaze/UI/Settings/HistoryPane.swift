import AppKit
import SwiftUI

struct HistoryPane: View {
    @Environment(AppModel.self) private var app
    @State private var query = ""
    @State private var confirmClear = false

    private var days: [(day: Date, items: [HistoryItem])] {
        let items = query.isEmpty ? app.history.items : app.history.items.filter { item in
            [item.text, item.rawText, item.appName].contains { $0?.localizedCaseInsensitiveContains(query) == true }
        }
        return Dictionary(grouping: items) { Calendar.current.startOfDay(for: $0.date) }
            .map { (day: $0.key, items: $0.value) }
            .sorted { $0.day > $1.day }
    }

    var body: some View {
        @Bindable var prefs = app.preferences
        let days = days
        VStack(spacing: 0) {
            Group {
                if app.history.items.isEmpty {
                    ContentUnavailableView {
                        Label("No dictations yet", systemImage: "waveform")
                    } description: {
                        Text(prefs.saveHistory
                            ? "\(prefs.activationMode.verb) \(prefs.shortcut.displayName) anywhere and start talking."
                            : "Turn on Keep history to save what you dictate.")
                    }
                } else if days.isEmpty {
                    ContentUnavailableView.search(text: query)
                } else {
                    List {
                        ForEach(days, id: \.day) { day, items in
                            Section(Self.title(for: day)) {
                                ForEach(items) { HistoryRow(item: $0) }
                            }
                        }
                    }
                    .listStyle(.inset)
                    .scrollContentBackground(.hidden)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            Divider()
            HStack(spacing: 16) {
                Toggle("Keep history", isOn: $prefs.saveHistory)
                    .toggleStyle(.checkbox)
                Spacer()
                if app.history.totalWords > 0 {
                    Text(stats)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .help("Everything you've dictated, compared with typing at 40 words per minute")
                }
                Button("Clear…") { confirmClear = true }
                    .disabled(app.history.items.isEmpty)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 10)
        }
        .searchable(text: $query, placement: .toolbar, prompt: "Search")
        .confirmationDialog("Clear all dictation history?", isPresented: $confirmClear) {
            Button("Clear History", role: .destructive) { app.history.clear() }
        } message: {
            Text("This also resets your totals, and can't be undone.")
        }
    }

    private var stats: String {
        let words = app.history.totalWords
        let minutes = app.history.totalDuration / 60
        var parts = ["\(words.formatted()) words"]
        if minutes > 0 { parts.append("\((Double(words) / minutes).formatted(.number.precision(.fractionLength(0)))) per minute") }
        let saved = Double(words) / 40 - minutes
        if saved >= 1 {
            parts.append(Duration.seconds(saved * 60).formatted(.units(allowed: [.hours, .minutes], width: .abbreviated)) + " saved")
        }
        return parts.joined(separator: " · ")
    }

    private static func title(for day: Date) -> String {
        let calendar = Calendar.current
        if calendar.isDateInToday(day) { return "Today" }
        if calendar.isDateInYesterday(day) { return "Yesterday" }
        let sameYear = calendar.isDate(day, equalTo: Date(), toGranularity: .year)
        return day.formatted(sameYear ? .dateTime.weekday(.wide).month(.wide).day() : .dateTime.year().month(.wide).day())
    }
}

/// One dictation. Click to read it in full, with the original transcript.
private struct HistoryRow: View {
    let item: HistoryItem
    @Environment(AppModel.self) private var app
    @State private var hovering = false
    @State private var expanded = false
    @State private var copied = false

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            AppIcon(image: icon, size: 20)
                .help(item.appName ?? "Unknown app")
            VStack(alignment: .leading, spacing: 4) {
                if expanded {
                    Text(item.text).textSelection(.enabled)
                    if let raw = item.rawText {
                        Text(item.isVoiceEdit == true ? "You asked: \(raw)" : "You said: \(raw)")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                    }
                } else {
                    Text(item.text).lineLimit(2)
                }
                HStack(spacing: 5) {
                    Text(caption)
                    if item.isVoiceEdit == true {
                        Image(systemName: "pencil.line").help("Voice edit")
                    } else if item.rawText != nil {
                        Image(systemName: "wand.and.sparkles").help("Cleaned up")
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Button(action: { copy(item.text) }) {
                Image(systemName: copied ? "checkmark" : "doc.on.doc")
                    .frame(width: 16)
            }
            .buttonStyle(.borderless)
            .opacity(hovering || copied ? 1 : 0)
            .help("Copy")
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
        .onTapGesture { expanded.toggle() }
        .onHover { hovering = $0 }
        .contextMenu {
            Button("Copy") { copy(item.text) }
            if let raw = item.rawText {
                Button(item.isVoiceEdit == true ? "Copy Spoken Instruction" : "Copy Original Transcript") { copy(raw) }
            }
            Divider()
            Button("Delete", role: .destructive) { app.history.delete(item) }
        }
    }

    private var caption: String {
        var parts = [item.date.formatted(date: .omitted, time: .shortened)]
        if let app = item.appName { parts.append(app) }
        if expanded {
            parts.append(item.model.title)
            parts.append("\(item.duration.formatted(.number.precision(.fractionLength(0)))) s spoken")
        }
        return parts.joined(separator: " · ")
    }

    private var icon: NSImage? {
        item.appBundleID
            .flatMap { NSWorkspace.shared.urlForApplication(withBundleIdentifier: $0) }
            .map { NSWorkspace.shared.icon(forFile: $0.path) }
    }

    private func copy(_ text: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        copied = true
        Task {
            try? await Task.sleep(for: .seconds(1.2))
            copied = false
        }
    }
}
