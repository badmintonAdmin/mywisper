//
//  HotkeyManager.swift
//  MyWhisper
//
//  Created by Сергей Борисов on 12.03.2026.
//

import Cocoa
#if APPSTORE
import Carbon.HIToolbox
#endif

class HotkeyManager {
    private var globalMonitor: Any?
    private var localMonitor: Any?
    private var lastFnReleaseTime: Date?
    private var fnIsDown = false

    // CGEvent tap for truly global hotkey
    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?

    var doubleTapInterval: TimeInterval = 0.4

    // Custom hotkey settings
    var customHotkeyKeyCode: UInt16 = 49 // Space
    var customHotkeyModifiers: NSEvent.ModifierFlags = [.control, .option]
    var useCustomHotkey: Bool = false

    // AI toggle hotkey settings
    var aiToggleHotkeyKeyCode: UInt16 = 0 // A
    var aiToggleHotkeyModifiers: NSEvent.ModifierFlags = [.control, .option]
    var useAIToggleHotkey: Bool = false

    // Cycle AI mode hotkey settings
    var cycleModeHotkeyKeyCode: UInt16 = 46 // M
    var cycleModeHotkeyModifiers: NSEvent.ModifierFlags = [.control, .option]
    var useCycleModeHotkey: Bool = false

    // Cancel hotkey settings
    var cancelHotkeyKeyCode: UInt16 = 53 // Escape

    /// Set to true while recording/transcribing so cancel key is intercepted
    var isOperationActive = false {
        didSet {
            #if APPSTORE
            // Sandbox build: grab Escape (as a Carbon hotkey) only while a session runs, so
            // the key keeps working normally everywhere else.
            if isOperationActive != oldValue { updateCancelHotKey() }
            #endif
        }
    }

    // Press-and-hold triggers (push-to-talk). The primary trigger is the custom
    // hotkey; the secondary (second dictation language) is a bare right ⌥ hold;
    // translate is a bare right ⌘ hold. Bare modifiers are observed, never
    // consumed — the OS keeps seeing them as modifiers.
    static let rightOptionKeyCode: UInt16 = 61
    static let rightCommandKeyCode: UInt16 = 54
    /// Second-language trigger armed (a second language is configured).
    var secondaryTriggerEnabled = false
    /// Translate trigger armed (a translation target is configured).
    var translateTriggerEnabled = false

    /// True while the corresponding trigger is physically held.
    private var primaryKeyIsDown = false
    private var secondaryIsDown = false
    private var translateIsDown = false

    var onToggle: (() -> Void)?
    var onToggleAI: (() -> Void)?
    var onCycleMode: (() -> Void)?
    var onCancel: (() -> Void)?
    /// Push-to-talk callbacks: down starts (or, pressed again, finishes) a
    /// session; up finishes it when the press was a hold. Gesture timing is
    /// decided by DictationManager.
    var onPrimaryDown: (() -> Void)?
    var onPrimaryUp: (() -> Void)?
    var onSecondaryDown: (() -> Void)?
    var onSecondaryUp: (() -> Void)?
    var onTranslateDown: (() -> Void)?
    var onTranslateUp: (() -> Void)?
    /// Another key was typed while a bare-modifier trigger was held — the user
    /// is probably using ⌥/⌘ as a modifier, not dictating. DictationManager
    /// cancels the young session.
    var onModifierTriggerInterrupted: (() -> Void)?

    func register() {
        unregister()

        #if APPSTORE
        // Mac App Store (sandbox): key-combo hotkeys via Carbon RegisterEventHotKey — no
        // permission needed, and the combo is consumed. Bare-modifier gestures (double-tap Fn,
        // right ⌥ / ⌘) via a listen-only event tap, which needs Input Monitoring. Neither the
        // consuming event tap nor NSEvent global monitors (Accessibility) work in the sandbox.
        registerCarbonHotKeys()
        registerListenOnlyTap()
        #else
        // Always register CGEvent tap — needed for ESC cancel,
        // and also handles custom hotkeys when enabled
        registerCGEventTap()

        // Fn double-tap via NSEvent monitors
        registerFnDoubleTap()
        #endif
    }

