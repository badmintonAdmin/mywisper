//
//  SettingsManager.swift
//  MyWhisper
//
//  Created by Сергей Борисов on 12.03.2026.
//

import Foundation
import AppKit
import ServiceManagement
import Security

enum TranscriptionEngine: String, CaseIterable {
    case fastApple = "fastApple"
    case apple = "apple"
    /// Parakeet Ultra (post-trained NVIDIA Parakeet TDT v3) on the Neural Engine (FluidAudio). Apple Silicon only.
    case parakeet = "parakeet"
    case whisper = "whisper"
    case cloud = "cloud"

    var displayName: String {
        switch self {
        case .fastApple: return "Apple Live (instant, streams as you speak)"
        case .apple: return "Apple Speech (fast, lower quality)"
        case .parakeet: return "Parakeet Ultra (fast & accurate, 25 languages incl. Russian)"
        case .whisper: return "Whisper (standard, slower)"
        case .cloud: return "Cloud (OpenAI gpt-4o-transcribe)"
        }
    }

    /// Engines selectable on this Mac. Apple Live needs macOS 26's SpeechAnalyzer;
    /// on older systems the case is hidden entirely (a stored "fastApple" preference
    /// still degrades gracefully — DictationManager falls back to classic Apple Speech).
    static var availableCases: [TranscriptionEngine] {
        var cases = allCases
        if #unavailable(macOS 26.0) { cases.removeAll { $0 == .fastApple } }
        if !ParakeetController.isSupported { cases.removeAll { $0 == .parakeet } }
        return cases
    }

    /// Engine for a fresh install: Apple Live where the OS has it (instant, no download;
    /// languages this macOS can't serve fall back to classic Apple Speech per session),
    /// otherwise classic Apple Speech.
    static var freshInstallDefault: TranscriptionEngine {
        if #available(macOS 26.0, *) { return .fastApple }
        return .apple
    }
}

/// Visual style of the on-screen recording indicator.
enum OverlayStyle: String, CaseIterable {
    case classic = "classic"
    case island = "island"

    var displayName: String {
        switch self {
        case .classic: return "Floating pill (draggable)"
        case .island: return "Notch island (top center)"
        }
    }
}

/// A speech-recognition language option. `code` is the canonical locale identifier we store
/// in `selectedLanguage` (e.g. "en-US"); "auto" is a sentinel meaning "let the engine detect".
struct DictationLanguage: Identifiable, Equatable {
    let code: String
    let displayName: String
    var id: String { code }

    /// True for the special "detect language automatically" option.
    var isAuto: Bool { code == DictationLanguage.autoCode }
    /// True for the "follow the system language" option.
    var isSystem: Bool { code == DictationLanguage.systemCode }

    static let autoCode = "auto"
    static let systemCode = "system"

    /// The concrete language "System" resolves to: the user's first preferred language
    /// matched against our list, falling back to English.
    ///
    /// `Locale.preferredLanguages`, NOT `Locale.current`: for an app with no matching
    /// localization (ours ships English-only) `Locale.current`'s language collapses to the
    /// app's localization — it reported "en" on a Russian-language Mac, which sent Russian
    /// speech into the English recognizer.
    static func resolvedSystemCode() -> String {
        preferredCodes().first ?? "en-US"
    }

    /// Our language codes for the user's preferred languages, in their order, deduped —
    /// e.g. ["en-RU", "ru-RU"] system prefs → ["en-US", "ru-RU"]. The Auto race derives
    /// its pair from this list, so a bilingual Mac races its own two languages out of
    /// the box.
    /// The user's language list, read LIVE. `Locale.preferredLanguages` is captured at
    /// process launch — after the user switches the Mac's language it keeps returning the
    /// old order until relaunch, which sent Russian speech to the English recognizer.
    /// The AppleLanguages preference reflects the change immediately.
    static func liveSystemLanguageTags() -> [String] {
        if let tags = UserDefaults.standard.stringArray(forKey: "AppleLanguages"), !tags.isEmpty {
            return tags
        }
        return Locale.preferredLanguages
    }

    static func preferredCodes() -> [String] {
        var seen = Set<String>()
        var out: [String] = []
        for preferred in liveSystemLanguageTags() {
            let lang = String(preferred.prefix(2)).lowercased()
            if let match = all.first(where: { $0.code.lowercased().hasPrefix(lang + "-") }),
               seen.insert(match.code).inserted {
                out.append(match.code)
            }
        }
        return out
    }

    /// Maps the sentinel "system" to its concrete language; every other code (including
    /// "auto") passes through. Engines never see "system".
    static func resolved(_ code: String) -> String {
        code == systemCode ? resolvedSystemCode() : code
    }

    /// ISO-639-1 code passed to Whisper / OpenAI (first 2 chars of the locale), or "auto".
    var isoCode: String {
        isAuto ? DictationLanguage.autoCode : String(code.prefix(2)).lowercased()
    }

