import AppKit
import Carbon.HIToolbox
import SwiftUI

// MARK: - Custom Panel (allows keyboard focus for borderless window)

private class KeyablePanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { true }
}

// MARK: - Panel State

private enum PanelPhase {
    case selectKey
    case enterValue(Character)
}

// MARK: - RegisterInputPanelController

/// Controller for the HUD-style register input panel.
/// Manages the two-phase flow: key selection → value entry.
final class RegisterInputPanelController {
    private var panel: NSPanel?
    private var hostingView: NSHostingView<AnyView>?
    private var phase: PanelPhase = .selectKey
    private var keyMonitor: Any?
    private var valueText: String = ""
    private var onDismiss: (() -> Void)?
    private var previousApp: NSRunningApplication?

    // Valid register keys (a-z, 0-9)
    private static let validKeys: Set<Character> = Set("abcdefghijklmnopqrstuvwxyz0123456789")

    // MARK: - Public Interface

    /// Show the registration panel centered on the active screen.
    /// - Parameter onDismiss: Called when the panel is dismissed (for any reason).
    func show(onDismiss: (() -> Void)? = nil) {
        guard panel == nil else { return }

        // Capture the currently active app before we steal focus
        previousApp = NSWorkspace.shared.frontmostApplication

        self.onDismiss = onDismiss
        phase = .selectKey
        valueText = ""

        createPanel()
        updateContent()
        centerOnScreen()
        setupKeyMonitor()

        panel?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    /// Dismiss the panel without saving.
    func dismiss() {
        teardownKeyMonitor()
        DisableSecureEventInput()

        panel?.orderOut(nil)
        panel = nil
        hostingView = nil

        // Restore focus to the previously active application
        if let app = previousApp, app.bundleIdentifier != Bundle.main.bundleIdentifier {
            app.activate()
        }
        previousApp = nil

        onDismiss?()
        onDismiss = nil
    }

    // MARK: - Panel Setup

    private func createPanel() {
        let contentRect = NSRect(x: 0, y: 0, width: 280, height: 100)

        panel = KeyablePanel(
            contentRect: contentRect,
            styleMask: [.borderless, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )

        guard let panel = panel else { return }

        // Configure panel appearance
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = true
        panel.isMovableByWindowBackground = true
        panel.hidesOnDeactivate = false

        // Vibrancy effect view as background
        let visualEffect = NSVisualEffectView(frame: contentRect)
        visualEffect.material = .hudWindow
        visualEffect.blendingMode = .behindWindow
        visualEffect.state = .active
        visualEffect.wantsLayer = true
        visualEffect.layer?.cornerRadius = 12
        visualEffect.layer?.masksToBounds = true

        panel.contentView = visualEffect

        // Handle focus loss
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(windowDidResignKey(_:)),
            name: NSWindow.didResignKeyNotification,
            object: panel
        )
    }

    private func centerOnScreen() {
        guard let panel = panel else { return }
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }

        let screenFrame = screen.visibleFrame
        let panelSize = panel.frame.size
        let x = screenFrame.midX - panelSize.width / 2
        let y = screenFrame.midY - panelSize.height / 2

        panel.setFrameOrigin(NSPoint(x: x, y: y))
    }

    // MARK: - Content Updates

    private func updateContent() {
        guard let panel = panel,
              let visualEffect = panel.contentView as? NSVisualEffectView else { return }

        let view: AnyView

        switch phase {
        case .selectKey:
            view = AnyView(KeySelectionView())

        case .enterValue(let key):
            view = AnyView(ValueEntryView(
                registerKey: key,
                text: Binding(
                    get: { [weak self] in self?.valueText ?? "" },
                    set: { [weak self] in self?.valueText = $0 }
                ),
                onSubmit: { [weak self] in self?.saveAndDismiss() },
                onCancel: { [weak self] in self?.dismiss() }
            ))
        }

        if hostingView == nil {
            hostingView = NSHostingView(rootView: view)
            hostingView?.translatesAutoresizingMaskIntoConstraints = false
            visualEffect.addSubview(hostingView!)

            NSLayoutConstraint.activate([
                hostingView!.topAnchor.constraint(equalTo: visualEffect.topAnchor),
                hostingView!.bottomAnchor.constraint(equalTo: visualEffect.bottomAnchor),
                hostingView!.leadingAnchor.constraint(equalTo: visualEffect.leadingAnchor),
                hostingView!.trailingAnchor.constraint(equalTo: visualEffect.trailingAnchor)
            ])
        } else {
            hostingView?.rootView = view
        }
    }

