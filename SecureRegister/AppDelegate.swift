import AppKit
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private var menu: NSMenu!

    func applicationDidFinishLaunching(_ notification: Notification) {
        setupMenuBar()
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
    }

    func rebuildMenu() {
        menu.removeAllItems()

        let registersItem = NSMenuItem(title: "No registers set", action: nil, keyEquivalent: "")
        registersItem.isEnabled = false
        menu.addItem(registersItem)

        menu.addItem(NSMenuItem.separator())

        let clearSubmenu = NSMenu()
        let clearItem = NSMenuItem(title: "Clear Register", action: nil, keyEquivalent: "")
        clearItem.submenu = clearSubmenu
        clearItem.isEnabled = false
        menu.addItem(clearItem)

        let clearAllItem = NSMenuItem(title: "Clear All Registers", action: #selector(clearAllRegisters), keyEquivalent: "")
        clearAllItem.target = self
        clearAllItem.isEnabled = false
        menu.addItem(clearAllItem)

        menu.addItem(NSMenuItem.separator())

        let prefsItem = NSMenuItem(title: "Preferences...", action: #selector(openPreferences), keyEquivalent: ",")
        prefsItem.target = self
        menu.addItem(prefsItem)

        menu.addItem(NSMenuItem.separator())

        let quitItem = NSMenuItem(title: "Quit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        menu.addItem(quitItem)
    }

    @objc private func clearAllRegisters() {
        // Will be implemented in Section C
    }

    @objc private func openPreferences() {
        // Will be implemented in Section H
    }
}
