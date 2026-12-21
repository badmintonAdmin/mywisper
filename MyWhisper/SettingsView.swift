//
//  SettingsView.swift
//  MyWhisper
//
//  Created by Сергей Борисов on 12.03.2026.
//

import SwiftUI
import AppKit
import Combine
import UniformTypeIdentifiers
import Carbon.HIToolbox

// MARK: - Reusable Section Card

struct SectionCard<Content: View>: View {
    let title: String
    let icon: String
    var subtitle: String? = nil
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(.accentColor)
                    .frame(width: 24, height: 24)
                    .background(
                        RoundedRectangle(cornerRadius: 6)
                            .fill(Color.accentColor.opacity(0.12))
                    )
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.system(size: 13, weight: .semibold))
                    if let subtitle = subtitle {
                        Text(subtitle)
                            .font(.system(size: 11))
                            .foregroundColor(.secondary)
                    }
                }
            }

            content()
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color(NSColor.controlBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(Color.secondary.opacity(0.1), lineWidth: 1)
        )
    }
}

// MARK: - Status Pill

/// Shown wherever the local Whisper engine is selected but no model is on disk: says so plainly
/// and offers a one-click download of the recommended model (auto-selected when it finishes).
struct WhisperModelMissingBanner: View {
    @ObservedObject private var downloader = ModelDownloader.shared
    var showsMoreModelsHint = true

    var body: some View {
        let model = WhisperModel.recommended
        let isDownloading = downloader.downloadingModelId != nil
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundColor(.orange)
                    .font(.system(size: 14))
                VStack(alignment: .leading, spacing: 2) {
                    Text("Whisper model not downloaded")
                        .font(.system(size: 12, weight: .semibold))
                    Text("Local Whisper needs a speech model file before it can transcribe. Download it once — it stays on your Mac and works offline.")
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            HStack(spacing: 10) {
                if isDownloading {
                    ProgressView(value: downloader.downloadProgress)
                        .frame(width: 140)
                    Text("Downloading… \(Int(downloader.downloadProgress * 100))%")
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                } else {
                    Button {
                        downloader.downloadModel(model)
                    } label: {
                        Label("Download \(model.name) model (\(model.size))", systemImage: "arrow.down.circle.fill")
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.small)
                }
            }
            if let error = downloader.errorMessage, !isDownloading {
                Text(error)
                    .font(.system(size: 11))
                    .foregroundColor(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if showsMoreModelsHint && !isDownloading {
                Text("Want higher accuracy? Pick a bigger model in the Whisper Model list below.")
                    .font(.system(size: 10))
                    .foregroundColor(.secondary)
            }
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color.orange.opacity(0.10)))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.orange.opacity(0.35), lineWidth: 1))
    }
}

/// Parakeet model status + one-click download (≈600 MB, once). Shown when Parakeet is the
/// selected engine — in Settings and in onboarding (`compact`).
struct ParakeetModelCard: View {
    @ObservedObject private var parakeet = ParakeetController.shared
    var compact = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            switch parakeet.state {
            case .ready:
                StatusPill(text: "Parakeet ready — on-device, instant", icon: "checkmark.circle.fill", isGood: true)
            case .loading:
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("Loading Parakeet…").font(.system(size: 11)).foregroundColor(.secondary)
                }
            case .compiling:
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("Optimizing the model for this Mac (first time only, up to a minute)…")
                        .font(.system(size: 11)).foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            case .downloading(let fraction):
                HStack(spacing: 10) {
                    ProgressView(value: fraction).frame(width: 140)
                    Text("Downloading… \(Int(fraction * 100))%")
                        .font(.system(size: 11)).foregroundColor(.secondary)
                }
            case .notDownloaded, .failed:
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "arrow.down.circle")
                        .foregroundColor(.accentColor)
                        .font(.system(size: 14))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Parakeet model not downloaded")
                            .font(.system(size: 12, weight: .semibold))
                        if !compact {
                            Text("NVIDIA Parakeet v3 runs on your Mac's Neural Engine: near-instant, works offline, 25 European languages including Russian, Ukrainian, German and English, with automatic language detection.")
                                .font(.system(size: 11))
                                .foregroundColor(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                Button {
                    parakeet.prepare(userInitiated: true)
                } label: {
                    Label("Download Parakeet (\(ParakeetController.downloadSizeDescription))", systemImage: "arrow.down.circle.fill")
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                if case .failed(let message) = parakeet.state {
                    Text(message)
                        .font(.system(size: 11))
                        .foregroundColor(.red)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(compact ? 0 : 10)
        .background(compact ? nil : RoundedRectangle(cornerRadius: 8).fill(Color.accentColor.opacity(0.07)))
        .onAppear {
            if parakeet.state == .loading || parakeet.state == .notDownloaded { parakeet.prepare(userInitiated: false) }
        }
    }
}

struct StatusPill: View {
    let text: String
    let icon: String
    let isGood: Bool

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 10, weight: .semibold))
            Text(text)
                .font(.system(size: 11, weight: .medium))
        }
        .foregroundColor(isGood ? .green : .orange)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(
            RoundedRectangle(cornerRadius: 6)
                .fill((isGood ? Color.green : Color.orange).opacity(0.1))
        )
    }
}

// MARK: - Settings View

struct SettingsView: View {
    @ObservedObject var settings = SettingsManager.shared
    @ObservedObject var pendingStore = PendingRecordingsStore.shared
    @ObservedObject var launchAtLogin = LaunchAtLoginManager.shared
    @State private var availableModels: [(name: String, path: String)] = []
    @State private var selectedTab: SettingsTab? = .general
    @State private var availableInputDevices: [AudioInputDevice] = []
    @State private var accessibilityGranted = TextPaster.checkAccessibilityPermission()
    private let permissionTimer = Timer.publish(every: 1.5, on: .main, in: .common).autoconnect()

    enum SettingsTab: String, CaseIterable, Identifiable {
        case permissions = "Permissions"
        case general = "General"
        case ai = "AI Processing"
        case hotkey = "Hotkeys"
        case about = "About"

        var id: String { rawValue }

        var icon: String {
            switch self {
            case .permissions: return "exclamationmark.shield.fill"
            case .general: return "gearshape"
            case .ai: return "brain"
            case .hotkey: return "keyboard"
            case .about: return "info.circle"
            }
        }
    }

    /// Sidebar items. The attention-grabbing Permissions row only appears while Accessibility
    /// is missing, so it can't be ignored; it disappears once the permission is granted.
    private var visibleTabs: [SettingsTab] {
        accessibilityGranted
            ? [.general, .ai, .hotkey, .about]
            : [.permissions, .general, .ai, .hotkey, .about]
    }

