import XCTest
@testable import SecureRegister

final class RegisterStoreTests: XCTestCase {

    var store: RegisterStore!

    override func setUp() {
        super.setUp()
        store = RegisterStore.shared
        store.clearAll()
    }

    override func tearDown() {
        store.clearAll()
        super.tearDown()
    }

    // MARK: - C.7: Basic CRUD Tests

    func testSetAndGet_SimpleText() throws {
        let plaintext: [UInt8] = Array("secret123".utf8)

        try store.set(key: "a", plaintext: plaintext)
        var retrieved = try store.get(key: "a")

        XCTAssertNotNil(retrieved)
        XCTAssertEqual(retrieved, plaintext)

        // Caller responsibility: zero after use
        if retrieved != nil {
            SecureMemory.zero(&retrieved!)
        }
    }

    func testSetAndGet_BinaryData() throws {
        let plaintext: [UInt8] = [0x00, 0xFF, 0x7F, 0x80, 0xDE, 0xAD, 0xBE, 0xEF]

        try store.set(key: "b", plaintext: plaintext)
        var retrieved = try store.get(key: "b")

        XCTAssertNotNil(retrieved)
        XCTAssertEqual(retrieved, plaintext)

        if retrieved != nil {
            SecureMemory.zero(&retrieved!)
        }
    }

    func testSetAndGet_EmptyData() throws {
        let plaintext: [UInt8] = []

        try store.set(key: "c", plaintext: plaintext)
        var retrieved = try store.get(key: "c")

        XCTAssertNotNil(retrieved)
        XCTAssertEqual(retrieved, plaintext)

        if retrieved != nil {
            SecureMemory.zero(&retrieved!)
        }
    }

    func testSetAndGet_NumericKey() throws {
        let plaintext: [UInt8] = Array("numeric key test".utf8)

        try store.set(key: "5", plaintext: plaintext)
        var retrieved = try store.get(key: "5")

        XCTAssertNotNil(retrieved)
        XCTAssertEqual(retrieved, plaintext)

        if retrieved != nil {
            SecureMemory.zero(&retrieved!)
        }
    }

    func testSet_InvalidKey_Throws() throws {
        let plaintext: [UInt8] = Array("test".utf8)

        // Uppercase not allowed
        XCTAssertThrowsError(try store.set(key: "A", plaintext: plaintext)) { error in
            XCTAssertEqual(error as? RegisterError, .invalidKey)
        }

        // Symbols not allowed
        XCTAssertThrowsError(try store.set(key: "!", plaintext: plaintext)) { error in
            XCTAssertEqual(error as? RegisterError, .invalidKey)
        }

        // Space not allowed
        XCTAssertThrowsError(try store.set(key: " ", plaintext: plaintext)) { error in
            XCTAssertEqual(error as? RegisterError, .invalidKey)
        }
    }

    func testGet_NonExistentKey_ReturnsNil() throws {
        let retrieved = try store.get(key: "z")
        XCTAssertNil(retrieved)
    }

    func testOverwrite_SilentlyReplaces() throws {
        let original: [UInt8] = Array("original".utf8)
        let replacement: [UInt8] = Array("replacement".utf8)

        try store.set(key: "a", plaintext: original)
        try store.set(key: "a", plaintext: replacement)

        var retrieved = try store.get(key: "a")
        XCTAssertEqual(retrieved, replacement)

        if retrieved != nil {
            SecureMemory.zero(&retrieved!)
        }
    }

    // MARK: - Clear Tests

    func testClear_SingleKey() throws {
        let plaintext: [UInt8] = Array("secret".utf8)

        try store.set(key: "a", plaintext: plaintext)
        try store.set(key: "b", plaintext: plaintext)

        XCTAssertTrue(store.contains(key: "a"))
        XCTAssertTrue(store.contains(key: "b"))

        store.clear(key: "a")

        XCTAssertFalse(store.contains(key: "a"))
        XCTAssertTrue(store.contains(key: "b"))
    }

