import AppKit
import Carbon.HIToolbox
import ServiceManagement
import SwiftUI

// MARK: - Preferences Window Controller

final class PreferencesWindowController {
    private var window: NSWindow?

    func show() {
        if let window = window {
            window.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let preferencesView = PreferencesView { [weak self] in
            self?.close()
        }

        let hostingView = NSHostingView(rootView: preferencesView)
        let fittingSize = hostingView.fittingSize
        hostingView.frame = NSRect(origin: .zero, size: fittingSize)

        window = NSWindow(
            contentRect: hostingView.frame,
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        window?.setContentSize(fittingSize)

        window?.title = "Secure Register Preferences"
        window?.contentView = hostingView
        window?.center()
        window?.isReleasedWhenClosed = false
        window?.makeKeyAndOrderFront(nil)

        NSApp.activate(ignoringOtherApps: true)
    }

    func close() {
        window?.close()
    }
}

// MARK: - Recording Field Enum

/// Tracks which shortcut field is currently recording (exclusive focus).
enum RecordingField: Equatable {
    case none
    case masterShortcut
    case recallModifier
}

// MARK: - PreferencesView

struct PreferencesView: View {
    let onClose: () -> Void

    @State private var masterModifiers: CGEventFlags
    @State private var masterKeyCode: CGKeyCode
    @State private var recallModifiers: CGEventFlags
    @State private var launchAtLogin: Bool
    @State private var hideMenuBar: Bool

    /// Single source of truth for which field is recording (ensures mutual exclusivity).
    @State private var recordingField: RecordingField = .none

    init(onClose: @escaping () -> Void) {
        self.onClose = onClose

        let config = PreferencesView.loadConfig()
        _masterModifiers = State(initialValue: config.masterModifiers)
        _masterKeyCode = State(initialValue: config.masterKeyCode)
        _recallModifiers = State(initialValue: config.recallModifiers)
        _launchAtLogin = State(initialValue: PreferencesView.isLaunchAtLoginEnabled())
        _hideMenuBar = State(initialValue: UserDefaults.standard.bool(forKey: "HideMenuBar"))
    }

    var body: some View {
        Form {
            Section {
                LabeledContent("Master Shortcut") {
                    ShortcutRecorderView(
                        modifiers: $masterModifiers,
                        keyCode: $masterKeyCode,
                        isRecording: Binding(
                            get: { recordingField == .masterShortcut },
                            set: { recordingField = $0 ? .masterShortcut : .none }
                        )
                    )
                }

                LabeledContent("Recall Modifier") {
                    ModifierRecorderView(
                        modifiers: $recallModifiers,
                        isRecording: Binding(
                            get: { recordingField == .recallModifier },
                            set: { recordingField = $0 ? .recallModifier : .none }
                        )
                    )
                }
            } header: {
                Text("Keyboard Shortcuts")
            } footer: {
                Text("Master shortcut opens the register panel. Recall modifier + register key (a-z, 0-9) types the stored value.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            Section {
                Toggle("Launch at Login", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { newValue in
                        setLaunchAtLogin(newValue)
                    }
                Toggle("Hide Menu Bar Icon", isOn: $hideMenuBar)
                    .onChange(of: hideMenuBar) { newValue in
                        UserDefaults.standard.set(newValue, forKey: "HideMenuBar")
                        NotificationCenter.default.post(name: .menuBarVisibilityDidChange, object: nil)
                    }
            } header: {
                Text("General")
            }

            Section {
                HStack {
                    Spacer()
                    Button("Reset to Defaults") {
                        resetToDefaults()
                    }
                    .buttonStyle(.bordered)
                    Button("Quit App") {
                        NSApplication.shared.terminate(nil)
                    }
                    .buttonStyle(.bordered)
                    Spacer()
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 400)
        .onChange(of: masterModifiers) { _ in saveConfig() }
        .onChange(of: masterKeyCode) { _ in saveConfig() }
        .onChange(of: recallModifiers) { _ in saveConfig() }
    }

    // MARK: - Configuration

    private static func loadConfig() -> ShortcutConfig {
        let defaults = UserDefaults.standard

        guard defaults.object(forKey: "HotkeyMasterModifiers") != nil else {
            return .default
        }

        let masterModifiers = CGEventFlags(rawValue: UInt64(defaults.integer(forKey: "HotkeyMasterModifiers")))
        let masterKeyCode = CGKeyCode(defaults.integer(forKey: "HotkeyMasterKeyCode"))
        let recallModifiers = CGEventFlags(rawValue: UInt64(defaults.integer(forKey: "HotkeyRecallModifiers")))

        return ShortcutConfig(
            masterModifiers: masterModifiers,
            masterKeyCode: masterKeyCode,
            recallModifiers: recallModifiers
        )
    }

    private func saveConfig() {
        let defaults = UserDefaults.standard
        defaults.set(Int(masterModifiers.rawValue), forKey: "HotkeyMasterModifiers")
        defaults.set(Int(masterKeyCode), forKey: "HotkeyMasterKeyCode")
        defaults.set(Int(recallModifiers.rawValue), forKey: "HotkeyRecallModifiers")

        NotificationCenter.default.post(name: .shortcutConfigDidChange, object: nil)
    }

    private func resetToDefaults() {
        masterModifiers = ShortcutConfig.default.masterModifiers
        masterKeyCode = ShortcutConfig.default.masterKeyCode
        recallModifiers = ShortcutConfig.default.recallModifiers
    }

    // MARK: - Launch at Login

    private static func isLaunchAtLoginEnabled() -> Bool {
        SMAppService.mainApp.status == .enabled
    }

    private func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
        } catch {
            // Silently handle registration failures
        }
    }
}

// MARK: - Notification Extension

extension Notification.Name {
    static let shortcutConfigDidChange = Notification.Name("shortcutConfigDidChange")
    static let menuBarVisibilityDidChange = Notification.Name("menuBarVisibilityDidChange")
}

// MARK: - Shortcut Recorder View

/// Records a full shortcut (modifiers + key).
struct ShortcutRecorderView: View {
    @Binding var modifiers: CGEventFlags
    @Binding var keyCode: CGKeyCode
    @Binding var isRecording: Bool

    var body: some View {
        Button(action: { isRecording = true }) {
            HStack(spacing: 4) {
                Text(shortcutDisplayString)
                    .frame(minWidth: 100, alignment: .leading)

                if isRecording {
                    Text("Recording...")
                        .foregroundColor(.secondary)
                        .font(.caption)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(isRecording ? Color.accentColor.opacity(0.2) : Color(nsColor: .controlBackgroundColor))
            .cornerRadius(6)
            .overlay(
                RoundedRectangle(cornerRadius: 6)
                    .stroke(isRecording ? Color.accentColor : Color(nsColor: .separatorColor), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .background(
            ShortcutCaptureView(
                isRecording: $isRecording,
                onCapture: { capturedModifiers, capturedKeyCode in
                    modifiers = capturedModifiers
                    keyCode = capturedKeyCode
                    isRecording = false
                }
            )
        )
    }

    private var shortcutDisplayString: String {
        var parts: [String] = []

        if modifiers.contains(.maskControl) { parts.append("⌃") }
        if modifiers.contains(.maskAlternate) { parts.append("⌥") }
        if modifiers.contains(.maskShift) { parts.append("⇧") }
        if modifiers.contains(.maskCommand) { parts.append("⌘") }

        if let char = keyCodeToCharacter(keyCode) {
            parts.append(char.uppercased())
        }

        return parts.isEmpty ? "Click to record" : parts.joined()
    }
}

// MARK: - Modifier Recorder View

/// Records only modifier keys.
struct ModifierRecorderView: View {
    @Binding var modifiers: CGEventFlags
    @Binding var isRecording: Bool

    var body: some View {
        Button(action: { isRecording = true }) {
            HStack(spacing: 4) {
                Text(modifierDisplayString)
                    .frame(minWidth: 100, alignment: .leading)

                if isRecording {
                    Text("Hold modifiers, then release")
                        .foregroundColor(.secondary)
                        .font(.caption)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(isRecording ? Color.accentColor.opacity(0.2) : Color(nsColor: .controlBackgroundColor))
            .cornerRadius(6)
            .overlay(
                RoundedRectangle(cornerRadius: 6)
                    .stroke(isRecording ? Color.accentColor : Color(nsColor: .separatorColor), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .background(
            ModifierCaptureView(
                isRecording: $isRecording,
                onCapture: { capturedModifiers in
                    modifiers = capturedModifiers
                    isRecording = false
                }
            )
        )
    }

    private var modifierDisplayString: String {
        var parts: [String] = []

        if modifiers.contains(.maskControl) { parts.append("⌃") }
        if modifiers.contains(.maskAlternate) { parts.append("⌥") }
        if modifiers.contains(.maskShift) { parts.append("⇧") }
        if modifiers.contains(.maskCommand) { parts.append("⌘") }

        return parts.isEmpty ? "Click to record" : parts.joined()
    }
}

// MARK: - Capture Views (AppKit Integration)

/// NSView wrapper that captures full shortcuts (modifiers + key).
struct ShortcutCaptureView: NSViewRepresentable {
    @Binding var isRecording: Bool
    let onCapture: (CGEventFlags, CGKeyCode) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeNSView(context: Context) -> ShortcutCaptureNSView {
        let view = ShortcutCaptureNSView()
        return view
    }

    func updateNSView(_ nsView: ShortcutCaptureNSView, context: Context) {
        // Update callbacks on every render to avoid stale closures
        nsView.onCapture = onCapture
        nsView.onCancel = { [self] in
            DispatchQueue.main.async {
                self.isRecording = false
            }
        }
        nsView.isRecordingEnabled = isRecording
    }

    class Coordinator {}
}

class ShortcutCaptureNSView: NSView {
    var onCapture: ((CGEventFlags, CGKeyCode) -> Void)?
    var onCancel: (() -> Void)?
    var isRecordingEnabled = false {
        didSet {
            if isRecordingEnabled {
                startMonitoring()
            } else {
                stopMonitoring()
            }
        }
    }

    private var monitor: Any?

    private func startMonitoring() {
        stopMonitoring()
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self = self, self.isRecordingEnabled else { return event }

            // Escape cancels recording
            if event.keyCode == UInt16(kVK_Escape) {
                self.onCancel?()
                return nil
            }

            // Convert NSEvent modifiers to CGEventFlags
            let cgFlags = self.convertToCGEventFlags(event.modifierFlags)

            // Only accept shortcuts with at least one modifier
            let hasModifier = cgFlags.intersection([.maskControl, .maskAlternate, .maskShift, .maskCommand]).rawValue != 0
            guard hasModifier else { return event }

            self.onCapture?(cgFlags, CGKeyCode(event.keyCode))
            return nil
        }
    }

    private func stopMonitoring() {
        if let monitor = monitor {
            NSEvent.removeMonitor(monitor)
            self.monitor = nil
        }
    }

    private func convertToCGEventFlags(_ nsFlags: NSEvent.ModifierFlags) -> CGEventFlags {
        var cgFlags: CGEventFlags = []
        if nsFlags.contains(.control) { cgFlags.insert(.maskControl) }
        if nsFlags.contains(.option) { cgFlags.insert(.maskAlternate) }
        if nsFlags.contains(.shift) { cgFlags.insert(.maskShift) }
        if nsFlags.contains(.command) { cgFlags.insert(.maskCommand) }
        return cgFlags
    }

    deinit {
        stopMonitoring()
    }
}

/// NSView wrapper that captures only modifier keys.
struct ModifierCaptureView: NSViewRepresentable {
    @Binding var isRecording: Bool
    let onCapture: (CGEventFlags) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeNSView(context: Context) -> ModifierCaptureNSView {
        let view = ModifierCaptureNSView()
        return view
    }

    func updateNSView(_ nsView: ModifierCaptureNSView, context: Context) {
        // Update callbacks on every render to avoid stale closures
        nsView.onCapture = onCapture
        nsView.onCancel = { [self] in
            DispatchQueue.main.async {
                self.isRecording = false
            }
        }
        nsView.isRecordingEnabled = isRecording
    }

    class Coordinator {}
}

class ModifierCaptureNSView: NSView {
    var onCapture: ((CGEventFlags) -> Void)?
    var onCancel: (() -> Void)?
    var isRecordingEnabled = false {
        didSet {
            if isRecordingEnabled {
                startMonitoring()
            } else {
                stopMonitoring()
            }
        }
    }

    private var monitor: Any?
    private var pendingModifiers: CGEventFlags = []

    private func startMonitoring() {
        stopMonitoring()
        pendingModifiers = []

        // Monitor flags changed events (modifier key press/release)
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.flagsChanged, .keyDown]) { [weak self] event in
            guard let self = self, self.isRecordingEnabled else { return event }

            // Escape cancels recording
            if event.type == .keyDown, event.keyCode == UInt16(kVK_Escape) {
                self.onCancel?()
                return nil
            }

            // Any non-modifier key confirms the current modifiers
            if event.type == .keyDown {
                let currentModifiers = self.convertToCGEventFlags(event.modifierFlags)
                let hasModifier = currentModifiers.intersection([.maskControl, .maskAlternate, .maskShift, .maskCommand]).rawValue != 0
                if hasModifier {
                    self.onCapture?(currentModifiers)
                }
                return nil
            }

            // Track modifier changes via flagsChanged
            let currentModifiers = self.convertToCGEventFlags(event.modifierFlags)
            let relevantModifiers: CGEventFlags = [.maskControl, .maskAlternate, .maskShift, .maskCommand]
            let activeModifiers = currentModifiers.intersection(relevantModifiers)

            if activeModifiers.rawValue != 0 {
                // User is holding modifiers - UNION with pending to accumulate all pressed modifiers
                // This ensures we capture the full combination even as keys are released one by one
                self.pendingModifiers = self.pendingModifiers.union(activeModifiers)
            } else if self.pendingModifiers.rawValue != 0 {
                // User released all modifiers after holding some - confirm the selection
                self.onCapture?(self.pendingModifiers)
            }
            return event
        }
    }

    private func stopMonitoring() {
        if let monitor = monitor {
            NSEvent.removeMonitor(monitor)
            self.monitor = nil
        }
    }

    private func convertToCGEventFlags(_ nsFlags: NSEvent.ModifierFlags) -> CGEventFlags {
        var cgFlags: CGEventFlags = []
        if nsFlags.contains(.control) { cgFlags.insert(.maskControl) }
        if nsFlags.contains(.option) { cgFlags.insert(.maskAlternate) }
        if nsFlags.contains(.shift) { cgFlags.insert(.maskShift) }
        if nsFlags.contains(.command) { cgFlags.insert(.maskCommand) }
        return cgFlags
    }

    deinit {
        stopMonitoring()
    }
}

// MARK: - Key Code Mapping

private func keyCodeToCharacter(_ keyCode: CGKeyCode) -> String? {
    let keyCodeMap: [CGKeyCode: String] = [
        CGKeyCode(kVK_ANSI_A): "A", CGKeyCode(kVK_ANSI_B): "B", CGKeyCode(kVK_ANSI_C): "C",
        CGKeyCode(kVK_ANSI_D): "D", CGKeyCode(kVK_ANSI_E): "E", CGKeyCode(kVK_ANSI_F): "F",
        CGKeyCode(kVK_ANSI_G): "G", CGKeyCode(kVK_ANSI_H): "H", CGKeyCode(kVK_ANSI_I): "I",
        CGKeyCode(kVK_ANSI_J): "J", CGKeyCode(kVK_ANSI_K): "K", CGKeyCode(kVK_ANSI_L): "L",
        CGKeyCode(kVK_ANSI_M): "M", CGKeyCode(kVK_ANSI_N): "N", CGKeyCode(kVK_ANSI_O): "O",
        CGKeyCode(kVK_ANSI_P): "P", CGKeyCode(kVK_ANSI_Q): "Q", CGKeyCode(kVK_ANSI_R): "R",
        CGKeyCode(kVK_ANSI_S): "S", CGKeyCode(kVK_ANSI_T): "T", CGKeyCode(kVK_ANSI_U): "U",
        CGKeyCode(kVK_ANSI_V): "V", CGKeyCode(kVK_ANSI_W): "W", CGKeyCode(kVK_ANSI_X): "X",
        CGKeyCode(kVK_ANSI_Y): "Y", CGKeyCode(kVK_ANSI_Z): "Z",
        CGKeyCode(kVK_ANSI_0): "0", CGKeyCode(kVK_ANSI_1): "1", CGKeyCode(kVK_ANSI_2): "2",
        CGKeyCode(kVK_ANSI_3): "3", CGKeyCode(kVK_ANSI_4): "4", CGKeyCode(kVK_ANSI_5): "5",
        CGKeyCode(kVK_ANSI_6): "6", CGKeyCode(kVK_ANSI_7): "7", CGKeyCode(kVK_ANSI_8): "8",
        CGKeyCode(kVK_ANSI_9): "9",
        CGKeyCode(kVK_Space): "Space", CGKeyCode(kVK_Return): "Return", CGKeyCode(kVK_Tab): "Tab",
        CGKeyCode(kVK_Delete): "Delete", CGKeyCode(kVK_ForwardDelete): "Fwd Delete",
        CGKeyCode(kVK_LeftArrow): "←", CGKeyCode(kVK_RightArrow): "→",
        CGKeyCode(kVK_UpArrow): "↑", CGKeyCode(kVK_DownArrow): "↓"
    ]
    return keyCodeMap[keyCode]
}