    private var detailContent: some View {
        Group {
            switch selectedTab ?? .general {
            case .permissions: permissionsTab
            case .general: generalTab
            case .ai: aiProcessingTab
            case .hotkey: hotkeyTab
            case .about: aboutTab
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder
    private var splitLayout: some View {
        #if DEBUG
        if ScreenshotExporter.isActive {
            // Offscreen rendering can't draw the system sidebar (NSTableView + vibrancy), so
            // screenshots get a look-alike sidebar made of plain SwiftUI.
            HStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(visibleTabs) { tab in
                        sidebarRow(for: tab)
                            .font(.system(size: 13))
                            .padding(.horizontal, 10).padding(.vertical, 6)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(RoundedRectangle(cornerRadius: 6)
                                .fill(tab == (selectedTab ?? .general) ? Color.primary.opacity(0.10) : .clear))
                    }
                    Spacer()
                }
                .padding(.horizontal, 10).padding(.top, 14)
                .frame(width: 200)
                .background(Color(nsColor: NSColor(name: nil) { ap in
                    ap.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                        ? NSColor.underPageBackgroundColor
                        : NSColor(white: 0.925, alpha: 1)
                }))
                Divider()
                detailContent
            }
            .background(Color(nsColor: .windowBackgroundColor))
        } else {
            realSplitView
        }
        #else
        realSplitView
        #endif
    }

    private var realSplitView: some View {
        NavigationSplitView {
            List(visibleTabs, selection: $selectedTab) { tab in
                sidebarRow(for: tab)
                    .tag(tab)
            }
            .listStyle(.sidebar)
            .navigationSplitViewColumnWidth(min: 190, ideal: 200, max: 220)
        } detail: {
            detailContent
        }
    }

    var body: some View {
        splitLayout
        .frame(minWidth: 720, minHeight: 520)
        .onAppear {
            availableModels = settings.findAvailableModels()
            availableInputDevices = AudioInputDevices.available()
            accessibilityGranted = TextPaster.checkAccessibilityPermission()
            // Land on the Permissions page first if the permission is missing (and required).
            if !accessibilityGranted && SystemPermission.isRequired { selectedTab = .permissions }
            #if DEBUG
            if let tab = ScreenshotExporter.settingsTab { selectedTab = tab }
            #endif
        }
        .onReceive(permissionTimer) { _ in
            let granted = TextPaster.checkAccessibilityPermission()
            if granted != accessibilityGranted {
                accessibilityGranted = granted
                // Once granted, leave the Permissions page; if it just dropped, jump to it.
                if granted, selectedTab == .permissions { selectedTab = .general }
                if !granted && SystemPermission.isRequired { selectedTab = .permissions }
            }
        }
    }

    /// Dedicated Permissions page, reachable from the attention-grabbing orange sidebar row that
    /// appears whenever Accessibility is missing (and auto-selected on open). Makes the required
    /// action impossible to miss instead of being buried at the bottom of the Hotkeys tab.
    private var permissionsTab: some View {
        ScrollView {
            VStack(spacing: 16) {
                SectionCard(title: SystemPermission.name, icon: "exclamationmark.shield.fill",
                            subtitle: SystemPermission.purpose) {
                    VStack(alignment: .leading, spacing: 14) {
                        HStack(spacing: 10) {
                            Image(systemName: accessibilityGranted ? "checkmark.circle.fill" : "xmark.circle.fill")
                                .foregroundColor(accessibilityGranted ? .green : .orange)
                                .font(.system(size: 20))
                            Text(accessibilityGranted ? "Granted — you're all set." : "Not granted")
                                .font(.system(size: 14, weight: .semibold))
                            Spacer()
                        }

                        if !accessibilityGranted {
                            Text(SystemPermission.withoutIt)
                                .font(.system(size: 12))
                                .foregroundColor(.secondary)
                                .fixedSize(horizontal: false, vertical: true)

                            VStack(alignment: .leading, spacing: 6) {
                                Label("Click “Grant…” below", systemImage: "1.circle.fill")
                                Label("In the list, enable MyWhisper", systemImage: "2.circle.fill")
                                Label("Come back — this updates automatically", systemImage: "3.circle.fill")
                            }
                            .font(.system(size: 12))
                            .foregroundColor(.secondary)

                            Button {
                                TextPaster.requestAccessibilityPermission()
                                NSWorkspace.shared.open(SystemPermission.settingsURL)
                            } label: {
                                Label("Grant \(SystemPermission.name)…", systemImage: "lock.open")
                                    .frame(maxWidth: .infinity)
                            }
                            .controlSize(.large)
                            .buttonStyle(.borderedProminent)
                        }
                    }
                }

                SectionCard(title: "Microphone", icon: "mic", subtitle: "Required to record audio") {
                    Text("Requested automatically the first time you record. Manage it under System Settings → Privacy & Security → Microphone.")
                        .font(.system(size: 12))
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(16)
        }
    }

    @ViewBuilder
    private func sidebarRow(for tab: SettingsTab) -> some View {
        if tab == .permissions {
            Label(tab.rawValue, systemImage: tab.icon)
                .foregroundColor(.orange)
                .fontWeight(.semibold)
        } else if tab == .ai {
            Label {
                Text(tab.rawValue)
            } icon: {
                Image("openai")
                    .resizable()
                    .aspectRatio(contentMode: .fit)
                    .frame(width: 16, height: 16)
            }
        } else {
            Label(tab.rawValue, systemImage: tab.icon)
        }
    }

    // MARK: - General Tab

    /// Translate-as-you-dictate (Apple Translation, on-device). Hidden entirely on
    /// macOS < 15, where the framework doesn't exist.
    @ViewBuilder
    private var translationSection: some View {
        // The right-⌘ translate trigger needs Input Monitoring — not offered in the App Store build.
        if #available(macOS 26.0, *), !isAppStoreBuild {
            SectionCard(title: "Translate As You Dictate", icon: "character.bubble", subtitle: "Hold right ⌘ — speak your language, the translation is \(pastedWord)") {
                TranslationSettingsContent()
            }
        }
    }

    private var generalTab: some View {
        ScrollView {
            VStack(spacing: 12) {
                if !pendingStore.items.isEmpty {
                    pendingUploadsSection
                }

                #if APPSTORE
                AutoPasteCard()
                #endif

                SectionCard(title: "Transcription Engine", icon: "waveform", subtitle: "Choose how your speech is converted to text") {
                    Picker("Engine", selection: $settings.engine) {
                        ForEach(TranscriptionEngine.availableCases, id: \.self) { engine in
                            Text(engine.displayName).tag(engine)
                        }
                    }
                    .pickerStyle(.radioGroup)
                    .labelsHidden()

                    if settings.engine == .whisper && !settings.hasUsableWhisperModel {
                        WhisperModelMissingBanner()
                            .padding(.top, 4)
                    }

                    if settings.engine == .parakeet {
                        ParakeetModelCard()
                            .padding(.top, 4)
                    }

                    if settings.engine == .fastApple {
                        Divider().padding(.vertical, 4)
                        HStack(alignment: .top, spacing: 6) {
                            Image(systemName: "bolt.fill")
                                .foregroundColor(.yellow)
                                .font(.system(size: 12))
                            Text("Transcribes on-device while you speak — the text is ready the moment you stop. English, German, Spanish, French, Italian, Japanese, Korean, Portuguese and Chinese use Apple's newest engine; other languages (including Русский) stream through the classic Apple engine — still instant. With language set to Auto, BOTH your languages are recognized in parallel and the better result wins — speak either, no switching." + (ParakeetController.isSupported ? " For more accurate Russian, try Parakeet." : ""))
                                .font(.system(size: 11))
                                .foregroundColor(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }

                    if settings.engine == .cloud {
                        Divider().padding(.vertical, 4)
                        HStack(spacing: 6) {
                            Image(systemName: settings.openAIKey.isEmpty ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                                .foregroundColor(settings.openAIKey.isEmpty ? .orange : .green)
                                .font(.system(size: 12))
                            Text(settings.openAIKey.isEmpty
                                ? "API key required — set it in the AI Processing tab"
                                : "Using OpenAI API key from AI Processing settings")
                                .font(.system(size: 11))
                                .foregroundColor(.secondary)
                        }
                    }
                }

                SectionCard(title: "Recording Indicator", icon: "rectangle.topthird.inset.filled", subtitle: "How the on-screen overlay looks") {
                    Picker("Style", selection: $settings.overlayStyle) {
                        ForEach(OverlayStyle.allCases, id: \.self) { style in
                            Text(style.displayName).tag(style)
                        }
                    }
                    .pickerStyle(.radioGroup)
                    .labelsHidden()

                    Text(settings.overlayStyle == .island
                        ? "A black island growing out of the notch, with a voice-reactive visual."
                        : "A floating pill you can drag anywhere; the position is remembered.")
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)

                    if settings.overlayStyle == .island {
                        Divider().padding(.vertical, 6)
                        IslandSettingsSection()
                    }
                }

                if settings.engine == .whisper {
                    whisperModelSection

                    SectionCard(title: "Live Transcription", icon: "bolt", subtitle: "Transcribe long recordings while you speak") {
                        Toggle(isOn: $settings.liveTranscriptionEnabled) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Transcribe as you speak")
                                    .font(.system(size: 13))
                                Text("Long dictations finish almost instantly — audio is processed in \(Int(settings.liveSegmentSeconds))-second segments during recording instead of all at once at the end.")
                                    .font(.system(size: 11))
                                    .foregroundColor(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .toggleStyle(.switch)
                    }
                }

                SectionCard(title: "Language", icon: "globe", subtitle: "Speech recognition language ('Auto' detects automatically)") {
                    Picker("Recognition Language", selection: $settings.selectedLanguage) {
                        ForEach(DictationLanguage.all) { lang in
                            Text(lang.displayName).tag(lang.code)
                        }
                    }
                    .pickerStyle(.menu)
                    .labelsHidden()

                    #if !APPSTORE   // right-⌥ trigger needs Input Monitoring (not allowed in the MAS)
                    Divider().padding(.vertical, 4)

                    // Second language: its own trigger, nothing to switch in between.
                    HStack(spacing: 8) {
                        Text("Second language")
                            .font(.system(size: 12))
                        Picker("Second language", selection: $settings.secondLanguage) {
                            Text("Off").tag("")
                            ForEach(DictationLanguage.all.filter { !$0.isAuto && !$0.isSystem && $0.code != settings.selectedLanguage }) { lang in
                                Text(lang.displayName).tag(lang.code)
                            }
                        }
                        .pickerStyle(.menu)
                        .labelsHidden()
                        .frame(maxWidth: 180)
                    }
                    if !settings.secondLanguage.isEmpty {
                        HStack(spacing: 6) {
                            Image(systemName: "option")
                                .font(.system(size: 11))
                                .foregroundColor(.accentColor)
                            Text("Hold **right ⌥** to dictate in \(DictationLanguage.displayName(for: settings.secondLanguage)) — both languages stay ready, nothing to switch.")
                                .font(.system(size: 11))
                                .foregroundColor(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    #endif
                }

                translationSection

                SectionCard(title: "Microphone", icon: "mic", subtitle: "Audio input device for recording") {
                    HStack(spacing: 8) {
                        Picker("Input Device", selection: $settings.selectedInputDeviceID) {
                            Text("System Default").tag("")
                            ForEach(availableInputDevices) { device in
                                Text(device.name).tag(device.uniqueID)
                            }
                        }
                        .pickerStyle(.menu)
                        .labelsHidden()

                        Button {
                            availableInputDevices = AudioInputDevices.available()
                        } label: {
                            Image(systemName: "arrow.clockwise")
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                        .help("Refresh device list")
                    }

                    if !settings.selectedInputDeviceID.isEmpty
                        && !availableInputDevices.contains(where: { $0.uniqueID == settings.selectedInputDeviceID }) {
                        Text("Selected device is unavailable — recording will use the system default.")
                            .font(.system(size: 11))
                            .foregroundColor(.orange)
                    }
                }

                SectionCard(title: "Startup", icon: "power", subtitle: "Run MyWhisper automatically") {
                    Toggle(isOn: Binding(
                        get: { launchAtLogin.isEnabled },
                        set: { launchAtLogin.setEnabled($0) }
                    )) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Launch at login")
                                .font(.system(size: 13, weight: .medium))
                            Text("Start MyWhisper automatically when you log in")
                                .font(.system(size: 11))
                                .foregroundColor(.secondary)
                        }
                    }
                    .toggleStyle(.switch)

                    Toggle(isOn: $settings.showDockIcon) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Show icon in Dock")
                                .font(.system(size: 13, weight: .medium))
                            Text("Keep MyWhisper reachable from the Dock even when the menu-bar icon is hidden")
                                .font(.system(size: 11))
                                .foregroundColor(.secondary)
                        }
                    }
                    .toggleStyle(.switch)
                }

                SectionCard(title: "Sound", icon: "speaker.wave.2", subtitle: "Audible feedback") {
                    Toggle(isOn: $settings.playStartSound) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Play a sound on start & finish")
                                .font(.system(size: 13, weight: .medium))
                            Text("A soft cue when recording starts and when the text is ready")
                                .font(.system(size: 11))
                                .foregroundColor(.secondary)
                        }
                    }
                    .toggleStyle(.switch)

                    if settings.playStartSound {
                        HStack(spacing: 8) {
                            Text("Sound")
                                .font(.system(size: 12))
                                .foregroundColor(.secondary)
                            Picker("", selection: $settings.selectedSoundName) {
                                Section("System") {
                                    ForEach(SoundLibrary.systemSounds, id: \.self) { name in
                                        Text(name).tag(name)
                                    }
                                }
                                if !SoundLibrary.customSounds.isEmpty {
                                    Section("Custom") {
                                        ForEach(SoundLibrary.customSounds, id: \.self) { name in
                                            Text(name).tag(name)
                                        }
                                    }
                                }
                            }
                            .labelsHidden()
                            .frame(maxWidth: 180)
                            .onChange(of: settings.selectedSoundName) { newValue in
                                SoundLibrary.play(named: newValue)  // preview on pick
                            }
                            Button {
                                SoundLibrary.play(named: settings.selectedSoundName)
                            } label: {
                                Label("Play", systemImage: "play.circle")
                            }
                            .controlSize(.small)
                            Spacer()
                        }

                        Divider()

                        HStack(spacing: 8) {
                            Image(systemName: "exclamationmark.triangle.fill")
                                .foregroundColor(.orange)
                                .font(.system(size: 12))
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Error sound")
                                    .font(.system(size: 12, weight: .medium))
                                Text("Plays automatically when something fails (e.g. transcription error, dropped connection)")
                                    .font(.system(size: 11))
                                    .foregroundColor(.secondary)
                            }
                            Spacer()
                            Button {
                                SoundLibrary.playError()
                            } label: {
                                Label("Play", systemImage: "play.circle")
                            }
                            .controlSize(.small)
                        }
                    }

                    Divider()

                    Toggle(isOn: $settings.aiActionSoundEnabled) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Sound on AI hotkey actions")
                                .font(.system(size: 13, weight: .medium))
                            Text("A tap when you toggle AI processing or switch AI modes with the hotkey")
                                .font(.system(size: 11))
                                .foregroundColor(.secondary)
                        }
                    }
                    .toggleStyle(.switch)
                }

                SectionCard(title: "Setup", icon: "checklist", subtitle: "Permissions & engine") {
                    HStack {
                        Text("Re-run the first-launch checklist to verify permissions.")
                            .font(.system(size: 12))
                            .foregroundColor(.secondary)
                        Spacer()
                        Button {
                            NotificationCenter.default.post(name: .showOnboardingRequested, object: nil)
                        } label: {
                            Label("Open Setup Guide", systemImage: "sparkles")
                        }
                        .controlSize(.small)
                    }
                }

                SectionCard(title: "Application", icon: "power", subtitle: "Restart or quit MyWhisper") {
                    HStack {
                        Text("Use these if the menu-bar icon is hidden.")
                            .font(.system(size: 12))
                            .foregroundColor(.secondary)
                        Spacer()
                        Button {
                            Self.restartApp()
                        } label: {
                            Label("Restart", systemImage: "arrow.clockwise")
                        }
                        .controlSize(.small)
                        Button(role: .destructive) {
                            NSApp.terminate(nil)
                        } label: {
                            Label("Quit", systemImage: "power")
                        }
                        .controlSize(.small)
                    }
                }
            }
            .padding(16)
            .onAppear { launchAtLogin.refresh() }
        }
    }