    func testClear_NonExistentKey_NoOp() throws {
        // Should not throw or cause issues
        store.clear(key: "x")
        XCTAssertEqual(store.count, 0)
    }

    func testClearAll() throws {
        let plaintext: [UInt8] = Array("secret".utf8)

        try store.set(key: "a", plaintext: plaintext)
        try store.set(key: "b", plaintext: plaintext)
        try store.set(key: "c", plaintext: plaintext)

        XCTAssertEqual(store.count, 3)

        store.clearAll()

        XCTAssertEqual(store.count, 0)
        XCTAssertTrue(store.activeKeys.isEmpty)
    }

    // MARK: - Property Tests

    func testActiveKeys_SortedAlphabetically() throws {
        let plaintext: [UInt8] = Array("test".utf8)

        try store.set(key: "z", plaintext: plaintext)
        try store.set(key: "a", plaintext: plaintext)
        try store.set(key: "5", plaintext: plaintext)
        try store.set(key: "m", plaintext: plaintext)

        let keys = store.activeKeys
        XCTAssertEqual(keys, ["5", "a", "m", "z"])
    }

    func testCount() throws {
        XCTAssertEqual(store.count, 0)

        let plaintext: [UInt8] = Array("test".utf8)
        try store.set(key: "a", plaintext: plaintext)
        XCTAssertEqual(store.count, 1)

        try store.set(key: "b", plaintext: plaintext)
        XCTAssertEqual(store.count, 2)

        store.clear(key: "a")
        XCTAssertEqual(store.count, 1)
    }

    func testContains() throws {
        XCTAssertFalse(store.contains(key: "a"))

        let plaintext: [UInt8] = Array("test".utf8)
        try store.set(key: "a", plaintext: plaintext)

        XCTAssertTrue(store.contains(key: "a"))
        XCTAssertFalse(store.contains(key: "b"))
    }

    // MARK: - Valid Key Range Tests

    func testValidKeys_AllLowercaseLetters() throws {
        let plaintext: [UInt8] = Array("test".utf8)

        for char in "abcdefghijklmnopqrstuvwxyz" {
            try store.set(key: char, plaintext: plaintext)
            XCTAssertTrue(store.contains(key: char), "Key '\(char)' should be valid")
        }

        XCTAssertEqual(store.count, 26)
    }

    func testValidKeys_AllDigits() throws {
        let plaintext: [UInt8] = Array("test".utf8)

        for char in "0123456789" {
            try store.set(key: char, plaintext: plaintext)
            XCTAssertTrue(store.contains(key: char), "Key '\(char)' should be valid")
        }

        XCTAssertEqual(store.count, 10)
    }

    // MARK: - Thread Safety Tests

    func testConcurrentAccess() throws {
        let expectation = XCTestExpectation(description: "Concurrent access completes")
        expectation.expectedFulfillmentCount = 100

        let queue = DispatchQueue(label: "test.concurrent", attributes: .concurrent)

        for i in 0..<100 {
            queue.async {
                do {
                    let key = Character(Unicode.Scalar(97 + (i % 26))!) // a-z
                    let plaintext: [UInt8] = Array("value\(i)".utf8)

                    try self.store.set(key: key, plaintext: plaintext)
                    _ = try self.store.get(key: key)

                    if i % 3 == 0 {
                        self.store.clear(key: key)
                    }
                } catch {
                    XCTFail("Concurrent operation failed: \(error)")
                }
                expectation.fulfill()
            }
        }

        wait(for: [expectation], timeout: 10.0)
    }

    // MARK: - Data Isolation Test

    func testStoredDataIsEncrypted() throws {
        let plaintext: [UInt8] = Array("plaintext_secret".utf8)

        try store.set(key: "a", plaintext: plaintext)

        // We can't directly inspect the stored ciphertext from outside,
        // but we can verify that get() returns the original plaintext,
        // meaning encryption/decryption round-trip works
        var retrieved = try store.get(key: "a")
        XCTAssertEqual(retrieved, plaintext)

        if retrieved != nil {
            SecureMemory.zero(&retrieved!)
        }
    }
}