    /// The full list shown in the menu bar and Settings. Defined in one place so all three
    /// engines and both UIs stay in sync.
    static let all: [DictationLanguage] = [
        DictationLanguage(code: autoCode, displayName: "Auto (detect)"),
        DictationLanguage(code: systemCode, displayName: "System language"),
        DictationLanguage(code: "en-US", displayName: "English"),
        DictationLanguage(code: "ru-RU", displayName: "Русский"),
        DictationLanguage(code: "es-ES", displayName: "Español"),
        DictationLanguage(code: "fr-FR", displayName: "Français"),
        DictationLanguage(code: "de-DE", displayName: "Deutsch"),
        DictationLanguage(code: "it-IT", displayName: "Italiano"),
        DictationLanguage(code: "pt-PT", displayName: "Português"),
        DictationLanguage(code: "nl-NL", displayName: "Nederlands"),
        DictationLanguage(code: "pl-PL", displayName: "Polski"),
        DictationLanguage(code: "uk-UA", displayName: "Українська"),
        DictationLanguage(code: "zh-CN", displayName: "中文"),
        DictationLanguage(code: "ja-JP", displayName: "日本語"),
        DictationLanguage(code: "ko-KR", displayName: "한국어"),
        DictationLanguage(code: "id-ID", displayName: "Bahasa Indonesia"),
    ]

    static func displayName(for code: String) -> String {
        all.first(where: { $0.code == code })?.displayName ?? code
    }
}

struct DictionaryEntry: Identifiable, Codable, Equatable {
    let id: UUID
    var wrong: String
    var correct: String

    init(wrong: String, correct: String) {
        self.id = UUID()
        self.wrong = wrong
        self.correct = correct
    }
}

struct AIPromptPreset: Identifiable, Codable, Equatable {
    let id: UUID
    var name: String
    var prompt: String

    init(name: String, prompt: String) {
        self.id = UUID()
        self.name = name
        self.prompt = prompt
    }

    /// True for the six bundled presets (matched by name). Built-ins can't be deleted.
    var isBuiltIn: Bool {
        AIPromptPreset.builtIn.contains(where: { $0.name == name })
    }

    /// Human-friendly one-line description of what each built-in mode does, shown in Settings.
    /// Falls back to a generic line for custom modes.
    var humanDescription: String {
        AIPromptPreset.descriptions[name] ?? "Custom mode — your own instructions for the AI."
    }

    /// One-liners keyed by built-in preset name.
    static let descriptions: [String: String] = [
        "Clean Up": "Fixes grammar, punctuation and formatting. Keeps your words and language.",
        "Translate to English": "Translates whatever you say into natural, fluent English.",
        "Translate to Russian": "Translates whatever you say into natural, fluent Russian.",
        "Developer Style": "Tightens text into clear developer prose for commits, comments and docs.",
        "Warm & Friendly": "Rewrites your text in a warm, friendly, conversational tone.",
        "Formal Business": "Rewrites your text in a polished, professional business tone.",
    ]

    static let builtIn: [AIPromptPreset] = [
        AIPromptPreset(
            name: "Clean Up",
            prompt: "You are a text editor. Clean up the following dictated text: fix grammar, punctuation, and formatting. Keep the original meaning and language. Return only the cleaned text, nothing else."
        ),
        AIPromptPreset(
            name: "Translate to English",
            prompt: "You are a translator. The user speaks in any language. Translate the following text into natural, fluent English. Return only the translation, nothing else."
        ),
        AIPromptPreset(
            name: "Translate to Russian",
            prompt: "You are a translator. The user speaks in any language. Translate the following text into natural, fluent Russian. Return only the translation, nothing else."
        ),
        AIPromptPreset(
            name: "Developer Style",
            prompt: "You are a technical writer. Rewrite the following dictated text in a clear, concise developer style suitable for code comments, commit messages, or technical documentation. Fix grammar and formatting. Return only the rewritten text, nothing else."
        ),
        AIPromptPreset(
            name: "Warm & Friendly",
            prompt: "You are a writing assistant. Rewrite the following dictated text in a warm, friendly, conversational tone. Fix grammar and make it sound natural and approachable. Return only the rewritten text, nothing else."
        ),
        AIPromptPreset(
            name: "Formal Business",
            prompt: "You are a business writing assistant. Rewrite the following dictated text in a professional, formal business tone suitable for emails and documents. Fix grammar and formatting. Return only the rewritten text, nothing else."
        ),
    ]
}

class SettingsManager: ObservableObject {
    static let shared = SettingsManager()

    @Published var engine: TranscriptionEngine {
        didSet {
            UserDefaults.standard.set(engine.rawValue, forKey: "transcriptionEngine")
            if engine == .cloud && oldValue != .cloud && !OpenAIConsent.isGranted {
                let previous = oldValue
                OpenAIConsent.request { [weak self] granted in
                    if !granted { self?.engine = previous }
                }
            }
        }
    }

    /// Look of the on-screen recording indicator: classic draggable pill or Talkify-style
    /// notch island docked at the top center of the screen.
    @Published var overlayStyle: OverlayStyle {
        didSet { UserDefaults.standard.set(overlayStyle.rawValue, forKey: "overlayStyle") }
    }

    // MARK: Island visual picks (all ported from Talkify's HUD settings)

    /// The voice-reactive visual in the island's band while recording.
    @Published var islandVisual: IslandVoiceVisual {
        didSet { UserDefaults.standard.set(islandVisual.rawValue, forKey: "islandVisual") }
    }

