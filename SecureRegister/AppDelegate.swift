import AppKit
import SwiftUI
import ApplicationServices

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private var menu: NSMenu!
    private var permissionWasDenied = false
    private var hotkeyManager: HotkeyManager?
    private var registerPanel: RegisterInputPanelController?
    private var preferencesWindowController: PreferencesWindowController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        setupMenuBar()
        checkAccessibilityPermission()
        setupHotkeys()
        setupNotifications()
    }

    private func setupNotifications() {
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(shortcutConfigDidChange),
            name: .shortcutConfigDidChange,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(menuBarVisibilityDidChange),
            name: .menuBarVisibilityDidChange,
            object: nil
        )
    }

    @objc private func shortcutConfigDidChange() {
        hotkeyManager?.reloadConfig()
    }

    @objc private func menuBarVisibilityDidChange() {
        let hideMenuBar = UserDefaults.standard.bool(forKey: "HideMenuBar")
        statusItem.isVisible = !hideMenuBar
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        openPreferences()
        return true
    }

    // MARK: - Hotkey Setup

    private func setupHotkeys() {
        let trusted = AXIsProcessTrusted()
        NSLog("🔑 [SecureRegister] AXIsProcessTrusted: \(trusted)")

        guard trusted else {
            NSLog("🔑 [SecureRegister] Accessibility NOT granted - hotkeys disabled")
            return
        }

        hotkeyManager = HotkeyManager()
        hotkeyManager?.delegate = self

        let started = hotkeyManager?.start() ?? false
        NSLog("🔑 [SecureRegister] HotkeyManager.start() returned: \(started)")

        if !started {
            NSLog("🔑 [SecureRegister] Failed to start hotkey manager!")
            hotkeyManager = nil
        } else {
            NSLog("🔑 [SecureRegister] Hotkeys active! Press ⌃⌥⇧⌘C to test")
        }
    }

    // MARK: - Permission Checking

    private func checkAccessibilityPermission() {
        guard !AXIsProcessTrusted() else { return }
        permissionWasDenied = true
        showAccessibilityAlert()
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        guard permissionWasDenied, AXIsProcessTrusted() else { return }
        permissionWasDenied = false
        setupHotkeys()
    }

    private func showAccessibilityAlert() {
        let alert = NSAlert()
        alert.messageText = "Accessibility Permission Required"
        alert.informativeText = """
            Secure Register needs Accessibility access to capture global hotkeys \
            and type your stored secrets into other applications.

            Please enable Accessibility for Secure Register in System Settings.
            """
        alert.alertStyle = .warning
        alert.addButton(withTitle: "Open System Settings")
        alert.addButton(withTitle: "Later")

        let response = alert.runModal()
        if response == .alertFirstButtonReturn {
            openAccessibilitySettings()
        }
    }

    private func openAccessibilitySettings() {
        let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!
        NSWorkspace.shared.open(url)
    }

    private func setupMenuBar() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)

        if let button = statusItem.button {
            button.image = NSImage(systemSymbolName: "key.fill", accessibilityDescription: "Secure Register")
            button.image?.isTemplate = true
        }

        menu = NSMenu()
        rebuildMenu()
        statusItem.menu = menu

        // Apply saved menu bar visibility setting
        let hideMenuBar = UserDefaults.standard.bool(forKey: "HideMenuBar")
        statusItem.isVisible = !hideMenuBar
    }

    func rebuildMenu() {
        menu.removeAllItems()

        // Active registers display
        let activeKeys = RegisterStore.shared.activeKeys
        let registersItem: NSMenuItem
        if activeKeys.isEmpty {
            registersItem = NSMenuItem(title: "No registers set", action: nil, keyEquivalent: "")
        } else {
            let keysList = activeKeys.map { String($0) }.joined(separator: ", ")
            registersItem = NSMenuItem(title: "Registers: \(keysList)", action: nil, keyEquivalent: "")
        }
        registersItem.isEnabled = false
        menu.addItem(registersItem)

        menu.addItem(NSMenuItem.separator())

        // Clear Register submenu
        let clearSubmenu = NSMenu()
        for key in activeKeys {
            let item = NSMenuItem(title: String(key), action: #selector(clearRegister(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = key
            clearSubmenu.addItem(item)
        }
        let clearItem = NSMenuItem(title: "Clear Register", action: nil, keyEquivalent: "")
        clearItem.submenu = clearSubmenu
        clearItem.isEnabled = !activeKeys.isEmpty
        menu.addItem(clearItem)

        // Clear All Registers
        let clearAllItem = NSMenuItem(title: "Clear All Registers", action: #selector(clearAllRegisters), keyEquivalent: "")
        clearAllItem.target = self
        clearAllItem.isEnabled = !activeKeys.isEmpty
        menu.addItem(clearAllItem)

        menu.addItem(NSMenuItem.separator())

        // Preferences
        let prefsItem = NSMenuItem(title: "Preferences...", action: #selector(openPreferences), keyEquivalent: ",")
        prefsItem.target = self
        menu.addItem(prefsItem)

        menu.addItem(NSMenuItem.separator())

        let quitItem = NSMenuItem(title: "Quit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        menu.addItem(quitItem)
    }

    @objc private func clearRegister(_ sender: NSMenuItem) {
        guard let key = sender.representedObject as? Character else { return }
        RegisterStore.shared.clear(key: key)
        rebuildMenu()
    }

    @objc private func clearAllRegisters() {
        RegisterStore.shared.clearAll()
        rebuildMenu()
    }

    @objc private func openPreferences() {
        if preferencesWindowController == nil {
            preferencesWindowController = PreferencesWindowController()
        }
        preferencesWindowController?.show()
    }
}

// MARK: - HotkeyManagerDelegate

extension AppDelegate: HotkeyManagerDelegate {
    func hotkeyManagerDidTriggerRegisterMode(_ manager: HotkeyManager) {
        // Dismiss any existing panel first
        registerPanel?.dismiss()

        // Create and show new panel
        registerPanel = RegisterInputPanelController()
        registerPanel?.show { [weak self] in
            // Refresh menu on dismiss (register may have been added)
            self?.rebuildMenu()
        }
    }

    func hotkeyManager(_ manager: HotkeyManager, didTriggerRecallForKey key: Character) {
        // Get decrypted register value
        guard var plaintext = try? RegisterStore.shared.get(key: key) else {
            // Empty register or decryption failed: silent no-op per spec
            return
        }

        // Inject keystrokes, then zero the plaintext
        KeystrokeInjector.type(plaintext) {
            // Zero plaintext after injection completes (caller responsibility)
            plaintext.withUnsafeMutableBytes { buffer in
                if let baseAddress = buffer.baseAddress {
                    _ = SecureMemory.secureZero(baseAddress, count: buffer.count)
                }
            }
            // Clear the array reference
            plaintext = []
        }
    }
}
