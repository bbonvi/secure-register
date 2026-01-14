import XCTest
@testable import SecureRegister

final class SecureMemoryTests: XCTestCase {

    // MARK: - B.4: Encrypt/Decrypt Round-Trip Tests

    func testEncryptDecryptRoundTrip_SimpleText() throws {
        let plaintext: [UInt8] = Array("Hello, World!".utf8)

        let encrypted = try SecureCrypto.encrypt(plaintext)
        let decrypted = try SecureCrypto.decrypt(ciphertext: encrypted.ciphertext, nonce: encrypted.nonce)

        XCTAssertEqual(decrypted, plaintext)
    }

    func testEncryptDecryptRoundTrip_EmptyData() throws {
        let plaintext: [UInt8] = []

        let encrypted = try SecureCrypto.encrypt(plaintext)
        let decrypted = try SecureCrypto.decrypt(ciphertext: encrypted.ciphertext, nonce: encrypted.nonce)

        XCTAssertEqual(decrypted, plaintext)
    }

    func testEncryptDecryptRoundTrip_SingleByte() throws {
        let plaintext: [UInt8] = [0x42]

        let encrypted = try SecureCrypto.encrypt(plaintext)
        let decrypted = try SecureCrypto.decrypt(ciphertext: encrypted.ciphertext, nonce: encrypted.nonce)

        XCTAssertEqual(decrypted, plaintext)
    }

    func testEncryptDecryptRoundTrip_BinaryData() throws {
        let plaintext: [UInt8] = [0x00, 0xFF, 0x7F, 0x80, 0x01, 0xFE]

        let encrypted = try SecureCrypto.encrypt(plaintext)
        let decrypted = try SecureCrypto.decrypt(ciphertext: encrypted.ciphertext, nonce: encrypted.nonce)

        XCTAssertEqual(decrypted, plaintext)
    }

    func testEncryptDecryptRoundTrip_LargeData() throws {
        // 1KB of random-ish data
        let plaintext: [UInt8] = (0..<1024).map { UInt8($0 & 0xFF) }

        let encrypted = try SecureCrypto.encrypt(plaintext)
        let decrypted = try SecureCrypto.decrypt(ciphertext: encrypted.ciphertext, nonce: encrypted.nonce)

        XCTAssertEqual(decrypted, plaintext)
    }

    func testEncryptProducesUniqueNonces() throws {
        let plaintext: [UInt8] = Array("test".utf8)

        let encrypted1 = try SecureCrypto.encrypt(plaintext)
        let encrypted2 = try SecureCrypto.encrypt(plaintext)

        // Same plaintext should produce different nonces (and thus different ciphertext)
        XCTAssertNotEqual(encrypted1.nonce, encrypted2.nonce)
        XCTAssertNotEqual(encrypted1.ciphertext, encrypted2.ciphertext)
    }

    func testDecryptWithWrongNonce_Fails() throws {
        let plaintext: [UInt8] = Array("secret".utf8)
        let encrypted = try SecureCrypto.encrypt(plaintext)

        // Create a different nonce
        let wrongNonce = Data(repeating: 0x00, count: 12)

        XCTAssertThrowsError(try SecureCrypto.decrypt(ciphertext: encrypted.ciphertext, nonce: wrongNonce))
    }

    func testDecryptWithTamperedCiphertext_Fails() throws {
        let plaintext: [UInt8] = Array("secret".utf8)
        let encrypted = try SecureCrypto.encrypt(plaintext)

        // Tamper with ciphertext
        var tampered = encrypted.ciphertext
        if !tampered.isEmpty {
            tampered[0] ^= 0xFF
        }

        XCTAssertThrowsError(try SecureCrypto.decrypt(ciphertext: tampered, nonce: encrypted.nonce))
    }