    // MARK: - Keyboard Handling

    private func setupKeyMonitor() {
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown]) { [weak self] event in
            guard let self = self else { return event }
            return self.handleKeyEvent(event) ? nil : event
        }
    }

    private func teardownKeyMonitor() {
        if let monitor = keyMonitor {
            NSEvent.removeMonitor(monitor)
            keyMonitor = nil
        }
    }

    /// Returns true if the event was handled (should be consumed).
    private func handleKeyEvent(_ event: NSEvent) -> Bool {
        // Escape always dismisses
        if event.keyCode == UInt16(kVK_Escape) {
            dismiss()
            return true
        }

        switch phase {
        case .selectKey:
            // Check if this is a valid register key
            guard let chars = event.charactersIgnoringModifiers?.lowercased(),
                  let char = chars.first,
                  Self.validKeys.contains(char) else {
                return false
            }

            // Transition to value entry phase
            transitionToValueEntry(key: char)
            return true

        case .enterValue:
            // Let SwiftUI handle input (except Escape, handled above)
            return false
        }
    }

    private func transitionToValueEntry(key: Character) {
        phase = .enterValue(key)
        valueText = ""

        // Enable secure input mode to prevent keyloggers
        EnableSecureEventInput()

        updateContent()

        // Resize panel for value entry
        resizePanel(width: 320, height: 120)

        // Force panel to accept keyboard focus for SecureField
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in
            guard let panel = self?.panel else { return }
            NSApp.activate(ignoringOtherApps: true)
            panel.makeKeyAndOrderFront(nil)
        }
    }

    private func resizePanel(width: CGFloat, height: CGFloat) {
        guard let panel = panel else { return }

        var frame = panel.frame
        let centerX = frame.midX
        let centerY = frame.midY

        frame.size = NSSize(width: width, height: height)
        frame.origin.x = centerX - width / 2
        frame.origin.y = centerY - height / 2

        panel.setFrame(frame, display: true, animate: true)
    }

    // MARK: - Save Logic

    private func saveAndDismiss() {
        guard case .enterValue(let key) = phase else { return }
        guard !valueText.isEmpty else {
            dismiss()
            return
        }

        // Convert string to bytes for secure storage
        var plaintext = Array(valueText.utf8)
        defer {
            // Zero the plaintext array after storing
            SecureMemory.zero(&plaintext)
        }

        // Store in register (overwrites silently per spec)
        do {
            try RegisterStore.shared.set(key: key, plaintext: plaintext)
        } catch {
            // Silent failure per spec
        }

        // Clear the text field value
        valueText = ""

        dismiss()
    }

    // MARK: - Focus Loss Handling

    @objc private func windowDidResignKey(_ notification: Notification) {
        dismiss()
    }

    deinit {
        teardownKeyMonitor()
        NotificationCenter.default.removeObserver(self)
    }
}

// MARK: - SwiftUI Views

private struct KeySelectionView: View {
    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "keyboard")
                .font(.system(size: 28, weight: .light))
                .foregroundColor(.secondary)

            Text("Press register key")
                .font(.system(size: 16, weight: .medium))

            Text("a-z, 0-9")
                .font(.system(size: 12))
                .foregroundColor(.secondary)
        }
        .frame(width: 280, height: 100)
    }
}

private struct ValueEntryView: View {
    let registerKey: Character
    @Binding var text: String
    let onSubmit: () -> Void
    let onCancel: () -> Void

    @FocusState private var isFocused: Bool

    var body: some View {
        VStack(spacing: 16) {
            HStack(spacing: 6) {
                Text("Register")
                    .foregroundColor(.secondary)

                Text(String(registerKey).uppercased())
                    .fontWeight(.semibold)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2)
                    .background(Color.accentColor.opacity(0.2))
                    .cornerRadius(4)
            }
            .font(.system(size: 14))

            SecureField("Enter value...", text: $text)
                .textFieldStyle(.plain)
                .font(.system(size: 16))
                .padding(10)
                .background(Color(nsColor: .textBackgroundColor).opacity(0.5))
                .cornerRadius(8)
                .focused($isFocused)
                .onSubmit(onSubmit)
                .onExitCommand(perform: onCancel)

            Text("Press Enter to save, Esc to cancel")
                .font(.system(size: 11))
                .foregroundColor(.secondary)
        }
        .padding(20)
        .frame(width: 320, height: 120)
        .onAppear {
            // Focus the secure field after a short delay for animation
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                isFocused = true
            }
        }
    }
}