    /// Which waveform look renders when `islandVisual == .waveform`.
    @Published var islandWaveformStyle: IslandWaveformStyle {
        didSet { UserDefaults.standard.set(islandWaveformStyle.rawValue, forKey: "islandWaveformStyle") }
    }

    /// Color palette for the Edge Glow beam + particle cloud.
    @Published var islandGlowPalette: IslandGlowPalette {
        didSet { UserDefaults.standard.set(islandGlowPalette.rawValue, forKey: "islandGlowPalette") }
    }

    /// Whether the Edge Glow's particle cloud renders inside the island.
    @Published var islandGlowParticles: Bool {
        didSet { UserDefaults.standard.set(islandGlowParticles, forKey: "islandGlowParticles") }
    }

    /// How the island enters and leaves the screen edge.
    @Published var islandRevealStyle: IslandRevealStyle {
        didSet { UserDefaults.standard.set(islandRevealStyle.rawValue, forKey: "islandRevealStyle") }
    }

    /// Our own chrome inside the island, individually removable so the island can be as
    /// clean as Talkify's (which shows only the visual).
    @Published var islandShowTimer: Bool {
        didSet { UserDefaults.standard.set(islandShowTimer, forKey: "islandShowTimer") }
    }
    @Published var islandShowStopButton: Bool {
        didSet { UserDefaults.standard.set(islandShowStopButton, forKey: "islandShowStopButton") }
    }
    @Published var islandShowRecordingDot: Bool {
        didSet { UserDefaults.standard.set(islandShowRecordingDot, forKey: "islandShowRecordingDot") }
    }

    @Published var whisperModelPath: String {
        didSet { UserDefaults.standard.set(whisperModelPath, forKey: "whisperModelPath") }
    }

    @Published var selectedLanguage: String {
        didSet { UserDefaults.standard.set(selectedLanguage, forKey: "selectedLanguage") }
    }

    /// Push-to-talk: holding the recording hotkey dictates for as long as it's held and
    /// pastes on release; a quick tap still starts a hands-free session (tap again to stop).
    @Published var pushToTalkEnabled: Bool {
        didSet { UserDefaults.standard.set(pushToTalkEnabled, forKey: "pushToTalkEnabled") }
    }

    /// Second dictation language ("" = off). Gets its own trigger — hold right ⌥ — so
    /// switching languages needs no settings change (both engines stay prewarmed).
    @Published var secondLanguage: String {
        didSet { UserDefaults.standard.set(secondLanguage, forKey: "secondLanguage") }
    }

    /// Translate-as-you-dictate target (ISO code like "es"; "" = off). Hold right ⌘,
    /// speak in the primary language, the translation is pasted. Needs macOS 15+.
    @Published var translationTargetLanguage: String {
        didSet { UserDefaults.standard.set(translationTargetLanguage, forKey: "translationTargetLanguage") }
    }

