import Foundation
import Carbon
import ApplicationServices

// MARK: - Delegate Protocol

protocol HotkeyManagerDelegate: AnyObject {
    /// Called when master shortcut triggers register creation mode.
    func hotkeyManagerDidTriggerRegisterMode(_ manager: HotkeyManager)

    /// Called when a recall shortcut is pressed for a specific register key.
    func hotkeyManager(_ manager: HotkeyManager, didTriggerRecallForKey key: Character)
}

// MARK: - Shortcut Configuration

struct ShortcutConfig: Equatable {
    var masterModifiers: CGEventFlags
    var masterKeyCode: CGKeyCode
    var recallModifiers: CGEventFlags

    static let `default` = ShortcutConfig(
        masterModifiers: [.maskShift, .maskCommand, .maskAlternate],
        masterKeyCode: CGKeyCode(kVK_ANSI_C),
        recallModifiers: [.maskShift, .maskCommand, .maskAlternate]
    )
}

// MARK: - HotkeyManager

final class HotkeyManager {

    // MARK: - Properties

    weak var delegate: HotkeyManagerDelegate?

    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var isRunning = false

    private(set) var config: ShortcutConfig {
        didSet {
            if oldValue != config {
                saveConfig()
            }
        }
    }

    // Valid register keys: a-z, 0-9
    private static let validRegisterKeys: Set<Character> = Set("abcdefghijklmnopqrstuvwxyz0123456789")

    // CGKeyCode to Character mapping for register keys
    private static let keyCodeToCharacter: [CGKeyCode: Character] = {
        var map: [CGKeyCode: Character] = [:]
        // Letters a-z
        let letterKeyCodes: [(Int, Character)] = [
            (kVK_ANSI_A, "a"), (kVK_ANSI_B, "b"), (kVK_ANSI_C, "c"), (kVK_ANSI_D, "d"),
            (kVK_ANSI_E, "e"), (kVK_ANSI_F, "f"), (kVK_ANSI_G, "g"), (kVK_ANSI_H, "h"),
            (kVK_ANSI_I, "i"), (kVK_ANSI_J, "j"), (kVK_ANSI_K, "k"), (kVK_ANSI_L, "l"),
            (kVK_ANSI_M, "m"), (kVK_ANSI_N, "n"), (kVK_ANSI_O, "o"), (kVK_ANSI_P, "p"),
            (kVK_ANSI_Q, "q"), (kVK_ANSI_R, "r"), (kVK_ANSI_S, "s"), (kVK_ANSI_T, "t"),
            (kVK_ANSI_U, "u"), (kVK_ANSI_V, "v"), (kVK_ANSI_W, "w"), (kVK_ANSI_X, "x"),
            (kVK_ANSI_Y, "y"), (kVK_ANSI_Z, "z")
        ]
        for (code, char) in letterKeyCodes {
            map[CGKeyCode(code)] = char
        }
        // Numbers 0-9
        let numberKeyCodes: [(Int, Character)] = [
            (kVK_ANSI_0, "0"), (kVK_ANSI_1, "1"), (kVK_ANSI_2, "2"), (kVK_ANSI_3, "3"),
            (kVK_ANSI_4, "4"), (kVK_ANSI_5, "5"), (kVK_ANSI_6, "6"), (kVK_ANSI_7, "7"),
            (kVK_ANSI_8, "8"), (kVK_ANSI_9, "9")
        ]
        for (code, char) in numberKeyCodes {
            map[CGKeyCode(code)] = char
        }
        return map
    }()

    // MARK: - Initialization

    init() {
        self.config = Self.loadConfig()
    }

    deinit {
        stop()
    }

    // MARK: - Public Methods

    /// Starts listening for global hotkeys. Returns false if permission denied or tap creation fails.
    @discardableResult
    func start() -> Bool {
        guard !isRunning else { return true }

        // Check accessibility permission
        guard AXIsProcessTrusted() else {
            return false
        }

        // Create event tap
        let eventMask: CGEventMask = (1 << CGEventType.keyDown.rawValue)

        // Use Unmanaged to pass self to C callback
        let selfPtr = Unmanaged.passUnretained(self).toOpaque()

        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: eventMask,
            callback: { proxy, type, event, refcon -> Unmanaged<CGEvent>? in
                guard let refcon = refcon else {
                    return Unmanaged.passUnretained(event)
                }
                let manager = Unmanaged<HotkeyManager>.fromOpaque(refcon).takeUnretainedValue()
                return manager.handleEvent(proxy: proxy, type: type, event: event)
            },
            userInfo: selfPtr
        ) else {
            return false
        }

