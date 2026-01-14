import Foundation
import CryptoKit
import Darwin

// MARK: - SecureBuffer

/// A buffer that pins memory with mlock() and zeros on deallocation.
/// Use this for any sensitive data that should never be swapped to disk.
final class SecureBuffer {
    private let pointer: UnsafeMutableRawPointer
    let count: Int
    private var isLocked: Bool = false

    /// Initialize a secure buffer with the given size.
    /// Memory is allocated, locked (mlock), and zeroed.
    init(count: Int) {
        self.count = count
        self.pointer = UnsafeMutableRawPointer.allocate(byteCount: count, alignment: MemoryLayout<UInt8>.alignment)

        // Zero the memory initially
        memset(pointer, 0, count)

        // Lock memory to prevent swapping to disk
        if mlock(pointer, count) == 0 {
            isLocked = true
        }
    }

    /// Initialize a secure buffer by copying from existing bytes.
    convenience init(copying bytes: [UInt8]) {
        self.init(count: bytes.count)
        bytes.withUnsafeBytes { source in
            pointer.copyMemory(from: source.baseAddress!, byteCount: bytes.count)
        }
    }

    deinit {
        // Zero memory before deallocation using memset_s equivalent
        // Darwin's memset_s prevents compiler optimization from removing the call
        _ = SecureMemory.secureZero(pointer, count: count)

        // Unlock memory if it was locked
        if isLocked {
            munlock(pointer, count)
        }

        pointer.deallocate()
    }

    /// Access the underlying bytes (read-only).
    var bytes: [UInt8] {
        Array(UnsafeBufferPointer(start: pointer.assumingMemoryBound(to: UInt8.self), count: count))
    }

    /// Provide scoped access to the raw buffer pointer.
    func withUnsafeBytes<T>(_ body: (UnsafeRawBufferPointer) throws -> T) rethrows -> T {
        try body(UnsafeRawBufferPointer(start: pointer, count: count))
    }

    /// Provide scoped mutable access to the buffer.
    func withUnsafeMutableBytes<T>(_ body: (UnsafeMutableRawBufferPointer) throws -> T) rethrows -> T {
        try body(UnsafeMutableRawBufferPointer(start: pointer, count: count))
    }

    /// Manually zero the buffer contents (e.g., before reuse).
    func zero() {
        _ = SecureMemory.secureZero(pointer, count: count)
    }
}

// MARK: - SecureMemory Utilities

enum SecureMemory {
    /// Securely zero memory using volatile write that compiler cannot optimize away.
    @discardableResult
    static func secureZero(_ pointer: UnsafeMutableRawPointer, count: Int) -> Int32 {
        // Use Darwin's memset_s which is guaranteed not to be optimized away
        return Darwin.memset_s(pointer, count, 0, count)
    }

    /// Zero an array of bytes in place.
    static func zero(_ bytes: inout [UInt8]) {
        bytes.withUnsafeMutableBytes { buffer in
            if let baseAddress = buffer.baseAddress {
                _ = secureZero(baseAddress, count: buffer.count)
            }
        }
    }
}

// MARK: - SessionKey

/// Manages the ephemeral 256-bit encryption key for this session.
/// The key is generated once at launch and stored in mlock'd memory.
final class SessionKey {
    static let shared = SessionKey()

    private let keyBuffer: SecureBuffer
    private let keySize = 32 // 256 bits

    private init() {
        keyBuffer = SecureBuffer(count: keySize)
        generateKey()
    }

    private func generateKey() {
        var keyBytes = [UInt8](repeating: 0, count: keySize)
        defer { SecureMemory.zero(&keyBytes) }

        let status = SecRandomCopyBytes(kSecRandomDefault, keySize, &keyBytes)
        guard status == errSecSuccess else {
            fatalError("Failed to generate secure random key: \(status)")
        }

        keyBuffer.withUnsafeMutableBytes { buffer in
            keyBytes.withUnsafeBytes { source in
                buffer.copyMemory(from: source)
            }
        }
    }

    /// Access the symmetric key for CryptoKit operations.
    var symmetricKey: SymmetricKey {
        keyBuffer.withUnsafeBytes { buffer in
            SymmetricKey(data: buffer)
        }
    }
}

// MARK: - SecureCrypto

/// AES-256-GCM encryption/decryption using the session key.
enum SecureCrypto {

    /// Encrypted payload containing ciphertext and nonce.
    struct EncryptedData {
        let ciphertext: Data
        let nonce: Data
    }

    /// Encrypt plaintext bytes using AES-256-GCM.
    /// - Parameter plaintext: The bytes to encrypt.
    /// - Returns: Encrypted payload with ciphertext and nonce.
    static func encrypt(_ plaintext: [UInt8]) throws -> EncryptedData {
        let nonce = AES.GCM.Nonce()
        let sealedBox = try AES.GCM.seal(plaintext, using: SessionKey.shared.symmetricKey, nonce: nonce)

        guard let combined = sealedBox.combined else {
            throw CryptoError.encryptionFailed
        }

        // combined = nonce (12 bytes) + ciphertext + tag (16 bytes)
        // We store nonce separately for clarity
        let nonceData = Data(nonce)
        let ciphertextWithTag = combined.dropFirst(12) // Remove nonce prefix

        return EncryptedData(ciphertext: Data(ciphertextWithTag), nonce: nonceData)
    }

    /// Decrypt ciphertext using AES-256-GCM.
    /// - Parameters:
    ///   - ciphertext: The encrypted data (includes authentication tag).
    ///   - nonce: The nonce used during encryption.
    /// - Returns: Decrypted bytes. Caller is responsible for zeroing after use.
    static func decrypt(ciphertext: Data, nonce: Data) throws -> [UInt8] {
        guard nonce.count == 12 else {
            throw CryptoError.invalidNonce
        }

        // Validate nonce format (throws if invalid)
        _ = try AES.GCM.Nonce(data: nonce)

        // Reconstruct the combined format: nonce + ciphertext + tag
        var combined = Data(nonce)
        combined.append(ciphertext)

        let sealedBox = try AES.GCM.SealedBox(combined: combined)
        let decrypted = try AES.GCM.open(sealedBox, using: SessionKey.shared.symmetricKey)

        return Array(decrypted)
    }

    enum CryptoError: Error {
        case encryptionFailed
        case invalidNonce
        case decryptionFailed
    }
}