    /// Whether the translate trigger should be armed on this system.
    var translationActive: Bool {
        if #available(macOS 26.0, *) {
            return !translationTargetLanguage.isEmpty
        }
        return false
    }

    /// Unique ID of the preferred audio input device, or "" to use the system default.
    /// Matches `AVCaptureDevice.uniqueID`.
    @Published var selectedInputDeviceID: String {
        didSet { UserDefaults.standard.set(selectedInputDeviceID, forKey: "selectedInputDeviceID") }
    }

    /// When enabled, long Whisper dictations are transcribed live in fixed-length segments while
    /// you're still speaking, so stopping a multi-minute recording returns the text almost
    /// instantly instead of running Whisper over the whole file at the end. Whisper engine only;
    /// short recordings behave exactly as before (a single tail segment).
    @Published var liveTranscriptionEnabled: Bool {
        didSet { UserDefaults.standard.set(liveTranscriptionEnabled, forKey: "liveTranscriptionEnabled") }
    }

    /// Length of each live-transcription audio segment, in seconds. Larger values mean fewer seams
    /// (slightly better accuracy at segment boundaries) but more audio left to process when you stop.
    @Published var liveSegmentSeconds: Double {
        didSet { UserDefaults.standard.set(liveSegmentSeconds, forKey: "liveSegmentSeconds") }
    }

    @Published var hotkeyDoubleTapInterval: Double {
        didSet { UserDefaults.standard.set(hotkeyDoubleTapInterval, forKey: "hotkeyDoubleTapInterval") }
    }

    @Published var useDoubleTapFn: Bool {
        didSet { UserDefaults.standard.set(useDoubleTapFn, forKey: "useDoubleTapFn") }
    }

    /// Mac App Store build only: opt-in automatic paste (simulated ⌘V) into the focused field.
    /// Off by default; needs the Accessibility ("post events") permission. The site build always
    /// auto-pastes when Accessibility is granted and ignores this flag.
    @Published var autoPasteEnabled: Bool {
        didSet { UserDefaults.standard.set(autoPasteEnabled, forKey: "autoPasteEnabled") }
    }

    @Published var useCustomHotkey: Bool {
        didSet { UserDefaults.standard.set(useCustomHotkey, forKey: "useCustomHotkey") }
    }

    @Published var customHotkeyKeyCode: UInt16 {
        didSet { UserDefaults.standard.set(Int(customHotkeyKeyCode), forKey: "customHotkeyKeyCode") }
    }

    @Published var customHotkeyModifiers: NSEvent.ModifierFlags {
        didSet { UserDefaults.standard.set(Int(customHotkeyModifiers.rawValue), forKey: "customHotkeyModifiers") }
    }

    // MARK: - AI Processing Settings

    @Published var aiProcessingEnabled: Bool {
        didSet {
            UserDefaults.standard.set(aiProcessingEnabled, forKey: "aiProcessingEnabled")
            if aiProcessingEnabled && !oldValue && !OpenAIConsent.isGranted {
                OpenAIConsent.request { [weak self] granted in
                    if !granted { self?.aiProcessingEnabled = false }
                }
            }
        }
    }

    @Published var openAIKey: String {
        // Stored in the Keychain, not UserDefaults (which is a plain-text plist).
        didSet { APIKeyStore.save(openAIKey) }
    }

    @Published var openAIModel: String {
        didSet { UserDefaults.standard.set(openAIModel, forKey: "openAIModel") }
    }

    @Published var aiSystemPrompt: String {
        didSet { UserDefaults.standard.set(aiSystemPrompt, forKey: "aiSystemPrompt") }
    }

    @Published var aiPresets: [AIPromptPreset] {
        didSet {
            if let data = try? JSONEncoder().encode(aiPresets) {
                UserDefaults.standard.set(data, forKey: "aiPresets")
            }
        }
    }

    // MARK: - AI Toggle Hotkey

    @Published var useAIToggleHotkey: Bool {
        didSet { UserDefaults.standard.set(useAIToggleHotkey, forKey: "useAIToggleHotkey") }
    }

    @Published var aiToggleHotkeyKeyCode: UInt16 {
        didSet { UserDefaults.standard.set(Int(aiToggleHotkeyKeyCode), forKey: "aiToggleHotkeyKeyCode") }
    }

    @Published var aiToggleHotkeyModifiers: NSEvent.ModifierFlags {
        didSet { UserDefaults.standard.set(Int(aiToggleHotkeyModifiers.rawValue), forKey: "aiToggleHotkeyModifiers") }
    }

    var aiToggleHotkeyDisplayString: String {
        HotkeyManager.hotkeyDisplayString(modifiers: aiToggleHotkeyModifiers, keyCode: aiToggleHotkeyKeyCode)
    }

    // MARK: - Cycle AI Mode Hotkey

    @Published var useCycleModeHotkey: Bool {
        didSet { UserDefaults.standard.set(useCycleModeHotkey, forKey: "useCycleModeHotkey") }
    }

    @Published var cycleModeHotkeyKeyCode: UInt16 {
        didSet { UserDefaults.standard.set(Int(cycleModeHotkeyKeyCode), forKey: "cycleModeHotkeyKeyCode") }
    }

    @Published var cycleModeHotkeyModifiers: NSEvent.ModifierFlags {
        didSet { UserDefaults.standard.set(Int(cycleModeHotkeyModifiers.rawValue), forKey: "cycleModeHotkeyModifiers") }
    }

    var cycleModeHotkeyDisplayString: String {
        HotkeyManager.hotkeyDisplayString(modifiers: cycleModeHotkeyModifiers, keyCode: cycleModeHotkeyKeyCode)
    }

    // MARK: - Cancel Hotkey

    @Published var cancelHotkeyKeyCode: UInt16 {
        didSet { UserDefaults.standard.set(Int(cancelHotkeyKeyCode), forKey: "cancelHotkeyKeyCode") }
    }

    var cancelHotkeyDisplayString: String {
        HotkeyManager.keyCodeToString(cancelHotkeyKeyCode)
    }

    // MARK: - Onboarding

    @Published var hasCompletedOnboarding: Bool {
        didSet { UserDefaults.standard.set(hasCompletedOnboarding, forKey: "hasCompletedOnboarding") }
    }

    /// Play a light sound cue when recording starts, so it's clear the hotkey fired.
    @Published var playStartSound: Bool {
        didSet { UserDefaults.standard.set(playStartSound, forKey: "playStartSound") }
    }

    /// Selectable cue sounds: built-in macOS system sounds + custom bundled mp3s,
    /// discovered at runtime. See `SoundLibrary`.
    static var availableSounds: [String] { SoundLibrary.allCueSounds }

    /// Which sound to play for the start/finish cue.
    @Published var selectedSoundName: String {
        didSet { UserDefaults.standard.set(selectedSoundName, forKey: "selectedSoundName") }
    }

    /// Play a fixed tap sound when AI processing is toggled or the AI mode is cycled via hotkey.
    /// On/off only — the sound itself is not configurable.
    @Published var aiActionSoundEnabled: Bool {
        didSet { UserDefaults.standard.set(aiActionSoundEnabled, forKey: "aiActionSoundEnabled") }
    }

    /// Show a persistent Dock icon (regular app) so MyWhisper is always reachable even when the
    /// menu-bar icon is hidden behind the notch. AppDelegate applies the activation policy.
    @Published var showDockIcon: Bool {
        didSet { UserDefaults.standard.set(showDockIcon, forKey: "showDockIcon") }
    }

    // MARK: - Custom Dictionary

    @Published var customDictionaryEnabled: Bool {
        didSet { UserDefaults.standard.set(customDictionaryEnabled, forKey: "customDictionaryEnabled") }
    }

    @Published var customDictionary: [DictionaryEntry] {
        didSet {
            if let data = try? JSONEncoder().encode(customDictionary) {
                UserDefaults.standard.set(data, forKey: "customDictionary")
            }
        }
    }

    // MARK: - Vocabulary Terms (smart single-word dictionary)

    @Published var vocabularyTerms: [String] {
        didSet {
            if let data = try? JSONEncoder().encode(vocabularyTerms) {
                UserDefaults.standard.set(data, forKey: "vocabularyTerms")
            }
        }
    }

    @Published var selectedPresetId: UUID? {
        didSet {
            if let id = selectedPresetId {
                UserDefaults.standard.set(id.uuidString, forKey: "selectedPresetId")
            } else {
                UserDefaults.standard.removeObject(forKey: "selectedPresetId")
            }
        }
    }

    /// Selectable OpenAI models for AI post-processing, cheap → most capable.
    /// gpt-4o-mini is the default (plenty for cleanup); the GPT-5 family is available for
    /// users who want higher quality.
    static let availableModels = [
        "gpt-4o-mini",
        "gpt-4o",
        "gpt-4-turbo",
        "gpt-5-mini",
        "gpt-5",
        "gpt-5.4-mini",
        "gpt-5.5",
        "gpt-5.5-pro",
    ]

    var customHotkeyDisplayString: String {
        HotkeyManager.hotkeyDisplayString(modifiers: customHotkeyModifiers, keyCode: customHotkeyKeyCode)
    }

    init() {
        let engineRaw = UserDefaults.standard.string(forKey: "transcriptionEngine")
            ?? TranscriptionEngine.freshInstallDefault.rawValue
        self.engine = TranscriptionEngine(rawValue: engineRaw) ?? TranscriptionEngine.freshInstallDefault

        let overlayStyleRaw = UserDefaults.standard.string(forKey: "overlayStyle") ?? ""
        self.overlayStyle = OverlayStyle(rawValue: overlayStyleRaw) ?? .classic

        self.islandVisual = IslandVoiceVisual(
            rawValue: UserDefaults.standard.string(forKey: "islandVisual") ?? ""
        ) ?? .waveform
        self.islandWaveformStyle = IslandWaveformStyle(
            rawValue: UserDefaults.standard.string(forKey: "islandWaveformStyle") ?? ""
        ) ?? .silver
        self.islandGlowPalette = IslandGlowPalette(
            rawValue: UserDefaults.standard.string(forKey: "islandGlowPalette") ?? ""
        ) ?? .spectrum
        self.islandGlowParticles = UserDefaults.standard.object(forKey: "islandGlowParticles") == nil
            ? true
            : UserDefaults.standard.bool(forKey: "islandGlowParticles")
        self.islandRevealStyle = IslandRevealStyle(
            rawValue: UserDefaults.standard.string(forKey: "islandRevealStyle") ?? ""
        ) ?? .slide
        self.islandShowTimer = UserDefaults.standard.object(forKey: "islandShowTimer") == nil
            ? true
            : UserDefaults.standard.bool(forKey: "islandShowTimer")
        self.islandShowStopButton = UserDefaults.standard.object(forKey: "islandShowStopButton") == nil
            ? true
            : UserDefaults.standard.bool(forKey: "islandShowStopButton")
        self.islandShowRecordingDot = UserDefaults.standard.object(forKey: "islandShowRecordingDot") == nil
            ? true
            : UserDefaults.standard.bool(forKey: "islandShowRecordingDot")
        self.whisperModelPath = UserDefaults.standard.string(forKey: "whisperModelPath") ?? ""
        self.selectedLanguage = UserDefaults.standard.string(forKey: "selectedLanguage") ?? "en-US"

        self.pushToTalkEnabled = UserDefaults.standard.object(forKey: "pushToTalkEnabled") == nil
            ? true
            : UserDefaults.standard.bool(forKey: "pushToTalkEnabled")
        self.secondLanguage = UserDefaults.standard.string(forKey: "secondLanguage") ?? ""
        self.translationTargetLanguage = UserDefaults.standard.string(forKey: "translationTargetLanguage") ?? ""
        self.selectedInputDeviceID = UserDefaults.standard.string(forKey: "selectedInputDeviceID") ?? ""

        // Live transcription: default ON so long dictations feel fast out of the box.
        self.liveTranscriptionEnabled = UserDefaults.standard.object(forKey: "liveTranscriptionEnabled") == nil
            ? true : UserDefaults.standard.bool(forKey: "liveTranscriptionEnabled")
        let storedSegSeconds = UserDefaults.standard.double(forKey: "liveSegmentSeconds")
        self.liveSegmentSeconds = storedSegSeconds > 0 ? storedSegSeconds : 60

        let interval = UserDefaults.standard.double(forKey: "hotkeyDoubleTapInterval")
        self.hotkeyDoubleTapInterval = interval > 0 ? interval : 0.4

        self.useDoubleTapFn = UserDefaults.standard.object(forKey: "useDoubleTapFn") == nil
            ? true
            : UserDefaults.standard.bool(forKey: "useDoubleTapFn")

        // Custom hotkey: default to ⌥Space, enabled by default
        self.autoPasteEnabled = UserDefaults.standard.bool(forKey: "autoPasteEnabled")
        self.useCustomHotkey = UserDefaults.standard.object(forKey: "useCustomHotkey") == nil
            ? true
            : UserDefaults.standard.bool(forKey: "useCustomHotkey")

        let storedKeyCode = UserDefaults.standard.integer(forKey: "customHotkeyKeyCode")
        self.customHotkeyKeyCode = storedKeyCode > 0 ? UInt16(storedKeyCode) : 49 // 49 = Space

        let storedMods = UserDefaults.standard.integer(forKey: "customHotkeyModifiers")
        if storedMods > 0 {
            self.customHotkeyModifiers = NSEvent.ModifierFlags(rawValue: UInt(storedMods))
        } else {
            self.customHotkeyModifiers = [.option]
        }

        // AI Toggle Hotkey: default to ⌃⌥A, enabled by default (user-overridable in Settings)
        self.useAIToggleHotkey = UserDefaults.standard.object(forKey: "useAIToggleHotkey") == nil
            ? true
            : UserDefaults.standard.bool(forKey: "useAIToggleHotkey")

        let storedAIKeyCode = UserDefaults.standard.integer(forKey: "aiToggleHotkeyKeyCode")
        self.aiToggleHotkeyKeyCode = storedAIKeyCode > 0 ? UInt16(storedAIKeyCode) : 0 // 0 = A

        let storedAIMods = UserDefaults.standard.integer(forKey: "aiToggleHotkeyModifiers")
        if storedAIMods > 0 {
            self.aiToggleHotkeyModifiers = NSEvent.ModifierFlags(rawValue: UInt(storedAIMods))
        } else {
            self.aiToggleHotkeyModifiers = [.control, .option]
        }

        // Cycle AI Mode Hotkey: default to ⌃⌥M, enabled by default (user-overridable in Settings)
        self.useCycleModeHotkey = UserDefaults.standard.object(forKey: "useCycleModeHotkey") == nil
            ? true
            : UserDefaults.standard.bool(forKey: "useCycleModeHotkey")

        let storedCycleKeyCode = UserDefaults.standard.integer(forKey: "cycleModeHotkeyKeyCode")
        self.cycleModeHotkeyKeyCode = storedCycleKeyCode > 0 ? UInt16(storedCycleKeyCode) : 46 // 46 = M

        let storedCycleMods = UserDefaults.standard.integer(forKey: "cycleModeHotkeyModifiers")
        if storedCycleMods > 0 {
            self.cycleModeHotkeyModifiers = NSEvent.ModifierFlags(rawValue: UInt(storedCycleMods))
        } else {
            self.cycleModeHotkeyModifiers = [.control, .option]
        }

        // Cancel hotkey: default to Escape (keyCode 53)
        let storedCancelKeyCode = UserDefaults.standard.integer(forKey: "cancelHotkeyKeyCode")
        self.cancelHotkeyKeyCode = storedCancelKeyCode > 0 ? UInt16(storedCancelKeyCode) : 53

        // Onboarding
        self.hasCompletedOnboarding = UserDefaults.standard.bool(forKey: "hasCompletedOnboarding")
        // Default ON when never set.
        self.playStartSound = UserDefaults.standard.object(forKey: "playStartSound") == nil
            ? true : UserDefaults.standard.bool(forKey: "playStartSound")
        self.selectedSoundName = UserDefaults.standard.string(forKey: "selectedSoundName") ?? "Pop"
        // Default ON when never set.
        self.aiActionSoundEnabled = UserDefaults.standard.object(forKey: "aiActionSoundEnabled") == nil
            ? true : UserDefaults.standard.bool(forKey: "aiActionSoundEnabled")
        self.showDockIcon = UserDefaults.standard.bool(forKey: "showDockIcon")

        // AI Processing
        self.aiProcessingEnabled = UserDefaults.standard.bool(forKey: "aiProcessingEnabled")
        // One-time move of a key saved by older versions from UserDefaults into the Keychain.
        if let legacyKey = UserDefaults.standard.string(forKey: "openAIKey") {
            if !legacyKey.isEmpty && APIKeyStore.load().isEmpty { APIKeyStore.save(legacyKey) }
            if !APIKeyStore.load().isEmpty || legacyKey.isEmpty {
                UserDefaults.standard.removeObject(forKey: "openAIKey")
            }
        }
        self.openAIKey = APIKeyStore.load()
        self.openAIModel = UserDefaults.standard.string(forKey: "openAIModel") ?? "gpt-4o-mini"
        self.aiSystemPrompt = UserDefaults.standard.string(forKey: "aiSystemPrompt")
            ?? AIPromptPreset.builtIn[0].prompt

        if let presetsData = UserDefaults.standard.data(forKey: "aiPresets"),
           let decoded = try? JSONDecoder().decode([AIPromptPreset].self, from: presetsData) {
            self.aiPresets = decoded
        } else {
            self.aiPresets = AIPromptPreset.builtIn
        }

        // Custom Dictionary
        self.customDictionaryEnabled = UserDefaults.standard.object(forKey: "customDictionaryEnabled") == nil
            ? true
            : UserDefaults.standard.bool(forKey: "customDictionaryEnabled")

        if let dictData = UserDefaults.standard.data(forKey: "customDictionary"),
           let decoded = try? JSONDecoder().decode([DictionaryEntry].self, from: dictData) {
            self.customDictionary = decoded
        } else {
            self.customDictionary = []
        }

        if let vocabData = UserDefaults.standard.data(forKey: "vocabularyTerms"),
           let decoded = try? JSONDecoder().decode([String].self, from: vocabData) {
            self.vocabularyTerms = decoded
        } else {
            self.vocabularyTerms = []
        }

        if let idString = UserDefaults.standard.string(forKey: "selectedPresetId"),
           let id = UUID(uuidString: idString) {
            self.selectedPresetId = id
        } else {
            self.selectedPresetId = nil
        }

        // Auto-fix model path: if empty OR points to non-existent file, find a valid model
        let modelFileExists = !whisperModelPath.isEmpty && FileManager.default.fileExists(atPath: whisperModelPath)
        if !modelFileExists {
            if !whisperModelPath.isEmpty {
                print("MyWhisper: Stored model path no longer exists: \(whisperModelPath)")
            }
            var foundPath: String?
            let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            let copiedModel = appSupport.appendingPathComponent("MyWhisper/models/ggml-tiny.bin")
            if FileManager.default.fileExists(atPath: copiedModel.path) {
                foundPath = copiedModel.path
                print("MyWhisper: Auto-selected model: \(copiedModel.path)")
            } else if let bundledModel = Bundle.main.url(forResource: "ggml-tiny", withExtension: "bin") {
                foundPath = bundledModel.path
                print("MyWhisper: Auto-selected bundled model: \(bundledModel.path)")
            }
            if let path = foundPath {
                whisperModelPath = path
                // didSet doesn't fire during init(), so save manually
                UserDefaults.standard.set(path, forKey: "whisperModelPath")
            }
            // Fresh install with a Whisper model already on disk: use Whisper — but only where
            // Apple Live isn't available (Apple Live is the default on macOS 26+).
            if TranscriptionEngine.freshInstallDefault != .fastApple,
               !whisperModelPath.isEmpty && UserDefaults.standard.string(forKey: "transcriptionEngine") == nil {
                engine = .whisper
                UserDefaults.standard.set(engine.rawValue, forKey: "transcriptionEngine")
            }
        }

        // One-time migration: move anyone still on the previous default record hotkey (⌃⌥Space)
        // to the new default (⌥Space). Users who picked their own hotkey are left untouched.
        if !UserDefaults.standard.bool(forKey: "didMigrateHotkeyOptSpace") {
            let oldDefault = NSEvent.ModifierFlags([.control, .option]).rawValue
            if customHotkeyKeyCode == 49 && customHotkeyModifiers.rawValue == oldDefault {
                customHotkeyModifiers = [.option]   // didSet persists it
            }
            UserDefaults.standard.set(true, forKey: "didMigrateHotkeyOptSpace")
        }
    }

    // MARK: - AI Mode Helpers

    /// Advance to the next AI mode preset (wrapping around), update the active system prompt,
    /// and return the newly-selected preset. No-op returning nil if there are no presets.
    @discardableResult
    func cycleToNextPreset() -> AIPromptPreset? {
        guard !aiPresets.isEmpty else { return nil }
        let nextIndex: Int
        if let id = selectedPresetId,
           let current = aiPresets.firstIndex(where: { $0.id == id }) {
            nextIndex = (current + 1) % aiPresets.count
        } else {
            // No active preset (or a detached custom prompt) — start at the first.
            nextIndex = 0
        }
        let next = aiPresets[nextIndex]
        selectedPresetId = next.id
        aiSystemPrompt = next.prompt
        return next
    }

    // MARK: - Dictionary Helpers

    func dictionaryPromptAddendum() -> String? {
        let active = customDictionary.filter { !$0.wrong.isEmpty && !$0.correct.isEmpty }
        guard customDictionaryEnabled && !active.isEmpty else { return nil }
        let lines = active.map { "- \"\($0.wrong)\" → \"\($0.correct)\"" }.joined(separator: "\n")
        return "\n\nIMPORTANT: The following words/phrases are often misrecognized by speech recognition. Always use the correct spelling when you encounter these or similar-sounding words:\n\(lines)"
    }

    func applyDictionaryReplacements(to text: String) -> String {
        guard customDictionaryEnabled else { return text }
        var result = text
        for entry in customDictionary where !entry.wrong.isEmpty && !entry.correct.isEmpty {
            result = result.replacingOccurrences(
                of: entry.wrong,
                with: entry.correct,
                options: [.caseInsensitive]
            )
        }
        return result
    }

    // MARK: - Vocabulary Helpers

    /// Build vocabulary hint string for OpenAI Whisper API prompt parameter
    func vocabularyPromptHint() -> String? {
        guard customDictionaryEnabled else { return nil }
        let terms = vocabularyTerms.filter { !$0.isEmpty }
        guard !terms.isEmpty else { return nil }
        return terms.joined(separator: ", ")
    }

    /// Build vocabulary addendum for AI system prompt
    func vocabularyAIAddendum() -> String? {
        guard customDictionaryEnabled else { return nil }
        let terms = vocabularyTerms.filter { !$0.isEmpty }
        guard !terms.isEmpty else { return nil }
        let list = terms.map { "- \($0)" }.joined(separator: "\n")
        return "\n\nCRITICAL VOCABULARY CORRECTIONS: The following are correct technical terms. Speech recognition often badly misspells these. You MUST find any word that sounds even remotely similar to these terms and replace it with the correct spelling. For example, \"dogploy\", \"dock ploy\", \"dog ploy\", \"dokploy\" should all become \"Dokploy\". Be aggressive — if a word could possibly be a mangled version of one of these terms, use the correct spelling:\n\(list)"
    }

    /// Scans known locations for Whisper .bin model files
    /// True when the selected Whisper model file actually exists on disk.
    var hasUsableWhisperModel: Bool {
        !whisperModelPath.isEmpty && FileManager.default.fileExists(atPath: whisperModelPath)
    }

    /// If the selected model is missing (never chosen, deleted, moved), select a model that IS
    /// on disk — preferring Base, the recommended default. Returns true when a usable model is
    /// selected afterwards.
    @discardableResult
    func autoSelectWhisperModelIfNeeded() -> Bool {
        if hasUsableWhisperModel { return true }
        let models = findAvailableModels()
        guard let pick = models.first(where: { URL(fileURLWithPath: $0.path).lastPathComponent == "ggml-base.bin" })
                ?? models.first else { return false }
        whisperModelPath = pick.path
        print("MyWhisper: Auto-selected available model: \(pick.path)")
        return true
    }

    func findAvailableModels() -> [(name: String, path: String)] {
        var models: [(name: String, path: String)] = []
        let fm = FileManager.default

        // Scan MyWhisper's own models directory
        let appSupport = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let ownModelDir = appSupport.appendingPathComponent("MyWhisper/models")
        scanDirectory(ownModelDir, into: &models)

        // Scan app bundle Resources for bundled models
        if let resourceURL = Bundle.main.resourceURL {
            scanDirectory(resourceURL, into: &models)
        }

        #if !APPSTORE
        // Scan SuperWhisper models
        let superwhisperDir = appSupport.appendingPathComponent("superwhisper")
        scanDirectory(superwhisperDir, into: &models)

        // Scan whisper.cpp models directory
        let home = fm.homeDirectoryForCurrentUser
        let whisperCppModels = home.appendingPathComponent("Downloads/whisper.cpp/models")
        scanDirectory(whisperCppModels, into: &models)
        #endif

        return models
    }

    private func scanDirectory(_ dir: URL, into models: inout [(name: String, path: String)]) {
        let fm = FileManager.default
        guard let files = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) else { return }
        for file in files where file.pathExtension == "bin" && file.lastPathComponent.hasPrefix("ggml") {
            let name = file.deletingPathExtension().lastPathComponent
            if !models.contains(where: { $0.path == file.path }) {
                models.append((name: name, path: file.path))
            }
        }
    }
}

