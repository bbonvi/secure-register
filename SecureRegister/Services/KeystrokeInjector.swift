import Foundation
import Carbon
import ApplicationServices

// MARK: - KeystrokeInjector

/// Injects text as simulated keystrokes using CGEvent.
/// Converts UTF-8 bytes to keystrokes with appropriate modifiers.
final class KeystrokeInjector {

    // MARK: - Types

    /// Represents a key press with optional shift modifier.
    private struct KeyMapping {
        let keyCode: CGKeyCode
        let needsShift: Bool

        init(_ keyCode: Int, shift: Bool = false) {
            self.keyCode = CGKeyCode(keyCode)
            self.needsShift = shift
        }
    }

    // MARK: - Configuration

    /// Delay between keystrokes in seconds.
    static let interKeyDelay: TimeInterval = 0.005  // 5ms

    // MARK: - Character Mapping

    /// Maps ASCII characters to their CGKeyCode and shift state.
    /// Based on US ANSI keyboard layout.
    private static let characterToKey: [Character: KeyMapping] = {
        var map: [Character: KeyMapping] = [:]

        // Lowercase letters (a-z) - no shift
        map["a"] = KeyMapping(kVK_ANSI_A)
        map["b"] = KeyMapping(kVK_ANSI_B)
        map["c"] = KeyMapping(kVK_ANSI_C)
        map["d"] = KeyMapping(kVK_ANSI_D)
        map["e"] = KeyMapping(kVK_ANSI_E)
        map["f"] = KeyMapping(kVK_ANSI_F)
        map["g"] = KeyMapping(kVK_ANSI_G)
        map["h"] = KeyMapping(kVK_ANSI_H)
        map["i"] = KeyMapping(kVK_ANSI_I)
        map["j"] = KeyMapping(kVK_ANSI_J)
        map["k"] = KeyMapping(kVK_ANSI_K)
        map["l"] = KeyMapping(kVK_ANSI_L)
        map["m"] = KeyMapping(kVK_ANSI_M)
        map["n"] = KeyMapping(kVK_ANSI_N)
        map["o"] = KeyMapping(kVK_ANSI_O)
        map["p"] = KeyMapping(kVK_ANSI_P)
        map["q"] = KeyMapping(kVK_ANSI_Q)
        map["r"] = KeyMapping(kVK_ANSI_R)
        map["s"] = KeyMapping(kVK_ANSI_S)
        map["t"] = KeyMapping(kVK_ANSI_T)
        map["u"] = KeyMapping(kVK_ANSI_U)
        map["v"] = KeyMapping(kVK_ANSI_V)
        map["w"] = KeyMapping(kVK_ANSI_W)
        map["x"] = KeyMapping(kVK_ANSI_X)
        map["y"] = KeyMapping(kVK_ANSI_Y)
        map["z"] = KeyMapping(kVK_ANSI_Z)

        // Uppercase letters (A-Z) - with shift
        map["A"] = KeyMapping(kVK_ANSI_A, shift: true)
        map["B"] = KeyMapping(kVK_ANSI_B, shift: true)
        map["C"] = KeyMapping(kVK_ANSI_C, shift: true)
        map["D"] = KeyMapping(kVK_ANSI_D, shift: true)
        map["E"] = KeyMapping(kVK_ANSI_E, shift: true)
        map["F"] = KeyMapping(kVK_ANSI_F, shift: true)
        map["G"] = KeyMapping(kVK_ANSI_G, shift: true)
        map["H"] = KeyMapping(kVK_ANSI_H, shift: true)
        map["I"] = KeyMapping(kVK_ANSI_I, shift: true)
        map["J"] = KeyMapping(kVK_ANSI_J, shift: true)
        map["K"] = KeyMapping(kVK_ANSI_K, shift: true)
        map["L"] = KeyMapping(kVK_ANSI_L, shift: true)
        map["M"] = KeyMapping(kVK_ANSI_M, shift: true)
        map["N"] = KeyMapping(kVK_ANSI_N, shift: true)
        map["O"] = KeyMapping(kVK_ANSI_O, shift: true)
        map["P"] = KeyMapping(kVK_ANSI_P, shift: true)
        map["Q"] = KeyMapping(kVK_ANSI_Q, shift: true)
        map["R"] = KeyMapping(kVK_ANSI_R, shift: true)
        map["S"] = KeyMapping(kVK_ANSI_S, shift: true)
        map["T"] = KeyMapping(kVK_ANSI_T, shift: true)
        map["U"] = KeyMapping(kVK_ANSI_U, shift: true)
        map["V"] = KeyMapping(kVK_ANSI_V, shift: true)
        map["W"] = KeyMapping(kVK_ANSI_W, shift: true)
        map["X"] = KeyMapping(kVK_ANSI_X, shift: true)
        map["Y"] = KeyMapping(kVK_ANSI_Y, shift: true)
        map["Z"] = KeyMapping(kVK_ANSI_Z, shift: true)

        // Numbers (0-9) - no shift
        map["0"] = KeyMapping(kVK_ANSI_0)
        map["1"] = KeyMapping(kVK_ANSI_1)
        map["2"] = KeyMapping(kVK_ANSI_2)
        map["3"] = KeyMapping(kVK_ANSI_3)
        map["4"] = KeyMapping(kVK_ANSI_4)
        map["5"] = KeyMapping(kVK_ANSI_5)
        map["6"] = KeyMapping(kVK_ANSI_6)
        map["7"] = KeyMapping(kVK_ANSI_7)
        map["8"] = KeyMapping(kVK_ANSI_8)
        map["9"] = KeyMapping(kVK_ANSI_9)

        // Shifted number row symbols
        map["!"] = KeyMapping(kVK_ANSI_1, shift: true)
        map["@"] = KeyMapping(kVK_ANSI_2, shift: true)
        map["#"] = KeyMapping(kVK_ANSI_3, shift: true)
        map["$"] = KeyMapping(kVK_ANSI_4, shift: true)
        map["%"] = KeyMapping(kVK_ANSI_5, shift: true)
        map["^"] = KeyMapping(kVK_ANSI_6, shift: true)
        map["&"] = KeyMapping(kVK_ANSI_7, shift: true)
        map["*"] = KeyMapping(kVK_ANSI_8, shift: true)
        map["("] = KeyMapping(kVK_ANSI_9, shift: true)
        map[")"] = KeyMapping(kVK_ANSI_0, shift: true)

        // Punctuation and symbols (unshifted)
        map["-"] = KeyMapping(kVK_ANSI_Minus)
        map["="] = KeyMapping(kVK_ANSI_Equal)
        map["["] = KeyMapping(kVK_ANSI_LeftBracket)
        map["]"] = KeyMapping(kVK_ANSI_RightBracket)
        map["\\"] = KeyMapping(kVK_ANSI_Backslash)
        map[";"] = KeyMapping(kVK_ANSI_Semicolon)
        map["'"] = KeyMapping(kVK_ANSI_Quote)
        map["`"] = KeyMapping(kVK_ANSI_Grave)
        map[","] = KeyMapping(kVK_ANSI_Comma)
        map["."] = KeyMapping(kVK_ANSI_Period)
        map["/"] = KeyMapping(kVK_ANSI_Slash)

        // Punctuation and symbols (shifted)
        map["_"] = KeyMapping(kVK_ANSI_Minus, shift: true)
        map["+"] = KeyMapping(kVK_ANSI_Equal, shift: true)
        map["{"] = KeyMapping(kVK_ANSI_LeftBracket, shift: true)
        map["}"] = KeyMapping(kVK_ANSI_RightBracket, shift: true)
        map["|"] = KeyMapping(kVK_ANSI_Backslash, shift: true)
        map[":"] = KeyMapping(kVK_ANSI_Semicolon, shift: true)
        map["\""] = KeyMapping(kVK_ANSI_Quote, shift: true)
        map["~"] = KeyMapping(kVK_ANSI_Grave, shift: true)
        map["<"] = KeyMapping(kVK_ANSI_Comma, shift: true)
        map[">"] = KeyMapping(kVK_ANSI_Period, shift: true)
        map["?"] = KeyMapping(kVK_ANSI_Slash, shift: true)

        // Whitespace
        map[" "] = KeyMapping(kVK_Space)
        map["\t"] = KeyMapping(kVK_Tab)
        map["\n"] = KeyMapping(kVK_Return)
        map["\r"] = KeyMapping(kVK_Return)

        return map
    }()