    // MARK: - CGEvent Tap (global hotkey that works everywhere)

    private func registerCGEventTap() {
        let eventMask = (1 << CGEventType.keyDown.rawValue)
            | (1 << CGEventType.keyUp.rawValue)
            | (1 << CGEventType.flagsChanged.rawValue)

        // Store self in a pointer so the C callback can access it
        let selfPtr = Unmanaged.passUnretained(self).toOpaque()

        eventTap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: CGEventMask(eventMask),
            callback: { (proxy, type, event, refcon) -> Unmanaged<CGEvent>? in
                guard let refcon = refcon else { return Unmanaged.passUnretained(event) }
                let manager = Unmanaged<HotkeyManager>.fromOpaque(refcon).takeUnretainedValue()

                if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                    // Re-enable the tap if it gets disabled
                    if let tap = manager.eventTap {
                        CGEvent.tapEnable(tap: tap, enable: true)
                    }
                    return Unmanaged.passUnretained(event)
                }

                let keyCode = UInt16(event.getIntegerValueField(.keyboardEventKeycode))
                let flags = event.flags

                // Bare-modifier triggers (right ⌥ = second language, right ⌘ =
                // translate). Observed via flagsChanged, never consumed.
                if type == .flagsChanged {
                    manager.handleModifierEvent(keyCode: keyCode, flags: flags)
                    return Unmanaged.passUnretained(event)
                }

                // Release of the held custom hotkey ends its push-to-talk press.
                if type == .keyUp {
                    if manager.primaryKeyIsDown && keyCode == manager.customHotkeyKeyCode {
                        manager.primaryKeyIsDown = false
                        DispatchQueue.main.async { manager.onPrimaryUp?() }
                        return nil
                    }
                    return Unmanaged.passUnretained(event)
                }

                guard type == .keyDown else { return Unmanaged.passUnretained(event) }

                // Typing while a bare-modifier trigger is held means ⌥/⌘ is
                // being used as a modifier — let DictationManager cancel the
                // just-started session. The keystroke itself passes through.
                if manager.secondaryIsDown || manager.translateIsDown {
                    DispatchQueue.main.async { manager.onModifierTriggerInterrupted?() }
                }

                // Check if this matches our custom recording hotkey
                if manager.useCustomHotkey && keyCode == manager.customHotkeyKeyCode {
                    if manager.matchesModifiers(flags, required: manager.customHotkeyModifiers) {
                        // Swallow key-repeat while held: only the first press counts.
                        let isRepeat = event.getIntegerValueField(.keyboardEventAutorepeat) != 0
                        if isRepeat { return nil }
                        if !manager.primaryKeyIsDown {
                            manager.primaryKeyIsDown = true
                            DispatchQueue.main.async { manager.onPrimaryDown?() }
                        }
                        return nil // consume the event
                    }
                }

                // Check if this matches our AI toggle hotkey
                if manager.useAIToggleHotkey && keyCode == manager.aiToggleHotkeyKeyCode {
                    if manager.matchesModifiers(flags, required: manager.aiToggleHotkeyModifiers) {
                        DispatchQueue.main.async {
                            manager.onToggleAI?()
                        }
                        return nil // consume the event
                    }
                }

                // Check if this matches our cycle-AI-mode hotkey
                if manager.useCycleModeHotkey && keyCode == manager.cycleModeHotkeyKeyCode {
                    if manager.matchesModifiers(flags, required: manager.cycleModeHotkeyModifiers) {
                        DispatchQueue.main.async {
                            manager.onCycleMode?()
                        }
                        return nil // consume the event
                    }
                }

                // Cancel hotkey cancels current operation when active
                if keyCode == manager.cancelHotkeyKeyCode && manager.isOperationActive {
                    DispatchQueue.main.async {
                        manager.onCancel?()
                    }
                    return nil // consume the event
                }

                return Unmanaged.passUnretained(event)
            },
            userInfo: selfPtr
        )

        guard let eventTap = eventTap else {
            print("MyWhisper: ERROR - Failed to create CGEvent tap. Make sure Accessibility permission is granted.")
            return
        }

        runLoopSource = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, eventTap, 0)
        CFRunLoopAddSource(CFRunLoopGetCurrent(), runLoopSource, .commonModes)
        CGEvent.tapEnable(tap: eventTap, enable: true)
    }

    /// Press/release of the bare-modifier triggers, from flagsChanged events.
    /// The keyCode names the physical key (61 = right ⌥, 54 = right ⌘); the
    /// flag going away on that keyCode is the release.
    private func handleModifierEvent(keyCode: UInt16, flags: CGEventFlags) {
        if keyCode == Self.rightOptionKeyCode, secondaryTriggerEnabled {
            let down = flags.contains(.maskAlternate)
            if down && !secondaryIsDown {
                secondaryIsDown = true
                DispatchQueue.main.async { self.onSecondaryDown?() }
            } else if !down && secondaryIsDown {
                secondaryIsDown = false
                DispatchQueue.main.async { self.onSecondaryUp?() }
            }
        }
        if keyCode == Self.rightCommandKeyCode, translateTriggerEnabled {
            let down = flags.contains(.maskCommand)
            if down && !translateIsDown {
                translateIsDown = true
                DispatchQueue.main.async { self.onTranslateDown?() }
            } else if !down && translateIsDown {
                translateIsDown = false
                DispatchQueue.main.async { self.onTranslateUp?() }
            }
        }
    }

    private func matchesModifiers(_ flags: CGEventFlags, required: NSEvent.ModifierFlags) -> Bool {
        if required.contains(.control) != flags.contains(.maskControl) { return false }
        if required.contains(.option) != flags.contains(.maskAlternate) { return false }
        if required.contains(.shift) != flags.contains(.maskShift) { return false }
        if required.contains(.command) != flags.contains(.maskCommand) { return false }
        return true
    }

    #if APPSTORE
    // MARK: - Sandbox hotkeys (Mac App Store build)

    private enum CarbonHotKeyID: UInt32 { case primary = 1, aiToggle, cycleMode, cancel }
    private static let carbonSignature: OSType = 0x4D_57_48_4B  // 'MWHK'
    /// The Carbon event handler is a C callback; it reaches the live manager through this.
    private static weak var activeManager: HotkeyManager?
    private var carbonHandler: EventHandlerRef?
    private var carbonHotKeys: [CarbonHotKeyID: EventHotKeyRef] = [:]
    private var listenTap: CFMachPort?
    private var listenTapSource: CFRunLoopSource?

    private func registerCarbonHotKeys() {
        HotkeyManager.activeManager = self
        if carbonHandler == nil {
            var types = [
                EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed)),
                EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyReleased)),
            ]
            InstallEventHandler(GetApplicationEventTarget(), { _, event, _ -> OSStatus in
                guard let event = event, let manager = HotkeyManager.activeManager else { return OSStatus(eventNotHandledErr) }
                var hkID = EventHotKeyID()
                let status = GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                               nil, MemoryLayout<EventHotKeyID>.size, nil, &hkID)
                guard status == noErr, hkID.signature == HotkeyManager.carbonSignature,
                      let id = CarbonHotKeyID(rawValue: hkID.id) else { return OSStatus(eventNotHandledErr) }
                let pressed = GetEventKind(event) == UInt32(kEventHotKeyPressed)
                manager.handleCarbonHotKey(id, pressed: pressed)
                return noErr
            }, types.count, &types, nil, &carbonHandler)
        }
        if useCustomHotkey { addCarbonHotKey(.primary, keyCode: customHotkeyKeyCode, modifiers: customHotkeyModifiers) }
        if useAIToggleHotkey { addCarbonHotKey(.aiToggle, keyCode: aiToggleHotkeyKeyCode, modifiers: aiToggleHotkeyModifiers) }
        if useCycleModeHotkey { addCarbonHotKey(.cycleMode, keyCode: cycleModeHotkeyKeyCode, modifiers: cycleModeHotkeyModifiers) }
        updateCancelHotKey()
    }

    private func addCarbonHotKey(_ id: CarbonHotKeyID, keyCode: UInt16, modifiers: NSEvent.ModifierFlags) {
        removeCarbonHotKey(id)
        var carbonMods: UInt32 = 0
        if modifiers.contains(.command) { carbonMods |= UInt32(cmdKey) }
        if modifiers.contains(.option) { carbonMods |= UInt32(optionKey) }
        if modifiers.contains(.control) { carbonMods |= UInt32(controlKey) }
        if modifiers.contains(.shift) { carbonMods |= UInt32(shiftKey) }
        var ref: EventHotKeyRef?
        let status = RegisterEventHotKey(UInt32(keyCode), carbonMods,
                                         EventHotKeyID(signature: HotkeyManager.carbonSignature, id: id.rawValue),
                                         GetApplicationEventTarget(), 0, &ref)
        if status == noErr, let ref = ref {
            carbonHotKeys[id] = ref
        } else {
            print("MyWhisper: could not register hotkey \(id) (status \(status)) — combo may be taken by another app")
        }
    }

    private func removeCarbonHotKey(_ id: CarbonHotKeyID) {
        if let ref = carbonHotKeys.removeValue(forKey: id) { UnregisterEventHotKey(ref) }
    }

    private func updateCancelHotKey() {
        guard HotkeyManager.activeManager === self else { return }
        if isOperationActive {
            addCarbonHotKey(.cancel, keyCode: cancelHotkeyKeyCode, modifiers: [])
        } else {
            removeCarbonHotKey(.cancel)
        }
    }

    private func handleCarbonHotKey(_ id: CarbonHotKeyID, pressed: Bool) {
        switch id {
        case .primary:
            if pressed {
                guard !primaryKeyIsDown else { return }   // ignore auto-repeat
                primaryKeyIsDown = true
                onPrimaryDown?()
            } else if primaryKeyIsDown {
                primaryKeyIsDown = false
                onPrimaryUp?()
            }
        case .aiToggle:
            if pressed { onToggleAI?() }
        case .cycleMode:
            if pressed { onCycleMode?() }
        case .cancel:
            if pressed && isOperationActive { onCancel?() }
        }
    }

    /// Listen-only tap: observes flagsChanged (double-tap Fn, right ⌥ / ⌘) and keyDown (typing
    /// while a modifier trigger is held). Never modifies or consumes events. Requires Input
    /// Monitoring; without it the tap can't be created and only the Carbon hotkeys work.
    private func registerListenOnlyTap() {
        guard CGPreflightListenEventAccess() else {
            print("MyWhisper: Input Monitoring not granted — double-tap Fn / right ⌥ ⌘ triggers are off")
            return
        }
        let mask = (1 << CGEventType.keyDown.rawValue) | (1 << CGEventType.flagsChanged.rawValue)
        let selfPtr = Unmanaged.passUnretained(self).toOpaque()
        listenTap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .tailAppendEventTap,
            options: .listenOnly,
            eventsOfInterest: CGEventMask(mask),
            callback: { _, type, event, refcon -> Unmanaged<CGEvent>? in
                guard let refcon = refcon else { return Unmanaged.passUnretained(event) }
                let manager = Unmanaged<HotkeyManager>.fromOpaque(refcon).takeUnretainedValue()
                if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                    if let tap = manager.listenTap { CGEvent.tapEnable(tap: tap, enable: true) }
                    return Unmanaged.passUnretained(event)
                }
                let keyCode = UInt16(event.getIntegerValueField(.keyboardEventKeycode))
                if type == .flagsChanged {
                    manager.handleModifierEvent(keyCode: keyCode, flags: event.flags)
                    if keyCode == 63, SettingsManager.shared.useDoubleTapFn {
                        let fnDown = event.flags.contains(.maskSecondaryFn)
                        DispatchQueue.main.async { manager.handleFnChange(isDown: fnDown) }
                    }
                } else if type == .keyDown, manager.secondaryIsDown || manager.translateIsDown {
                    DispatchQueue.main.async { manager.onModifierTriggerInterrupted?() }
                }
                return Unmanaged.passUnretained(event)
            },
            userInfo: selfPtr
        )
        guard let tap = listenTap else {
            print("MyWhisper: could not create listen-only event tap")
            return
        }
        listenTapSource = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetCurrent(), listenTapSource, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
    }

    private func unregisterSandboxHotKeys() {
        for id in Array(carbonHotKeys.keys) { removeCarbonHotKey(id) }
        if let source = listenTapSource {
            CFRunLoopRemoveSource(CFRunLoopGetCurrent(), source, .commonModes)
            listenTapSource = nil
        }
        if let tap = listenTap {
            CGEvent.tapEnable(tap: tap, enable: false)
            listenTap = nil
        }
    }
    #endif

    // MARK: - Fn Double-tap

    private func registerFnDoubleTap() {
        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
            self?.handleFlagsChanged(event)
        }
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
            self?.handleFlagsChanged(event)
            return event
        }
    }

    private func handleFlagsChanged(_ event: NSEvent) {
        guard event.keyCode == 63 else { return }
        handleFnChange(isDown: event.modifierFlags.contains(.function))
    }

    /// Fn press/release → double-tap detection (shared by the NSEvent monitors and the
    /// sandbox build's listen-only tap).
    private func handleFnChange(isDown fnPressed: Bool) {
        if fnPressed && !fnIsDown {
            fnIsDown = true
        } else if !fnPressed && fnIsDown {
            fnIsDown = false

            let now = Date()
            if let lastRelease = lastFnReleaseTime,
               now.timeIntervalSince(lastRelease) < doubleTapInterval {
                lastFnReleaseTime = nil
                DispatchQueue.main.async { [weak self] in
                    self?.onToggle?()
                }
            } else {
                lastFnReleaseTime = now
            }
        }
    }

    // MARK: - Cleanup

    func unregister() {
        unregisterFnOnly()
        unregisterCGEventTap()
        #if APPSTORE
        unregisterSandboxHotKeys()
        #endif
    }

    func unregisterFnOnly() {
        if let monitor = globalMonitor {
            NSEvent.removeMonitor(monitor)
            globalMonitor = nil
        }
        if let monitor = localMonitor {
            NSEvent.removeMonitor(monitor)
            localMonitor = nil
        }
    }

    private func unregisterCGEventTap() {
        if let source = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetCurrent(), source, .commonModes)
            runLoopSource = nil
        }
        if let tap = eventTap {
            CGEvent.tapEnable(tap: tap, enable: false)
            eventTap = nil
        }
    }

    deinit {
        unregister()
    }

    // MARK: - Hotkey display helpers

    static func modifiersString(_ flags: NSEvent.ModifierFlags) -> String {
        var parts: [String] = []
        if flags.contains(.control) { parts.append("⌃") }
        if flags.contains(.option) { parts.append("⌥") }
        if flags.contains(.shift) { parts.append("⇧") }
        if flags.contains(.command) { parts.append("⌘") }
        return parts.joined()
    }

    static func keyCodeToString(_ keyCode: UInt16) -> String {
        let mapping: [UInt16: String] = [
            0: "A", 1: "S", 2: "D", 3: "F", 4: "H", 5: "G", 6: "Z", 7: "X",
            8: "C", 9: "V", 11: "B", 12: "Q", 13: "W", 14: "E", 15: "R",
            16: "Y", 17: "T", 18: "1", 19: "2", 20: "3", 21: "4", 22: "6",
            23: "5", 24: "=", 25: "9", 26: "7", 27: "-", 28: "8", 29: "0",
            30: "]", 31: "O", 32: "U", 33: "[", 34: "I", 35: "P",
            37: "L", 38: "J", 39: "'", 40: "K", 41: ";", 42: "\\",
            43: ",", 44: "/", 45: "N", 46: "M", 47: ".",
            49: "Space", 36: "Return", 48: "Tab", 51: "Delete",
            53: "Escape", 76: "Enter",
            123: "←", 124: "→", 125: "↓", 126: "↑",
            122: "F1", 120: "F2", 99: "F3", 118: "F4", 96: "F5",
            97: "F6", 98: "F7", 100: "F8", 101: "F9", 109: "F10",
            103: "F11", 111: "F12",
        ]
        return mapping[keyCode] ?? "Key\(keyCode)"
    }

    static func hotkeyDisplayString(modifiers: NSEvent.ModifierFlags, keyCode: UInt16) -> String {
        return modifiersString(modifiers) + keyCodeToString(keyCode)
    }
}