    /// Relaunch the app: spawn a fresh instance, then terminate the current one.
    static func restartApp() {
        let url = Bundle.main.bundleURL
        let config = NSWorkspace.OpenConfiguration()
        config.createsNewApplicationInstance = true
        NSWorkspace.shared.openApplication(at: url, configuration: config) { _, _ in
            DispatchQueue.main.async { NSApp.terminate(nil) }
        }
    }

    // MARK: - Pending Uploads Section

    private var pendingUploadsSection: some View {
        SectionCard(
            title: "Pending Uploads",
            icon: "tray.and.arrow.up.fill",
            subtitle: "Cloud transcriptions waiting to be retried"
        ) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundColor(.orange)
                        .font(.system(size: 12))
                    Text("\(pendingStore.items.count) recording\(pendingStore.items.count == 1 ? "" : "s") saved after a failed upload")
                        .font(.system(size: 12))
                    Spacer()
                }

                VStack(spacing: 6) {
                    ForEach(pendingStore.items) { item in
                        pendingUploadRow(item)
                    }
                }
            }
        }
    }

    private func pendingUploadRow(_ item: PendingRecording) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "waveform.path")
                .font(.system(size: 12))
                .foregroundColor(.secondary)
                .frame(width: 20)

            VStack(alignment: .leading, spacing: 1) {
                Text(formatPendingTitle(item))
                    .font(.system(size: 12, weight: .medium))
                if let err = item.lastError {
                    Text(err)
                        .font(.system(size: 10))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                        .truncationMode(.tail)
                } else {
                    Text("Awaiting retry")
                        .font(.system(size: 10))
                        .foregroundColor(.secondary)
                }
            }

            Spacer()

            Button {
                requestRetry(item)
            } label: {
                Label("Retry", systemImage: "arrow.clockwise")
            }
            .controlSize(.small)

            Button {
                pendingStore.remove(item.id)
            } label: {
                Image(systemName: "trash")
                    .font(.system(size: 12))
                    .foregroundColor(.red.opacity(0.7))
            }
            .buttonStyle(.plain)
            .help("Discard")
        }
        .padding(8)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(Color.secondary.opacity(0.05))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(Color.secondary.opacity(0.1), lineWidth: 1)
        )
    }

    private func formatPendingTitle(_ item: PendingRecording) -> String {
        let dur = Int(item.durationSeconds.rounded())
        let durStr = String(format: "%d:%02d", dur / 60, dur % 60)
        let interval = Date().timeIntervalSince(item.createdAt)
        let ago: String
        if interval < 60 { ago = "just now" }
        else if interval < 3600 { ago = "\(Int(interval / 60))m ago" }
        else if interval < 86400 { ago = "\(Int(interval / 3600))h ago" }
        else { ago = "\(Int(interval / 86400))d ago" }
        return "\(ago) · \(durStr)"
    }

    private func requestRetry(_ item: PendingRecording) {
        // Defer to DictationManager via a NotificationCenter event so we don't
        // need to plumb a reference into SettingsView.
        NotificationCenter.default.post(
            name: .retryPendingRequested,
            object: nil,
            userInfo: ["id": item.id]
        )
    }

    // MARK: - Whisper Model Section

    @ObservedObject private var modelDownloader = ModelDownloader.shared

    @State private var isModelExpanded = false

    private var currentModelName: String {
        settings.whisperModelPath.isEmpty ? "not set" : URL(fileURLWithPath: settings.whisperModelPath).lastPathComponent
    }

    private var whisperModelSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Prominent, always-visible header so the model is easy to find and obviously tappable.
            Button {
                withAnimation(.easeInOut(duration: 0.2)) { isModelExpanded.toggle() }
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "cpu")
                        .font(.system(size: 18))
                        .foregroundColor(.accentColor)
                        .frame(width: 26)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Whisper Model")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(.primary)
                        if !settings.hasUsableWhisperModel {
                            Text("No model selected — choose one to use local Whisper")
                                .font(.system(size: 11))
                                .foregroundColor(.orange)
                        } else {
                            Text(currentModelName)
                                .font(.system(size: 11))
                                .foregroundColor(.secondary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                    }
                    Spacer()
                    Text(isModelExpanded ? "Hide" : (settings.hasUsableWhisperModel ? "Change" : "Choose"))
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(.accentColor)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(.accentColor)
                        .rotationEffect(.degrees(isModelExpanded ? 90 : 0))
                }
                .padding(12)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if isModelExpanded {
                Divider()
                VStack(alignment: .leading, spacing: 10) {
            VStack(spacing: 4) {
                ForEach(WhisperModel.all) { model in
                    whisperModelRow(model)
                }

                // Show any extra local models not in the standard list
                ForEach(availableModels.filter { local in
                    !WhisperModel.all.contains(where: { $0.fileName == URL(fileURLWithPath: local.path).lastPathComponent })
                }, id: \.path) { local in
                    let isSelected = settings.whisperModelPath == local.path
                    HStack(spacing: 10) {
                        Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                            .foregroundColor(isSelected ? .accentColor : .secondary.opacity(0.4))
                            .font(.system(size: 14))
                        VStack(alignment: .leading, spacing: 1) {
                            Text(local.name)
                                .font(.system(size: 12, weight: .medium))
                            Text(local.path)
                                .font(.system(size: 10))
                                .foregroundColor(.secondary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }
                        Spacer()
                    }
                    .padding(8)
                    .background(
                        RoundedRectangle(cornerRadius: 8)
                            .fill(isSelected ? Color.accentColor.opacity(0.08) : Color.clear)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(isSelected ? Color.accentColor.opacity(0.2) : Color.clear, lineWidth: 1)
                    )
                    .contentShape(Rectangle())
                    .onTapGesture {
                        settings.whisperModelPath = local.path
                    }
                }
            }

            if let error = modelDownloader.errorMessage {
                HStack(spacing: 4) {
                    Image(systemName: "exclamationmark.triangle")
                        .font(.system(size: 10))
                    Text(error)
                        .font(.system(size: 11))
                }
                .foregroundColor(.red)
            }

            HStack(spacing: 8) {
                Button {
                    browseForModel()
                } label: {
                    Label("Browse...", systemImage: "folder")
                }
                .controlSize(.small)
            }

            #if !APPSTORE
            Divider().padding(.vertical, 2)
            whisperBinarySection
            #endif
                }
                .padding(12)
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(Color.accentColor.opacity(settings.hasUsableWhisperModel ? 0.05 : 0.10))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(Color.accentColor.opacity(settings.hasUsableWhisperModel ? 0.22 : 0.45),
                        lineWidth: settings.hasUsableWhisperModel ? 1 : 1.5)
        )
        .onAppear {
            // Expanded by default until a model is chosen (e.g. first launch); collapsed once set.
            isModelExpanded = !settings.hasUsableWhisperModel
        }
        .onChange(of: settings.whisperModelPath) { newValue in
            if !newValue.isEmpty {
                withAnimation(.easeInOut(duration: 0.2)) { isModelExpanded = false }
            }
        }
    }

    private func whisperModelRow(_ model: WhisperModel) -> some View {
        let downloaded = modelDownloader.isModelDownloaded(model)
        let localPath = modelDownloader.modelPath(for: model).path
        // Also check if model exists at any scanned location
        let localMatch = availableModels.first(where: { URL(fileURLWithPath: $0.path).lastPathComponent == model.fileName })
        let effectivePath = localMatch?.path ?? localPath
        let isAvailable = downloaded || localMatch != nil
        let isSelected = settings.whisperModelPath == effectivePath
        let isDownloading = modelDownloader.downloadingModelId == model.id

        return HStack(spacing: 10) {
            Image(systemName: isSelected ? "checkmark.circle.fill" : (isAvailable ? "circle" : "circle.dashed"))
                .foregroundColor(isSelected ? .accentColor : (isAvailable ? .secondary.opacity(0.4) : .secondary.opacity(0.2)))
                .font(.system(size: 14))

            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 6) {
                    Text(model.name)
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(isAvailable ? .primary : .secondary)
                    Text(model.size)
                        .font(.system(size: 10))
                        .foregroundColor(.secondary)
                }
                Text(model.quality)
                    .font(.system(size: 10))
                    .foregroundColor(.secondary)
            }

            Spacer()

            if isDownloading {
                ProgressView(value: modelDownloader.downloadProgress)
                    .frame(width: 60)
                    .controlSize(.small)
            } else if !isAvailable {
                Button {
                    modelDownloader.downloadModel(model) { [self] in
                        availableModels = settings.findAvailableModels()
                    }
                } label: {
                    Image(systemName: "arrow.down.circle")
                        .font(.system(size: 14))
                }
                .buttonStyle(.plain)
                .foregroundColor(.accentColor)
                .disabled(modelDownloader.downloadingModelId != nil)
            } else if isAvailable && !isSelected {
                Image(systemName: "checkmark")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(.green.opacity(0.6))
            }
        }
        .padding(8)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(isSelected ? Color.accentColor.opacity(0.08) : Color.clear)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(isSelected ? Color.accentColor.opacity(0.2) : Color.clear, lineWidth: 1)
        )
        .contentShape(Rectangle())
        .onTapGesture {
            if isAvailable {
                settings.whisperModelPath = effectivePath
            }
        }
        .opacity(isAvailable ? 1.0 : 0.7)
    }

    @State private var whisperBinaryPathText: String = ""

    private var whisperBinarySection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("whisper-cli Binary")
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(.secondary)

            // Check all sources: user override → bundled → default path
            let resolvedPath = resolveWhisperBinaryPath()
            let binaryExists = FileManager.default.fileExists(atPath: resolvedPath)

            StatusPill(
                text: binaryExists ? "Found" : "Not found",
                icon: binaryExists ? "checkmark.circle.fill" : "xmark.circle.fill",
                isGood: binaryExists
            )

            if binaryExists {
                let isBundled = resolvedPath.contains(".app/Contents/Resources")
                Text(isBundled ? "Bundled with app" : resolvedPath)
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            } else {
                HStack(spacing: 4) {
                    Image(systemName: "info.circle")
                        .font(.system(size: 10))
                    Text("whisper-cli binary not found. Build whisper.cpp or reinstall the app.")
                        .font(.system(size: 11))
                }
                .foregroundColor(.orange)
            }
        }
    }

    private func resolveWhisperBinaryPath() -> String {
        // Check user override
        if let stored = UserDefaults.standard.string(forKey: "whisperBinaryPath"),
           FileManager.default.fileExists(atPath: stored) {
            return stored
        }
        // Check bundled binary
        if let bundled = Bundle.main.path(forResource: "whisper-cli", ofType: nil),
           FileManager.default.fileExists(atPath: bundled) {
            return bundled
        }
        // Default path
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        return "\(home)/Downloads/whisper.cpp/build/bin/whisper-cli"
    }

    private func browseForModel() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [UTType(filenameExtension: "bin")!]
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.message = "Select a Whisper .bin model file"

        #if APPSTORE
        // Sandbox: access to a picked file lasts only for this launch, so copy the model into
        // our own models folder and use that copy.
        if panel.runModal() == .OK, let url = panel.url {
            let dest = ModelDownloader.shared.modelsDirectory.appendingPathComponent(url.lastPathComponent)
            DispatchQueue.global(qos: .userInitiated).async {
                let fm = FileManager.default
                try? fm.createDirectory(at: dest.deletingLastPathComponent(), withIntermediateDirectories: true)
                if !fm.fileExists(atPath: dest.path) { try? fm.copyItem(at: url, to: dest) }
                DispatchQueue.main.async {
                    guard fm.fileExists(atPath: dest.path) else { return }
                    settings.whisperModelPath = dest.path
                    availableModels = settings.findAvailableModels()
                }
            }
        }
        #else
        if panel.runModal() == .OK, let url = panel.url {
            settings.whisperModelPath = url.path
            availableModels = settings.findAvailableModels()
            if !availableModels.contains(where: { $0.path == url.path }) {
                availableModels.append((name: url.deletingPathExtension().lastPathComponent, path: url.path))
            }
        }
        #endif
    }

    // MARK: - AI Processing Tab

    @State private var isEditingPreset = false
    @State private var editingPresetName = ""
    @State private var editingPresetPrompt = ""
    @State private var editingPresetId: UUID?
    @State private var showAPIKey = false
    @State private var openAIConsentGranted = OpenAIConsent.isGranted

    // OpenAI key validation ("Test key" button)
    enum KeyTestState: Equatable {
        case idle
        case testing
        case success
        case failure(String)
    }
    @State private var keyTestState: KeyTestState = .idle

    private var aiProcessingTab: some View {
        ScrollView {
            VStack(spacing: 12) {
                // Enable toggle
                SectionCard(title: "AI Post-Processing", icon: "brain", subtitle: "Process transcriptions with an AI model") {
                    Toggle(isOn: $settings.aiProcessingEnabled) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Enable AI processing")
                                .font(.system(size: 13, weight: .medium))
                            Text("Clean up, translate, or restyle transcribed text")
                                .font(.system(size: 11))
                                .foregroundColor(.secondary)
                        }
                    }
                    .toggleStyle(.switch)

                    Divider().padding(.vertical, 2)
                    Toggle(isOn: Binding(
                        get: { openAIConsentGranted },
                        set: { newValue in
                            OpenAIConsent.isGranted = newValue
                            openAIConsentGranted = newValue
                        }
                    )) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Allow sending data to OpenAI")
                                .font(.system(size: 13, weight: .medium))
                            Text("Needed for AI Processing and the Cloud engine: audio (Cloud) or transcribed text (AI) is sent to OpenAI with your API key. Local engines never send anything.")
                                .font(.system(size: 11))
                                .foregroundColor(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .toggleStyle(.switch)
                    .onAppear { openAIConsentGranted = OpenAIConsent.isGranted }
                }

                // Custom Dictionary (works with and without AI)
                SectionCard(title: "Custom Dictionary", icon: "character.book.closed", subtitle: "Correct frequently misrecognized words") {
                    Toggle(isOn: $settings.customDictionaryEnabled) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Enable dictionary")
                                .font(.system(size: 13, weight: .medium))
                            Text(settings.aiProcessingEnabled || settings.engine == .cloud
                                ? "Terms guide AI/Cloud Whisper for accurate recognition"
                                : "Simple find-and-replace on transcribed text")
                                .font(.system(size: 11))
                                .foregroundColor(.secondary)
                        }
                    }
                    .toggleStyle(.switch)

                    if settings.customDictionaryEnabled {
                        // Vocabulary Terms (smart single-word mode)
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Vocabulary Terms")
                                .font(.system(size: 12, weight: .semibold))
                            Text("Add correct spellings of technical terms, names, etc. The AI and Cloud Whisper will recognize them automatically.")
                                .font(.system(size: 10))
                                .foregroundColor(.secondary)

                            if settings.vocabularyTerms.isEmpty {
                                Text("No terms yet. Add words like Dokploy, Kubernetes, nginx...")
                                    .font(.system(size: 11))
                                    .foregroundColor(.secondary)
                                    .padding(.vertical, 4)
                            } else {
                                VStack(spacing: 4) {
                                    ForEach(Array(settings.vocabularyTerms.enumerated()), id: \.offset) { index, _ in
                                        HStack(spacing: 8) {
                                            TextField("e.g. Dokploy, Kubernetes", text: $settings.vocabularyTerms[index])
                                                .textFieldStyle(.roundedBorder)
                                                .font(.system(size: 12))
                                            Button {
                                                settings.vocabularyTerms.remove(at: index)
                                            } label: {
                                                Image(systemName: "minus.circle.fill")
                                                    .foregroundColor(.red.opacity(0.7))
                                            }
                                            .buttonStyle(.plain)
                                        }
                                    }
                                }
                            }

                            Button {
                                settings.vocabularyTerms.append("")
                            } label: {
                                Label("Add Term", systemImage: "plus")
                            }
                            .controlSize(.small)
                        }

                        Divider().padding(.vertical, 4)

                        // Legacy wrong→correct replacements (collapsible)
                        DisclosureGroup("Manual Replacements (wrong → correct)") {
                            Text("For non-AI mode: manually map misrecognized words to correct ones.")
                                .font(.system(size: 10))
                                .foregroundColor(.secondary)
                                .padding(.top, 2)

                            if settings.customDictionary.isEmpty {
                                Text("No entries yet.")
                                    .font(.system(size: 11))
                                    .foregroundColor(.secondary)
                                    .padding(.vertical, 4)
                            } else {
                                VStack(spacing: 6) {
                                    HStack(spacing: 8) {
                                        Text("Wrong")
                                            .font(.system(size: 10, weight: .semibold))
                                            .foregroundColor(.secondary)
                                            .frame(maxWidth: .infinity, alignment: .leading)
                                        Text("Correct")
                                            .font(.system(size: 10, weight: .semibold))
                                            .foregroundColor(.secondary)
                                            .frame(maxWidth: .infinity, alignment: .leading)
                                        Color.clear.frame(width: 24)
                                    }

                                    ForEach(Array(settings.customDictionary.enumerated()), id: \.element.id) { index, _ in
                                        HStack(spacing: 8) {
                                            TextField("wrong word", text: $settings.customDictionary[index].wrong)
                                                .textFieldStyle(.roundedBorder)
                                                .font(.system(size: 12))
                                            TextField("correct word", text: $settings.customDictionary[index].correct)
                                                .textFieldStyle(.roundedBorder)
                                                .font(.system(size: 12))
                                            Button {
                                                settings.customDictionary.remove(at: index)
                                            } label: {
                                                Image(systemName: "minus.circle.fill")
                                                    .foregroundColor(.red.opacity(0.7))
                                            }
                                            .buttonStyle(.plain)
                                        }
                                    }
                                }
                            }

                            Button {
                                settings.customDictionary.append(DictionaryEntry(wrong: "", correct: ""))
                            } label: {
                                Label("Add Entry", systemImage: "plus")
                            }
                            .controlSize(.small)
                        }
                        .font(.system(size: 12, weight: .medium))
                    }
                }

                if settings.aiProcessingEnabled {
                    // API Key
                    SectionCard(title: "OpenAI API Key", icon: "key.fill") {
                        HStack(spacing: 8) {
                            ZStack {
                                if showAPIKey {
                                    TextField("sk-...", text: $settings.openAIKey)
                                        .textFieldStyle(.roundedBorder)
                                        .font(.system(size: 12, design: .monospaced))
                                } else {
                                    SecureField("sk-...", text: $settings.openAIKey)
                                        .textFieldStyle(.roundedBorder)
                                        .font(.system(size: 12, design: .monospaced))
                                }
                            }
                            Button {
                                showAPIKey.toggle()
                            } label: {
                                Image(systemName: showAPIKey ? "eye.slash" : "eye")
                                    .font(.system(size: 12))
                            }
                            .controlSize(.small)

                            Button {
                                testOpenAIKey()
                            } label: {
                                if keyTestState == .testing {
                                    HStack(spacing: 4) {
                                        ProgressView().controlSize(.mini)
                                        Text("Testing…")
                                    }
                                } else {
                                    Text("Test key")
                                }
                            }
                            .controlSize(.small)
                            .disabled(settings.openAIKey.isEmpty || keyTestState == .testing)
                        }

                        keyTestStatusView

                        if settings.openAIKey.isEmpty {
                            HStack(spacing: 4) {
                                Image(systemName: "arrow.right.circle")
                                    .font(.system(size: 10))
                                Text("Get your API key at platform.openai.com/api-keys")
                                    .font(.system(size: 11))
                            }
                            .foregroundColor(.orange)
                        } else {
                            StatusPill(text: "API key configured", icon: "checkmark.circle.fill", isGood: true)
                        }
                    }
                    .onChange(of: settings.openAIKey) { _ in
                        // Stale result once the key is edited.
                        keyTestState = .idle
                    }

                    // Model
                    SectionCard(title: "Model", icon: "cpu", subtitle: "Choose the AI model for processing") {
                        Picker("Model", selection: $settings.openAIModel) {
                            ForEach(SettingsManager.availableModels, id: \.self) { model in
                                Text(model).tag(model)
                            }
                        }
                        .labelsHidden()

                        HStack(spacing: 12) {
                            modelHint(name: "gpt-4o-mini", desc: "Fast & cheap (default)")
                            modelHint(name: "gpt-5.4-mini", desc: "Fast, GPT-5 gen")
                            modelHint(name: "gpt-5.5", desc: "Most capable")
                        }
                    }

                    // Modes
                    SectionCard(title: "AI Mode", icon: "text.badge.star", subtitle: "How the AI reshapes your dictation before it's \(pastedWord)") {
                        // Friendly explainer of the post-processing flow.
                        HStack(alignment: .top, spacing: 6) {
                            Image(systemName: "info.circle")
                                .font(.system(size: 11))
                                .foregroundColor(.accentColor)
                                .padding(.top, 1)
                            Text("You speak → we transcribe → the selected mode rewrites the text → it gets \(pastedWord). Pick a mode below; only one is active at a time.")
                                .font(.system(size: 11))
                                .foregroundColor(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(.bottom, 2)

                        modeList

                        HStack(spacing: 8) {
                            Button {
                                editingPresetId = nil
                                editingPresetName = ""
                                editingPresetPrompt = ""
                                isEditingPreset = true
                            } label: {
                                Label("New mode", systemImage: "plus")
                            }
                            .controlSize(.small)

                            Spacer()

                            Button {
                                settings.aiPresets = AIPromptPreset.builtIn
                                settings.selectedPresetId = nil
                                settings.aiSystemPrompt = AIPromptPreset.builtIn[0].prompt
                            } label: {
                                Label("Reset to defaults", systemImage: "arrow.counterclockwise")
                            }
                            .controlSize(.small)
                            .help("Restore the six built-in modes and remove custom ones")
                        }
                    }

                    // System Prompt (advanced)
                    SectionCard(title: "System Prompt", icon: "text.bubble", subtitle: "Advanced: the exact instructions sent to the AI") {
                        HStack(alignment: .top, spacing: 6) {
                            Image(systemName: "lightbulb")
                                .font(.system(size: 11))
                                .foregroundColor(.secondary)
                                .padding(.top, 1)
                            Text(promptDetachedFromPreset
                                ? "These instructions are no longer tied to a saved mode. Pick a mode above to switch back, or save these as a New mode."
                                : "This is the active mode's instructions. Editing it here detaches the text from the mode (it becomes a one-off custom prompt).")
                                .font(.system(size: 11))
                                .foregroundColor(promptDetachedFromPreset ? .orange : .secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }

                        TextEditor(text: $settings.aiSystemPrompt)
                            .font(.system(size: 12, design: .monospaced))
                            .frame(minHeight: 80, maxHeight: 150)
                            .padding(4)
                            .background(
                                RoundedRectangle(cornerRadius: 8)
                                    .fill(Color(NSColor.textBackgroundColor))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 8)
                                    .stroke(Color.secondary.opacity(0.2), lineWidth: 1)
                            )
                            .onChange(of: settings.aiSystemPrompt) { newValue in
                                if let id = settings.selectedPresetId,
                                   let preset = settings.aiPresets.first(where: { $0.id == id }),
                                   preset.prompt != newValue {
                                    settings.selectedPresetId = nil
                                }
                            }
                    }
                }
            }
            .padding(16)
        }
        .sheet(isPresented: $isEditingPreset) {
            presetEditorSheet
        }
    }

    @ViewBuilder
    private var keyTestStatusView: some View {
        switch keyTestState {
        case .idle, .testing:
            EmptyView()
        case .success:
            StatusPill(text: "Key is valid", icon: "checkmark.circle.fill", isGood: true)
        case .failure(let message):
            HStack(spacing: 4) {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 10))
                Text(message)
                    .font(.system(size: 11))
                    .lineLimit(2)
            }
            .foregroundColor(.red)
        }
    }

    private func testOpenAIKey() {
        let key = settings.openAIKey
        keyTestState = .testing
        OpenAIService.shared.validateKey(key) { result in
            DispatchQueue.main.async {
                switch result {
                case .success:
                    keyTestState = .success
                case .failure(let error):
                    keyTestState = .failure(error.localizedDescription)
                }
            }
        }
    }

    private func modelHint(name: String, desc: String) -> some View {
        HStack(spacing: 4) {
            Circle()
                .fill(settings.openAIModel == name ? Color.accentColor : Color.secondary.opacity(0.3))
                .frame(width: 6, height: 6)
            Text("\(name) — \(desc)")
                .font(.system(size: 11))
                .foregroundColor(.secondary)
        }
    }

    // MARK: - Mode List

    /// True when the system prompt no longer matches any saved mode (a detached one-off prompt).
    private var promptDetachedFromPreset: Bool {
        guard let id = settings.selectedPresetId,
              let preset = settings.aiPresets.first(where: { $0.id == id }) else { return true }
        return preset.prompt != settings.aiSystemPrompt
    }

    private var modeList: some View {
        VStack(spacing: 6) {
            ForEach(settings.aiPresets) { preset in
                modeRow(preset)
            }
        }
    }

    private func modeRow(_ preset: AIPromptPreset) -> some View {
        let isSelected = settings.selectedPresetId == preset.id && !promptDetachedFromPreset
        return HStack(spacing: 10) {
            Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                .foregroundColor(isSelected ? .accentColor : .secondary.opacity(0.4))
                .font(.system(size: 14))

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(preset.name)
                        .font(.system(size: 12, weight: isSelected ? .semibold : .medium))
                        .lineLimit(1)
                    if !preset.isBuiltIn {
                        Text("Custom")
                            .font(.system(size: 9, weight: .medium))
                            .foregroundColor(.secondary)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(
                                Capsule().fill(Color.secondary.opacity(0.12))
                            )
                    }
                }
                Text(preset.humanDescription)
                    .font(.system(size: 10))
                    .foregroundColor(.secondary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)

            // Explicit Edit affordance.
            Button {
                editingPresetId = preset.id
                editingPresetName = preset.name
                editingPresetPrompt = preset.prompt
                isEditingPreset = true
            } label: {
                Image(systemName: "pencil")
                    .font(.system(size: 11))
                    .foregroundColor(.secondary)
                    .frame(width: 22, height: 22)
            }
            .buttonStyle(.plain)
            .help("Edit or rename this mode")

            // Delete (custom modes only — built-ins are protected).
            if !preset.isBuiltIn {
                Button {
                    settings.aiPresets.removeAll { $0.id == preset.id }
                    if settings.selectedPresetId == preset.id {
                        settings.selectedPresetId = nil
                        settings.aiSystemPrompt = AIPromptPreset.builtIn[0].prompt
                    }
                } label: {
                    Image(systemName: "trash")
                        .font(.system(size: 11))
                        .foregroundColor(.red.opacity(0.7))
                        .frame(width: 22, height: 22)
                }
                .buttonStyle(.plain)
                .help("Delete this custom mode")
            }
        }
        .padding(10)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(isSelected ? Color.accentColor.opacity(0.1) : Color.secondary.opacity(0.04))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 8)
                .stroke(isSelected ? Color.accentColor.opacity(0.4) : Color.secondary.opacity(0.1), lineWidth: 1)
        )
        .contentShape(Rectangle())
        .onTapGesture {
            withAnimation(.easeInOut(duration: 0.15)) {
                settings.selectedPresetId = preset.id
                settings.aiSystemPrompt = preset.prompt
            }
        }
    }

    // MARK: - Preset Editor Sheet

    private var presetEditorSheet: some View {
        VStack(spacing: 16) {
            HStack {
                Image(systemName: editingPresetId != nil ? "pencil.circle.fill" : "plus.circle.fill")
                    .font(.system(size: 20))
                    .foregroundColor(.accentColor)
                Text(editingPresetId != nil ? "Edit Preset" : "New Preset")
                    .font(.title3)
                    .fontWeight(.semibold)
                Spacer()
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("Name")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(.secondary)
                TextField("e.g. Casual Chat", text: $editingPresetName)
                    .textFieldStyle(.roundedBorder)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("System Prompt")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundColor(.secondary)
                TextEditor(text: $editingPresetPrompt)
                    .font(.system(size: 12, design: .monospaced))
                    .frame(minHeight: 120)
                    .padding(4)
                    .background(
                        RoundedRectangle(cornerRadius: 8)
                            .fill(Color(NSColor.textBackgroundColor))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(Color.secondary.opacity(0.2), lineWidth: 1)
                    )
            }

            HStack {
                Button("Cancel") {
                    isEditingPreset = false
                }
                .keyboardShortcut(.cancelAction)
                Spacer()
                Button("Save") {
                    if let existingId = editingPresetId {
                        if let index = settings.aiPresets.firstIndex(where: { $0.id == existingId }) {
                            settings.aiPresets[index] = AIPromptPreset(name: editingPresetName, prompt: editingPresetPrompt)
                            if settings.selectedPresetId == existingId {
                                settings.selectedPresetId = settings.aiPresets[index].id
                                settings.aiSystemPrompt = editingPresetPrompt
                            }
                        }
                    } else {
                        let newPreset = AIPromptPreset(name: editingPresetName, prompt: editingPresetPrompt)
                        settings.aiPresets.append(newPreset)
                    }
                    isEditingPreset = false
                }
                .keyboardShortcut(.defaultAction)
                .disabled(editingPresetName.isEmpty || editingPresetPrompt.isEmpty)
            }
        }
        .padding(24)
        .frame(width: 500, height: 400)
    }

    // MARK: - Hotkey Tab

    @State private var isRecordingHotkey = false
    @State private var isRecordingAIHotkey = false
    @State private var isRecordingCycleHotkey = false
    @State private var isRecordingCancelHotkey = false

    private var hotkeyTab: some View {
        ScrollView {
            VStack(spacing: 12) {
                SectionCard(title: "Recording Hotkey", icon: "command", subtitle: "Trigger recording from any app") {
                    Toggle(isOn: $settings.useCustomHotkey) {
                        Text("Enable custom hotkey")
                            .font(.system(size: 13, weight: .medium))
                    }
                    .toggleStyle(.switch)

                    if settings.useCustomHotkey {
                        HStack(spacing: 10) {
                            Text("Current:")
                                .font(.system(size: 12))
                                .foregroundColor(.secondary)
                            if isRecordingHotkey {
                                HStack(spacing: 4) {
                                    ProgressView()
                                        .controlSize(.mini)
                                    Text("Press a key combination...")
                                        .font(.system(size: 12, design: .monospaced))
                                }
                                .foregroundColor(.orange)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(
                                    RoundedRectangle(cornerRadius: 8)
                                        .stroke(Color.orange.opacity(0.5), lineWidth: 1)
                                        .background(RoundedRectangle(cornerRadius: 8).fill(Color.orange.opacity(0.05)))
                                )
                            } else {
                                Text(settings.customHotkeyDisplayString)
                                    .font(.system(size: 13, weight: .medium, design: .monospaced))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(
                                        RoundedRectangle(cornerRadius: 8)
                                            .fill(Color.accentColor.opacity(0.1))
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 8)
                                            .stroke(Color.accentColor.opacity(0.2), lineWidth: 1)
                                    )
                            }
                            Button(isRecordingHotkey ? "Cancel" : "Change...") {
                                isRecordingHotkey.toggle()
                            }
                            .controlSize(.small)
                        }

                        Text("Use any key with at least one modifier (⌃ ⌥ ⇧ ⌘)")
                            .font(.system(size: 11))
                            .foregroundColor(.secondary)

                        Divider().padding(.vertical, 4)

                        Toggle(isOn: $settings.pushToTalkEnabled) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Push-to-talk")
                                    .font(.system(size: 12))
                                Text("Hold the hotkey to dictate, release to \(isAppStoreBuild ? "copy" : "paste"). A quick tap still starts a hands-free session — tap again to finish.")
                                    .font(.system(size: 11))
                                    .foregroundColor(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .toggleStyle(.switch)
                        .controlSize(.small)
                    }
                }
                .background(
                    HotkeyRecorderView(
                        isRecording: $isRecordingHotkey,
                        onHotkeyRecorded: { keyCode, modifiers in
                            settings.customHotkeyKeyCode = keyCode
                            settings.customHotkeyModifiers = modifiers
                            isRecordingHotkey = false
                        }
                    )
                    .frame(width: 0, height: 0)
                )

                #if !APPSTORE   // needs Input Monitoring — not allowed in the Mac App Store
                SectionCard(title: "Double-tap Fn", icon: "fn", subtitle: "Experimental alternative trigger") {
                    Toggle(isOn: $settings.useDoubleTapFn) {
                        Text("Double-tap Fn to toggle recording")
                            .font(.system(size: 13, weight: .medium))
                    }
                    .toggleStyle(.switch)

                    if settings.useDoubleTapFn {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text("Speed:")
                                    .font(.system(size: 12))
                                    .foregroundColor(.secondary)
                                Slider(value: $settings.hotkeyDoubleTapInterval, in: 0.2...0.8, step: 0.05)
                                    .frame(maxWidth: 180)
                                Text("\(String(format: "%.2f", settings.hotkeyDoubleTapInterval))s")
                                    .font(.system(size: 12, design: .monospaced))
                                    .foregroundColor(.secondary)
                                    .frame(width: 44)
                            }

                            HStack(spacing: 4) {
                                Image(systemName: "info.circle")
                                    .font(.system(size: 10))
                                Text("Set Fn key to \"Do Nothing\" in System Settings > Keyboard")
                                    .font(.system(size: 11))
                            }
                            .foregroundColor(.secondary)
                        }
                    }
                }
                #endif

                SectionCard(title: "Toggle AI Processing", icon: "brain", subtitle: "Turn AI post-processing on or off from any app") {
                    Toggle(isOn: $settings.useAIToggleHotkey) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Enable AI on/off hotkey")
                                .font(.system(size: 13, weight: .medium))
                            Text("Flip AI post-processing without opening the menu")
                                .font(.system(size: 11))
                                .foregroundColor(.secondary)
                        }
                    }
                    .toggleStyle(.switch)

                    if settings.useAIToggleHotkey {
                        HStack(spacing: 10) {
                            Text("Current:")
                                .font(.system(size: 12))
                                .foregroundColor(.secondary)
                            if isRecordingAIHotkey {
                                HStack(spacing: 4) {
                                    ProgressView()
                                        .controlSize(.mini)
                                    Text("Press a key combination...")
                                        .font(.system(size: 12, design: .monospaced))
                                }
                                .foregroundColor(.orange)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(
                                    RoundedRectangle(cornerRadius: 8)
                                        .stroke(Color.orange.opacity(0.5), lineWidth: 1)
                                        .background(RoundedRectangle(cornerRadius: 8).fill(Color.orange.opacity(0.05)))
                                )
                            } else {
                                Text(settings.aiToggleHotkeyDisplayString)
                                    .font(.system(size: 13, weight: .medium, design: .monospaced))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(
                                        RoundedRectangle(cornerRadius: 8)
                                            .fill(Color.purple.opacity(0.1))
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 8)
                                            .stroke(Color.purple.opacity(0.2), lineWidth: 1)
                                    )
                            }
                            Button(isRecordingAIHotkey ? "Cancel" : "Change...") {
                                isRecordingAIHotkey.toggle()
                            }
                            .controlSize(.small)
                        }
                    }
                }
                .background(
                    HotkeyRecorderView(
                        isRecording: $isRecordingAIHotkey,
                        onHotkeyRecorded: { keyCode, modifiers in
                            settings.aiToggleHotkeyKeyCode = keyCode
                            settings.aiToggleHotkeyModifiers = modifiers
                            isRecordingAIHotkey = false
                        }
                    )
                    .frame(width: 0, height: 0)
                )

                SectionCard(title: "Cycle AI Mode", icon: "arrow.triangle.2.circlepath", subtitle: "Switch to the next AI mode from any app") {
                    Toggle(isOn: $settings.useCycleModeHotkey) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Enable cycle-mode hotkey")
                                .font(.system(size: 13, weight: .medium))
                            Text("Step through your AI modes (Clean Up, Translate, …) in order")
                                .font(.system(size: 11))
                                .foregroundColor(.secondary)
                        }
                    }
                    .toggleStyle(.switch)

                    if settings.useCycleModeHotkey {
                        HStack(spacing: 10) {
                            Text("Current:")
                                .font(.system(size: 12))
                                .foregroundColor(.secondary)
                            if isRecordingCycleHotkey {
                                HStack(spacing: 4) {
                                    ProgressView()
                                        .controlSize(.mini)
                                    Text("Press a key combination...")
                                        .font(.system(size: 12, design: .monospaced))
                                }
                                .foregroundColor(.orange)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(
                                    RoundedRectangle(cornerRadius: 8)
                                        .stroke(Color.orange.opacity(0.5), lineWidth: 1)
                                        .background(RoundedRectangle(cornerRadius: 8).fill(Color.orange.opacity(0.05)))
                                )
                            } else {
                                Text(settings.cycleModeHotkeyDisplayString)
                                    .font(.system(size: 13, weight: .medium, design: .monospaced))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(
                                        RoundedRectangle(cornerRadius: 8)
                                            .fill(Color.purple.opacity(0.1))
                                    )
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 8)
                                            .stroke(Color.purple.opacity(0.2), lineWidth: 1)
                                    )
                            }
                            Button(isRecordingCycleHotkey ? "Cancel" : "Change...") {
                                isRecordingCycleHotkey.toggle()
                            }
                            .controlSize(.small)
                        }
                    }
                }
                .background(
                    HotkeyRecorderView(
                        isRecording: $isRecordingCycleHotkey,
                        onHotkeyRecorded: { keyCode, modifiers in
                            settings.cycleModeHotkeyKeyCode = keyCode
                            settings.cycleModeHotkeyModifiers = modifiers
                            isRecordingCycleHotkey = false
                        }
                    )
                    .frame(width: 0, height: 0)
                )

                SectionCard(title: "Cancel Hotkey", icon: "xmark.circle", subtitle: "Abort recording or transcription") {
                    HStack(spacing: 10) {
                        Text("Current:")
                            .font(.system(size: 12))
                            .foregroundColor(.secondary)
                        if isRecordingCancelHotkey {
                            HStack(spacing: 4) {
                                ProgressView()
                                    .controlSize(.mini)
                                Text("Press any key...")
                                    .font(.system(size: 12, design: .monospaced))
                            }
                            .foregroundColor(.orange)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(
                                RoundedRectangle(cornerRadius: 8)
                                    .stroke(Color.orange.opacity(0.5), lineWidth: 1)
                                    .background(RoundedRectangle(cornerRadius: 8).fill(Color.orange.opacity(0.05)))
                            )
                        } else {
                            Text(settings.cancelHotkeyDisplayString)
                                .font(.system(size: 13, weight: .medium, design: .monospaced))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(
                                    RoundedRectangle(cornerRadius: 8)
                                        .fill(Color.red.opacity(0.1))
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8)
                                        .stroke(Color.red.opacity(0.2), lineWidth: 1)
                                )
                        }
                        Button(isRecordingCancelHotkey ? "Cancel" : "Change...") {
                            isRecordingCancelHotkey.toggle()
                        }
                        .controlSize(.small)
                    }

                    Text("Press this key during recording or transcription to cancel and discard")
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                }
                .background(
                    CancelHotkeyRecorderView(
                        isRecording: $isRecordingCancelHotkey,
                        onKeyRecorded: { keyCode in
                            settings.cancelHotkeyKeyCode = keyCode
                            isRecordingCancelHotkey = false
                        }
                    )
                    .frame(width: 0, height: 0)
                )

                SectionCard(title: "Menu Bar", icon: "menubar.rectangle") {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Click the mic icon in the menu bar to start/stop recording.")
                            .font(.system(size: 12))
                            .foregroundColor(.secondary)
                        HStack(spacing: 4) {
                            Image(systemName: "command")
                                .font(.system(size: 10))
                            Text("R when menu is open")
                                .font(.system(size: 12))
                        }
                        .foregroundColor(.secondary)
                    }
                }

                SectionCard(title: "Permissions", icon: "lock.shield", subtitle: "Required for the app to work") {
                    let accessibilityGranted = SystemPermission.isGranted

                    VStack(alignment: .leading, spacing: 8) {
                        // Microphone
                        HStack(spacing: 8) {
                            Image(systemName: "mic.fill")
                                .font(.system(size: 12))
                                .frame(width: 20)
                            Text("Microphone — required for recording")
                                .font(.system(size: 12))
                            Spacer()
                            Text("Prompted on first use")
                                .font(.system(size: 10))
                                .foregroundColor(.secondary)
                        }

                        #if !APPSTORE
                        Divider()

                        // Accessibility
                        HStack(spacing: 8) {
                            Image(systemName: accessibilityGranted ? "checkmark.shield.fill" : "xmark.shield.fill")
                                .font(.system(size: 12))
                                .foregroundColor(accessibilityGranted ? .green : .red)
                                .frame(width: 20)
                            Text("\(SystemPermission.name) — \(SystemPermission.purpose.lowercased())")
                                .font(.system(size: 12))
                            Spacer()
                            StatusPill(
                                text: accessibilityGranted ? "Granted" : "Not Granted",
                                icon: accessibilityGranted ? "checkmark.circle.fill" : "xmark.circle.fill",
                                isGood: accessibilityGranted
                            )
                        }

                        if !accessibilityGranted {
                            #if APPSTORE
                            Text(SystemPermission.withoutIt)
                                .font(.system(size: 11))
                                .foregroundColor(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                            #else
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Without Accessibility:")
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundColor(.orange)
                                Text("  - Global hotkeys won't work")
                                    .font(.system(size: 11))
                                    .foregroundColor(.secondary)
                                Text("  - Auto-paste won't work (use Cmd+V manually)")
                                    .font(.system(size: 11))
                                    .foregroundColor(.secondary)
                                Text("  - Recording via menu button still works")
                                    .font(.system(size: 11))
                                    .foregroundColor(.green)
                            }

                            VStack(alignment: .leading, spacing: 3) {
                                Text("How to fix:")
                                    .font(.system(size: 11, weight: .medium))
                                Text("1. System Settings > Privacy & Security > Accessibility")
                                    .font(.system(size: 11))
                                Text("2. Remove old 'MyWhisper' entry if present (−)")
                                    .font(.system(size: 11))
                                Text("3. Add MyWhisper from /Applications (+)")
                                    .font(.system(size: 11))
                                Text("4. Restart the app")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundColor(.orange)
                            }
                            .foregroundColor(.secondary)

                            #endif

                            HStack(spacing: 8) {
                                Button {
                                    TextPaster.requestAccessibilityPermission()
                                } label: {
                                    Label("Request Permission", systemImage: "lock.open")
                                }
                                .controlSize(.small)

                                Button {
                                    NSWorkspace.shared.open(SystemPermission.settingsURL)
                                } label: {
                                    Label("Open System Settings", systemImage: "gear")
                                }
                                .controlSize(.small)
                            }
                        }
                        #endif
                    }
                }
            }
            .padding(16)
        }
    }

    // MARK: - About Tab

    private var appVersion: String {
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—"
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "—"
        return "Version \(version) (\(build))"
    }

    private var aboutTab: some View {
        ScrollView {
            VStack(spacing: 12) {
                // Hero banner — switches with the system light/dark appearance and links to the
                // product site. (Asset "Banner" provides both luminosity variants.)
                Link(destination: URL(string: "https://mywhisper.cloud/")!) {
                    Image("Banner")
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(maxWidth: .infinity)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12)
                                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
                .help("Visit mywhisper.cloud")

                SectionCard(title: "MyWhisper", icon: "mic.fill", subtitle: appVersion) {
                    Text(!isAppStoreBuild
                         ? "Local-first menu bar dictation. Record speech with a global hotkey, transcribe it on-device with Whisper (or Apple Speech / Cloud), optionally refine it with AI, and paste it into the focused field."
                         : "Local-first menu bar dictation. Record speech with a global hotkey, transcribe it on-device with Whisper (or Apple Speech / Cloud), optionally refine it with AI, and get the text on your clipboard — press ⌘V anywhere.")
                        .font(.system(size: 12))
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                SectionCard(title: "Resources", icon: "link", subtitle: "Help & background") {
                    VStack(alignment: .leading, spacing: 8) {
                        Button {
                            NotificationCenter.default.post(name: .showOnboardingRequested, object: nil)
                        } label: {
                            Label("Open Setup Guide", systemImage: "sparkles")
                        }
                        .controlSize(.small)

                        Link(destination: URL(string: "https://github.com/ggerganov/whisper.cpp")!) {
                            Label("whisper.cpp on GitHub", systemImage: "arrow.up.right.square")
                        }
                        .font(.system(size: 12))

                        Link(destination: URL(string: "https://platform.openai.com/api-keys")!) {
                            Label("OpenAI API keys", systemImage: "arrow.up.right.square")
                        }
                        .font(.system(size: 12))
                    }
                }

                SectionCard(title: "Acknowledgements", icon: "heart", subtitle: "Open-source software used by MyWhisper") {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(Acknowledgements.items, id: \.name) { item in
                            VStack(alignment: .leading, spacing: 1) {
                                Text(item.name).font(.system(size: 12, weight: .medium))
                                Text("\(item.license) — \(item.copyright)")
                                    .font(.system(size: 11))
                                    .foregroundColor(.secondary)
                            }
                        }
                        DisclosureGroup("MIT License text") {
                            Text(Acknowledgements.mitText)
                                .font(.system(size: 10, design: .monospaced))
                                .foregroundColor(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                                .textSelection(.enabled)
                        }
                        .font(.system(size: 11))
                    }
                }
            }
            .padding(16)
        }
    }
}