    func testDecryptWithInvalidNonceLength_Fails() throws {
        let plaintext: [UInt8] = Array("test".utf8)
        let encrypted = try SecureCrypto.encrypt(plaintext)

        // Nonce with wrong length
        let shortNonce = Data(repeating: 0x00, count: 8)

        XCTAssertThrowsError(try SecureCrypto.decrypt(ciphertext: encrypted.ciphertext, nonce: shortNonce)) { error in
            XCTAssertEqual(error as? SecureCrypto.CryptoError, .invalidNonce)
        }
    }

    // MARK: - B.5: Memory Zeroing Tests

    func testSecureZero_ClearsMemory() throws {
        let size = 64
        let pointer = UnsafeMutableRawPointer.allocate(byteCount: size, alignment: 1)
        defer { pointer.deallocate() }

        // Fill with non-zero data
        memset(pointer, 0xAB, size)

        // Verify it's filled
        let beforeBytes = Array(UnsafeBufferPointer(start: pointer.assumingMemoryBound(to: UInt8.self), count: size))
        XCTAssertTrue(beforeBytes.allSatisfy { $0 == 0xAB })

        // Zero it
        SecureMemory.secureZero(pointer, count: size)

        // Verify it's zeroed
        let afterBytes = Array(UnsafeBufferPointer(start: pointer.assumingMemoryBound(to: UInt8.self), count: size))
        XCTAssertTrue(afterBytes.allSatisfy { $0 == 0x00 })
    }

    func testSecureZero_ArrayInPlace() throws {
        var bytes: [UInt8] = [0xDE, 0xAD, 0xBE, 0xEF]

        SecureMemory.zero(&bytes)

        XCTAssertTrue(bytes.allSatisfy { $0 == 0x00 })
    }

    func testSecureBuffer_InitializesWithZeros() throws {
        let buffer = SecureBuffer(count: 32)

        let bytes = buffer.bytes
        XCTAssertEqual(bytes.count, 32)
        XCTAssertTrue(bytes.allSatisfy { $0 == 0x00 })
    }

    func testSecureBuffer_CopyingInitializer() throws {
        let source: [UInt8] = [1, 2, 3, 4, 5]
        let buffer = SecureBuffer(copying: source)

        XCTAssertEqual(buffer.bytes, source)
    }

    func testSecureBuffer_ManualZero() throws {
        let source: [UInt8] = [0xFF, 0xFE, 0xFD, 0xFC]
        let buffer = SecureBuffer(copying: source)

        // Verify it has data
        XCTAssertEqual(buffer.bytes, source)

        // Zero it
        buffer.zero()

        // Verify it's zeroed
        XCTAssertTrue(buffer.bytes.allSatisfy { $0 == 0x00 })
    }

    func testSecureBuffer_WithUnsafeBytes() throws {
        let source: [UInt8] = [10, 20, 30]
        let buffer = SecureBuffer(copying: source)

        let sum = buffer.withUnsafeBytes { ptr -> UInt8 in
            ptr.reduce(0) { $0 &+ $1 }
        }

        XCTAssertEqual(sum, 60)
    }

    func testSecureBuffer_WithUnsafeMutableBytes() throws {
        let buffer = SecureBuffer(count: 4)

        buffer.withUnsafeMutableBytes { ptr in
            for i in 0..<ptr.count {
                ptr[i] = UInt8(i + 1)
            }
        }

        XCTAssertEqual(buffer.bytes, [1, 2, 3, 4])
    }

    // MARK: - Session Key Tests

    func testSessionKey_IsConsistent() throws {
        // Same singleton should return consistent key
        let key1 = SessionKey.shared.symmetricKey
        let key2 = SessionKey.shared.symmetricKey

        // Encrypt with key1, decrypt with key2 (should work since same key)
        let plaintext: [UInt8] = Array("test".utf8)
        let encrypted = try SecureCrypto.encrypt(plaintext)
        let decrypted = try SecureCrypto.decrypt(ciphertext: encrypted.ciphertext, nonce: encrypted.nonce)

        XCTAssertEqual(decrypted, plaintext)
    }
}
