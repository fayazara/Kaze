import AppKit
import AVFoundation
import Observation

/// The app's object graph. Created once at launch and shared by every window.
@Observable
final class AppModel {
    static let shared = AppModel()

    let preferences = Preferences.shared
    let models = ModelManager()
    let vocabulary = VocabularyStore()
    let history = HistoryStore()
    let permissions = PermissionMonitor()
    let updater = UpdaterManager()
    let dictation: DictationController

    private init() {
        // A previously chosen mic that's now ignored (e.g. Zoom's virtual
        // device) falls back to the default.
        if let id = preferences.microphoneID, let device = AVCaptureDevice(uniqueID: id), AudioInputDevice.isIgnored(device) {
            preferences.microphoneID = nil
        }
        dictation = DictationController(preferences: preferences, models: models, vocabulary: vocabulary, history: history)
        permissions.onAccessibilityGranted = { [weak self] in
            self?.startShortcutMonitoring()
        }
    }

    /// Whether the shortcut is live (needs Accessibility).
    private(set) var isShortcutActive = false

    func startShortcutMonitoring() {
        if !dictation.hotkey.isRunning {
            dictation.startMonitoring()
        }
        isShortcutActive = dictation.hotkey.isRunning
    }

    /// Starts using `model`, downloading it first if needed. The current
    /// model keeps working until the new one is ready.
    func selectSpeechModel(_ model: SpeechModel) {
        if models.state(of: model).isInstalled {
            models.switchWhenReady = nil
            preferences.speechModel = model
            models.warmUp(model)
            return
        }
        if models.state(of: preferences.speechModel).isInstalled {
            models.switchWhenReady = model
        } else {
            preferences.speechModel = model
        }
        if !models.state(of: model).isBusy { models.download(model) }
    }

    func setShortcut(_ shortcut: Shortcut) {
        preferences.shortcut = shortcut
        // One key can't do both; the dictation shortcut wins.
        if preferences.editShortcut == shortcut { preferences.editShortcut = nil }
        dictation.shortcutDidChange()
    }

    /// Sets the voice edit shortcut, or turns voice edits off with `nil`.
    func setEditShortcut(_ shortcut: Shortcut?) {
        guard shortcut != preferences.shortcut else {
            NSSound.beep()
            return
        }
        preferences.editShortcut = shortcut
        dictation.shortcutDidChange()
    }

    func setLanguage(_ language: String?) {
        preferences.language = language
        Task { await models.refreshAppleState() }
    }
}