// MARK: - Hotkey Recorder

struct HotkeyRecorderView: NSViewRepresentable {
    @Binding var isRecording: Bool
    var onHotkeyRecorded: (UInt16, NSEvent.ModifierFlags) -> Void

    func makeNSView(context: Context) -> HotkeyRecorderNSView {
        let view = HotkeyRecorderNSView()
        view.onHotkeyRecorded = onHotkeyRecorded
        return view
    }

    func updateNSView(_ nsView: HotkeyRecorderNSView, context: Context) {
        nsView.isRecordingHotkey = isRecording
        nsView.onHotkeyRecorded = onHotkeyRecorded
        if isRecording {
            nsView.startMonitoring()
        } else {
            nsView.stopMonitoring()
        }
    }
}

class HotkeyRecorderNSView: NSView {
    var isRecordingHotkey = false
    var onHotkeyRecorded: ((UInt16, NSEvent.ModifierFlags) -> Void)?
    private var monitor: Any?

    func startMonitoring() {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self = self, self.isRecordingHotkey else { return event }

            let mods = event.modifierFlags.intersection([.control, .option, .shift, .command])
            guard !mods.isEmpty else { return event }
            guard event.keyCode != 56 && event.keyCode != 58 && event.keyCode != 59 && event.keyCode != 55 else {
                return event
            }

            self.onHotkeyRecorded?(event.keyCode, mods)
            return nil
        }
    }

    func stopMonitoring() {
        if let monitor = monitor {
            NSEvent.removeMonitor(monitor)
            self.monitor = nil
        }
    }

    deinit {
        stopMonitoring()
    }
}