    // MARK: - Public API

    /// Types the given bytes as keystrokes.
    /// Unsupported characters are silently skipped.
    ///
    /// - Parameters:
    ///   - bytes: UTF-8 encoded bytes to type
    ///   - completion: Called when typing completes (on main queue)
    static func type(_ bytes: [UInt8], completion: (() -> Void)? = nil) {
        guard !bytes.isEmpty else {
            completion?()
            return
        }

        // Convert bytes to string
        guard let text = String(bytes: bytes, encoding: .utf8) else {
            completion?()
            return
        }

        typeText(text, completion: completion)
    }

    /// Types the given string as keystrokes.
    /// Unsupported characters are silently skipped.
    ///
    /// - Parameters:
    ///   - text: String to type
    ///   - completion: Called when typing completes (on main queue)
    static func typeText(_ text: String, completion: (() -> Void)? = nil) {
        let characters = Array(text)
        guard !characters.isEmpty else {
            completion?()
            return
        }

        typeCharacters(characters, index: 0, completion: completion)
    }

    // MARK: - Private Implementation

    /// Recursively types characters with delay between each.
    private static func typeCharacters(
        _ characters: [Character],
        index: Int,
        completion: (() -> Void)?
    ) {
        guard index < characters.count else {
            DispatchQueue.main.async {
                completion?()
            }
            return
        }

        let char = characters[index]

        // Type the character (or skip if unsupported)
        typeCharacter(char)

        // Schedule next character with delay
        DispatchQueue.main.asyncAfter(deadline: .now() + interKeyDelay) {
            typeCharacters(characters, index: index + 1, completion: completion)
        }
    }

    /// Types a single character using CGEvent.
    private static func typeCharacter(_ char: Character) {
        guard let mapping = characterToKey[char] else {
            // Unsupported character - silently skip per spec
            return
        }

        let source = CGEventSource(stateID: .hidSystemState)

        // Create keyDown event
        guard let keyDown = CGEvent(keyboardEventSource: source, virtualKey: mapping.keyCode, keyDown: true) else {
            return
        }

        // Create keyUp event
        guard let keyUp = CGEvent(keyboardEventSource: source, virtualKey: mapping.keyCode, keyDown: false) else {
            return
        }

        // Apply shift modifier if needed
        if mapping.needsShift {
            keyDown.flags = .maskShift
            keyUp.flags = .maskShift
        }

        // Post events
        keyDown.post(tap: .cghidEventTap)
        keyUp.post(tap: .cghidEventTap)
    }
}