        eventTap = tap
        runLoopSource = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)

        if let source = runLoopSource {
            CFRunLoopAddSource(CFRunLoopGetCurrent(), source, .commonModes)
            CGEvent.tapEnable(tap: tap, enable: true)
            isRunning = true
            return true
        }

        return false
    }

    /// Stops listening for global hotkeys.
    func stop() {
        guard isRunning else { return }

        if let tap = eventTap {
            CGEvent.tapEnable(tap: tap, enable: false)
        }

        if let source = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetCurrent(), source, .commonModes)
        }

        eventTap = nil
        runLoopSource = nil
        isRunning = false
    }

    /// Updates the shortcut configuration and restarts if needed.
    func updateConfig(_ newConfig: ShortcutConfig) {
        config = newConfig
    }

    /// Reloads configuration from UserDefaults.
    func reloadConfig() {
        config = Self.loadConfig()
    }

    // MARK: - Event Handling

    private func handleEvent(
        proxy: CGEventTapProxy,
        type: CGEventType,
        event: CGEvent
    ) -> Unmanaged<CGEvent>? {
        // Handle tap being disabled (e.g., system timeout)
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap = eventTap {
                CGEvent.tapEnable(tap: tap, enable: true)
            }
            return Unmanaged.passUnretained(event)
        }

        guard type == .keyDown else {
            return Unmanaged.passUnretained(event)
        }

        let keyCode = CGKeyCode(event.getIntegerValueField(.keyboardEventKeycode))
        let flags = event.flags

        // Check for master shortcut (⇧⌘⌥C by default)
        if matchesShortcut(keyCode: keyCode, flags: flags,
                          targetKeyCode: config.masterKeyCode,
                          targetModifiers: config.masterModifiers) {
            DispatchQueue.main.async { [weak self] in
                guard let self = self else { return }
                self.delegate?.hotkeyManagerDidTriggerRegisterMode(self)
            }
            return nil // Consume the event
        }

        // Check for recall shortcut (⇧⌘⌥ + register key)
        if matchesModifiers(flags: flags, target: config.recallModifiers) {
            if let character = Self.keyCodeToCharacter[keyCode],
               Self.validRegisterKeys.contains(character) {
                // Don't consume if it's the master key (already handled above)
                if keyCode == config.masterKeyCode {
                    return Unmanaged.passUnretained(event)
                }
                DispatchQueue.main.async { [weak self] in
                    guard let self = self else { return }
                    self.delegate?.hotkeyManager(self, didTriggerRecallForKey: character)
                }
                return nil // Consume the event
            }
        }

        return Unmanaged.passUnretained(event)
    }

    private func matchesShortcut(
        keyCode: CGKeyCode,
        flags: CGEventFlags,
        targetKeyCode: CGKeyCode,
        targetModifiers: CGEventFlags
    ) -> Bool {
        return keyCode == targetKeyCode && matchesModifiers(flags: flags, target: targetModifiers)
    }

    private func matchesModifiers(flags: CGEventFlags, target: CGEventFlags) -> Bool {
        // Mask to only check modifier keys we care about
        let modifierMask: CGEventFlags = [.maskShift, .maskControl, .maskAlternate, .maskCommand]
        let maskedFlags = flags.intersection(modifierMask)
        let maskedTarget = target.intersection(modifierMask)
        return maskedFlags == maskedTarget
    }

    // MARK: - UserDefaults Persistence

    private static let masterModifiersKey = "HotkeyMasterModifiers"
    private static let masterKeyCodeKey = "HotkeyMasterKeyCode"
    private static let recallModifiersKey = "HotkeyRecallModifiers"

    private static func loadConfig() -> ShortcutConfig {
        let defaults = UserDefaults.standard

        // Check if any config exists
        guard defaults.object(forKey: masterModifiersKey) != nil else {
            return .default
        }

        let masterModifiers = CGEventFlags(rawValue: UInt64(defaults.integer(forKey: masterModifiersKey)))
        let masterKeyCode = CGKeyCode(defaults.integer(forKey: masterKeyCodeKey))
        let recallModifiers = CGEventFlags(rawValue: UInt64(defaults.integer(forKey: recallModifiersKey)))

        return ShortcutConfig(
            masterModifiers: masterModifiers,
            masterKeyCode: masterKeyCode,
            recallModifiers: recallModifiers
        )
    }

    private func saveConfig() {
        let defaults = UserDefaults.standard
        defaults.set(Int(config.masterModifiers.rawValue), forKey: Self.masterModifiersKey)
        defaults.set(Int(config.masterKeyCode), forKey: Self.masterKeyCodeKey)
        defaults.set(Int(config.recallModifiers.rawValue), forKey: Self.recallModifiersKey)
    }
}