// MARK: - Cancel Hotkey Recorder (single key, no modifiers required)

struct CancelHotkeyRecorderView: NSViewRepresentable {
    @Binding var isRecording: Bool
    var onKeyRecorded: (UInt16) -> Void

    func makeNSView(context: Context) -> CancelHotkeyRecorderNSView {
        let view = CancelHotkeyRecorderNSView()
        view.onKeyRecorded = onKeyRecorded
        return view
    }

    func updateNSView(_ nsView: CancelHotkeyRecorderNSView, context: Context) {
        nsView.isRecordingKey = isRecording
        nsView.onKeyRecorded = onKeyRecorded
        if isRecording {
            nsView.startMonitoring()
        } else {
            nsView.stopMonitoring()
        }
    }
}

class CancelHotkeyRecorderNSView: NSView {
    var isRecordingKey = false
    var onKeyRecorded: ((UInt16) -> Void)?
    private var monitor: Any?

    func startMonitoring() {
        guard monitor == nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self = self, self.isRecordingKey else { return event }
            // Accept any key (no modifier requirement)
            self.onKeyRecorded?(event.keyCode)
            return nil
        }
    }

    func stopMonitoring() {
        if let monitor = monitor {
            NSEvent.removeMonitor(monitor)
            self.monitor = nil
        }
    }

    deinit {
        stopMonitoring()
    }
}

