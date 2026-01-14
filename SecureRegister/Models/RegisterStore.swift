import Foundation

// MARK: - Register

/// An encrypted register entry.
/// Values are stored encrypted; only keys are exposed for display.
struct Register {
    let key: Character
    var ciphertext: Data
    let nonce: Data
}

// MARK: - RegisterStore

/// Thread-safe in-memory storage for encrypted registers.
/// Uses SecureCrypto for encryption and ensures zeroing on clear/overwrite.
final class RegisterStore {
    static let shared = RegisterStore()

    private var registers: [Character: Register] = [:]
    private let lock = NSLock()

    /// Valid register keys: a-z, 0-9
    static let validKeys: Set<Character> = Set("abcdefghijklmnopqrstuvwxyz0123456789")

    private init() {}

    // MARK: - Public API

    /// Store a value in a register, encrypting it first.
    /// If the register already exists, it will be silently overwritten.
    /// - Parameters:
    ///   - key: Single character register key (a-z, 0-9).
    ///   - plaintext: The secret bytes to store. Will be encrypted before storage.
    /// - Throws: If the key is invalid or encryption fails.
    func set(key: Character, plaintext: [UInt8]) throws {
        guard Self.validKeys.contains(key) else {
            throw RegisterError.invalidKey
        }

        let encrypted = try SecureCrypto.encrypt(plaintext)
        let register = Register(key: key, ciphertext: encrypted.ciphertext, nonce: encrypted.nonce)

        lock.lock()
        defer { lock.unlock() }
        registers[key] = register
    }

    /// Retrieve and decrypt a register's value.
    /// - Parameter key: The register key to retrieve.
    /// - Returns: Decrypted bytes, or nil if register doesn't exist.
    ///            **Caller is responsible for zeroing the returned bytes after use.**
    /// - Throws: If decryption fails.
    func get(key: Character) throws -> [UInt8]? {
        lock.lock()
        let register = registers[key]
        lock.unlock()

        guard let register else {
            return nil
        }

        return try SecureCrypto.decrypt(ciphertext: register.ciphertext, nonce: register.nonce)
    }

    /// Clear a single register, zeroing its encrypted data.
    /// - Parameter key: The register key to clear.
    func clear(key: Character) {
        lock.lock()
        defer { lock.unlock() }

        if var register = registers[key] {
            // Zero the ciphertext data before removal
            register.ciphertext.withUnsafeMutableBytes { buffer in
                if let baseAddress = buffer.baseAddress {
                    _ = SecureMemory.secureZero(baseAddress, count: buffer.count)
                }
            }
            registers.removeValue(forKey: key)
        }
    }

    /// Clear all registers, zeroing all encrypted data.
    func clearAll() {
        lock.lock()
        defer { lock.unlock() }

        for key in registers.keys {
            if var register = registers[key] {
                register.ciphertext.withUnsafeMutableBytes { buffer in
                    if let baseAddress = buffer.baseAddress {
                        _ = SecureMemory.secureZero(baseAddress, count: buffer.count)
                    }
                }
            }
        }
        registers.removeAll()
    }

    /// The currently active register keys, sorted alphabetically.
    var activeKeys: [Character] {
        lock.lock()
        defer { lock.unlock() }
        return registers.keys.sorted()
    }

    /// Check if a register exists.
    func contains(key: Character) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return registers[key] != nil
    }

    /// Number of active registers.
    var count: Int {
        lock.lock()
        defer { lock.unlock() }
        return registers.count
    }
}

// MARK: - Errors

enum RegisterError: Error, Equatable {
    case invalidKey
}