// MARK: - Launch at Login

/// Thin wrapper around `SMAppService.mainApp` (macOS 13+). SMAppService is the source of
/// truth; `isEnabled` simply mirrors its `.status` so a SwiftUI Toggle can bind to it.
class LaunchAtLoginManager: ObservableObject {
    static let shared = LaunchAtLoginManager()

    @Published var isEnabled: Bool = false

    private init() {
        refresh()
    }

    func refresh() {
        isEnabled = SMAppService.mainApp.status == .enabled
    }

    /// Register/unregister the login item and re-sync `isEnabled` from the new status.
    func setEnabled(_ enabled: Bool) {
        do {
            if enabled {
                if SMAppService.mainApp.status != .enabled {
                    try SMAppService.mainApp.register()
                }
            } else {
                if SMAppService.mainApp.status == .enabled {
                    try SMAppService.mainApp.unregister()
                }
            }
        } catch {
            print("MyWhisper: Launch-at-login \(enabled ? "register" : "unregister") failed: \(error.localizedDescription)")
        }
        refresh()
    }
}

/// The OpenAI API key lives in the user's Keychain (generic password), not in UserDefaults.
enum APIKeyStore {
    private static let service = "com.barssoft.mywhisper.openai"
    private static let account = "api-key"

    private static var baseQuery: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: account]
    }

    static func load() -> String {
        #if DEBUG
        if ScreenshotExporter.isActive { return "" }   // never show (or prompt for) the real key
        #endif
        var query = baseQuery
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data, let key = String(data: data, encoding: .utf8) else { return "" }
        return key
    }

    static func save(_ key: String) {
        #if DEBUG
        if ScreenshotExporter.isActive { return }
        #endif
        SecItemDelete(baseQuery as CFDictionary)
        guard !key.isEmpty else { return }
        var item = baseQuery
        item[kSecValueData as String] = Data(key.utf8)
        item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        let status = SecItemAdd(item as CFDictionary, nil)
        if status != errSecSuccess { print("MyWhisper: could not save API key to Keychain (\(status))") }
    }
}