// MARK: - Translation settings content (macOS 15+)

/// The Translate As You Dictate controls: target pick, live availability of the
/// language-pair model, and the download flow. Downloads MUST run from a window
/// (Apple's `.translationTask` is the only installing API), which is exactly why
/// this lives in Settings — the hidden zero-size host presents Apple's sheet.
@available(macOS 26.0, *)
private struct TranslationSettingsContent: View {
    @ObservedObject private var settings = SettingsManager.shared
    @State private var availability: TranslationEngine.Availability?
    @State private var downloadPair: TranslationEngine.Pair?
    @State private var refreshTick = 0

    private var sourceISO: String {
        String(DictationLanguage.resolved(settings.selectedLanguage).prefix(2)).lowercased()
    }

    private var currentPair: TranslationEngine.Pair? {
        guard !settings.translationTargetLanguage.isEmpty,
              settings.selectedLanguage != DictationLanguage.autoCode else { return nil }
        return TranslationEngine.Pair(source: sourceISO, target: settings.translationTargetLanguage)
    }

    /// Curated target list (Apple Translation's common set); the source is never offered.
    private static let targets: [(code: String, name: String)] = [
        ("en", "English"), ("ru", "Русский"), ("uk", "Українська"), ("es", "Español"),
        ("fr", "Français"), ("de", "Deutsch"), ("it", "Italiano"), ("pt", "Português"),
        ("nl", "Nederlands"), ("pl", "Polski"), ("zh", "中文"), ("ja", "日本語"),
        ("ko", "한국어"), ("ar", "العربية"), ("hi", "हिन्दी"), ("tr", "Türkçe"),
        ("id", "Bahasa Indonesia"), ("vi", "Tiếng Việt"),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text("Translate to")
                    .font(.system(size: 12))
                Picker("Translate to", selection: $settings.translationTargetLanguage) {
                    Text("Off").tag("")
                    ForEach(Self.targets.filter { $0.code != sourceISO }, id: \.code) { target in
                        Text(target.name).tag(target.code)
                    }
                }
                .pickerStyle(.menu)
                .labelsHidden()
                .frame(maxWidth: 200)
            }

            if !settings.translationTargetLanguage.isEmpty {
                if settings.selectedLanguage == DictationLanguage.autoCode {
                    statusRow(icon: "exclamationmark.triangle.fill", color: .orange,
                              text: "Translation needs a specific recognition language — pick one instead of Auto.")
                } else {
                    switch availability {
                    case .installed:
                        statusRow(icon: "checkmark.circle.fill", color: .green,
                                  text: "Model installed. Hold right ⌘, dictate — the \(Self.targets.first(where: { $0.code == settings.translationTargetLanguage })?.name ?? settings.translationTargetLanguage) translation is \(pastedWord). On failure your words go to the clipboard.")
                    case .downloadable:
                        HStack(spacing: 8) {
                            statusRow(icon: "arrow.down.circle", color: .orange,
                                      text: "Translation model not downloaded yet.")
                            Button("Download…") {
                                downloadPair = currentPair
                            }
                            .controlSize(.small)
                            Button {
                                refreshTick += 1
                            } label: {
                                Image(systemName: "arrow.clockwise")
                            }
                            .controlSize(.small)
                            .help("Check again after the download finishes")
                        }
                    case .unsupported:
                        statusRow(icon: "xmark.circle.fill", color: .red,
                                  text: "Apple Translation doesn't support this language pair.")
                    case nil:
                        HStack(spacing: 6) {
                            ProgressView().controlSize(.small)
                            Text("Checking model availability…")
                                .font(.system(size: 11))
                                .foregroundColor(.secondary)
                        }
                    }
                }
            }

            // Zero-size host that presents Apple's download sheet when a pair is set.
            TranslationDownloadTaskView(pair: downloadPair)
        }
        .task(id: "\(settings.selectedLanguage)|\(settings.translationTargetLanguage)|\(refreshTick)") {
            guard let pair = currentPair else {
                availability = nil
                return
            }
            availability = nil
            availability = await TranslationEngine.shared.availability(of: pair)
        }
    }

    private func statusRow(icon: String, color: Color, text: String) -> some View {
        HStack(alignment: .top, spacing: 6) {
            Image(systemName: icon)
                .foregroundColor(color)
                .font(.system(size: 12))
            Text(text)
                .font(.system(size: 11))
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// True in the Mac App Store build (compile-time flag APPSTORE).
/// "pasted" on the site build; the App Store build only copies to the clipboard.
let pastedWord = isAppStoreBuild ? "copied" : "pasted"

let isAppStoreBuild: Bool = {
    #if APPSTORE
    return true
    #else
    return false
    #endif
}()

/// Third-party code and models shipped with or used by MyWhisper, with their licenses
/// (the MIT license requires keeping the copyright and permission notice).
enum Acknowledgements {
    struct Item { let name: String; let license: String; let copyright: String }

    static let items: [Item] = [
        Item(name: "whisper.cpp / ggml (bundled transcription engine)", license: "MIT License",
             copyright: "Copyright (c) 2023-2026 The ggml authors"),
        Item(name: "OpenAI Whisper models (downloaded on demand)", license: "MIT License",
             copyright: "Copyright (c) 2022 OpenAI"),
        Item(name: "Talkify (recording island visuals, adapted)", license: "MIT License",
             copyright: "Copyright (c) 2026 Tornike Gomareli"),
        Item(name: "FluidAudio (Parakeet engine runtime)", license: "Apache License 2.0",
             copyright: "Copyright (c) FluidInference"),
        Item(name: "Parakeet Ultra model (downloaded on demand) — moondream, post-trained from NVIDIA parakeet-tdt-0.6b-v3",
             license: "CC BY 4.0", copyright: "Copyright (c) moondream; NVIDIA Corporation"),
    ]

    static let mitText = """
    Permission is hereby granted, free of charge, to any person obtaining a copy of this software \
    and associated documentation files (the "Software"), to deal in the Software without \
    restriction, including without limitation the rights to use, copy, modify, merge, publish, \
    distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the \
    Software is furnished to do so, subject to the following conditions:

    The above copyright notice and this permission notice shall be included in all copies or \
    substantial portions of the Software.

    THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING \
    BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND \
    NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, \
    DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, \
    OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.
    """
}

#if APPSTORE
/// App Store build: opt-in "Paste automatically". Off by default (the text is copied and the
/// user presses ⌘V). Turning it on asks for the Accessibility permission, which sandboxed apps
/// need to send the ⌘V keystroke.
struct AutoPasteCard: View {
    @ObservedObject private var settings = SettingsManager.shared
    @State private var granted = AutoPastePermission.isGranted
    private let timer = Timer.publish(every: 1.5, on: .main, in: .common).autoconnect()

    var body: some View {
        SectionCard(title: "Paste Automatically", icon: "doc.on.clipboard", subtitle: "Put the text straight into the field you're typing in") {
            VStack(alignment: .leading, spacing: 10) {
                Toggle(isOn: Binding(
                    get: { settings.autoPasteEnabled },
                    set: { on in
                        settings.autoPasteEnabled = on
                        if on && !AutoPastePermission.isGranted { AutoPastePermission.request() }
                    })) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Paste into the focused field")
                            .font(.system(size: 13, weight: .medium))
                        Text("Off: the text is copied and you press ⌘V. On: MyWhisper presses ⌘V for you.")
                            .font(.system(size: 11))
                            .foregroundColor(.secondary)
                    }
                }
                .toggleStyle(.switch)

                if settings.autoPasteEnabled {
                    if granted {
                        Label("Accessibility allowed — auto-paste is on", systemImage: "checkmark.circle.fill")
                            .font(.system(size: 11))
                            .foregroundColor(.green)
                    } else {
                        VStack(alignment: .leading, spacing: 6) {
                            Label("Needs Accessibility permission. Until then the text is only copied.", systemImage: "exclamationmark.triangle.fill")
                                .font(.system(size: 11))
                                .foregroundColor(.orange)
                            Text("MyWhisper uses it only to press ⌘V after a dictation. It does not read or control other apps.")
                                .font(.system(size: 11))
                                .foregroundColor(.secondary)
                            Button {
                                NSWorkspace.shared.open(AutoPastePermission.settingsURL)
                            } label: {
                                Label("Open System Settings", systemImage: "gear")
                            }
                        }
                    }
                }
            }
        }
        .onReceive(timer) { _ in granted = AutoPastePermission.isGranted }
    }
}
#endif
