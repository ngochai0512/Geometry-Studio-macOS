// A minimal ZIP container: inspect, read and write archives, stored or deflated.
//
// Both the app's .gso sketch and the GeoGebra .ggb interchange are ZIP files,
// so this type needs enough of the container to identify an archive without
// expanding it, read the entries it needs, and write deterministic bytes.

import Compression
import Foundation

enum ZipArchive {
    /// One named file inside the archive.
    struct Entry {
        var name: String
        var data: Data
    }

    /// One central-directory record, read without expanding the payload.
    struct IndexEntry {
        var name: String
        var method: UInt16
        var checksum: UInt32
        var compressedSize: Int
        var uncompressedSize: Int
        var localOffset: Int
    }

    enum Failure: LocalizedError, Equatable {
        case notAnArchive
        case unsupportedCompression(UInt16)
        case unsupportedZip64
        case corruptArchive(String)
        case invalidEntryName(String)
        case duplicateEntry(String)
        case tooLarge(String)
        case tooLargeArchive
        case tooManyEntries
        case encryptedEntry(String)

        var errorDescription: String? {
            switch self {
            case .notAnArchive:
                return String(localized: "This file is not a readable archive.")
            case .unsupportedCompression(let method):
                return String(format: String(localized: "The archive uses compression method %lld, which this build cannot read."),
                              Int(method))
            case .unsupportedZip64:
                return String(localized: "This archive uses ZIP64 or multiple disks, which this build cannot read.")
            case .corruptArchive(let detail):
                return String(format: String(localized: "The archive is damaged: %@."), detail)
            case .invalidEntryName(let name):
                return String(format: String(localized: "The archive contains an unsafe entry name: %@."), name)
            case .duplicateEntry(let name):
                return String(format: String(localized: "The archive contains two entries named %@."), name)
            case .tooLarge(let name):
                return String(format: String(localized: "The archive entry %@ is larger than this build will read."), name)
            case .tooLargeArchive:
                return String(localized: "The archive is larger than this build will read.")
            case .tooManyEntries:
                return String(localized: "The archive contains too many entries for this build.")
            case .encryptedEntry(let name):
                return String(format: String(localized: "The archive entry %@ is encrypted, which this build cannot read."), name)
            }
        }
    }

    /// A fixed DOS date and time, so writing the same sketch twice produces the same
    /// bytes. The value is 1 January 2026 at midnight.
    private static let dosDate: UInt16 = (46 << 9) | (1 << 5) | 1
    private static let dosTime: UInt16 = 0
    /// Limits that keep a crafted archive from asking for an unbounded allocation.
    static let maximumEntries = 4096
    static let maximumEntrySize = 64 * 1024 * 1024
    static let maximumTotalSize = 256 * 1024 * 1024

    // MARK: - Reading

    /// Whether the bytes begin with a ZIP local-file, empty-archive or spanned
    /// signature.
    static func isArchive(_ data: Data) -> Bool {
        guard data.count >= 4 else {
            return false
        }
        let start = data.startIndex
        let signature = [data[start], data[start + 1], data[start + 2], data[start + 3]]
        return signature == [0x50, 0x4B, 0x03, 0x04]
            || signature == [0x50, 0x4B, 0x05, 0x06]
            || signature == [0x50, 0x4B, 0x07, 0x08]
    }

    /// Reads the central directory without expanding any entry, so a caller can
    /// identify an archive and pick the entry it wants.
    static func index(in data: Data) throws -> [IndexEntry] {
        let bytes = [UInt8](data)
        let end = try endRecordOffset(in: bytes)
        // Reject a multi-disk archive; this build has no use for one.
        guard uint16(bytes, end + 4) == 0, uint16(bytes, end + 6) == 0 else {
            throw Failure.unsupportedZip64
        }
        let rawCount = uint16(bytes, end + 10)
        guard rawCount != 0xFFFF else {
            throw Failure.unsupportedZip64
        }
        let count = Int(rawCount)
        guard count <= maximumEntries else {
            throw Failure.tooManyEntries
        }
        let directoryOffset = uint32(bytes, end + 16)
        guard directoryOffset != 0xFFFF_FFFF else {
            throw Failure.unsupportedZip64
        }
        var cursor = Int(directoryOffset)
        var entries: [IndexEntry] = []
        entries.reserveCapacity(count)
        var names: Set<String> = []
        var totalSize = 0

        // Walk the central directory, which carries reliable sizes even when
        // the local header deferred them to a data descriptor.
        for _ in 0..<count {
            guard cursor + 46 <= bytes.count,
                  uint32(bytes, cursor) == 0x0201_4b50 else {
                throw Failure.corruptArchive(String(localized: "central directory entry is missing"))
            }
            let flags = uint16(bytes, cursor + 8)
            let method = uint16(bytes, cursor + 10)
            let checksum = uint32(bytes, cursor + 16)
            let compressedSize = Int(uint32(bytes, cursor + 20))
            let uncompressedSize = Int(uint32(bytes, cursor + 24))
            let nameLength = Int(uint16(bytes, cursor + 28))
            let extraLength = Int(uint16(bytes, cursor + 30))
            let commentLength = Int(uint16(bytes, cursor + 32))
            let localOffset = Int(uint32(bytes, cursor + 42))
            let nameStart = cursor + 46
            guard nameStart + nameLength <= bytes.count else {
                throw Failure.corruptArchive(String(localized: "an entry name runs past the file"))
            }
            let name = String(decoding: bytes[nameStart..<nameStart + nameLength], as: UTF8.self)
            cursor = nameStart + nameLength + extraLength + commentLength

            // ZIP64 uses 0xFFFFFFFF as a sentinel; reject it rather than
            // reading a truncated size or offset.
            guard compressedSize != 0xFFFF_FFFF,
                  uncompressedSize != 0xFFFF_FFFF,
                  localOffset != 0xFFFF_FFFF else {
                throw Failure.unsupportedZip64
            }
            try validate(name: name)
            guard names.insert(name).inserted else {
                throw Failure.duplicateEntry(name)
            }
            guard flags & 0x0001 == 0 else {
                throw Failure.encryptedEntry(name)
            }
            guard method == 0 || method == 8 else {
                throw Failure.unsupportedCompression(method)
            }
            guard uncompressedSize <= maximumEntrySize else {
                throw Failure.tooLarge(name)
            }
            totalSize += uncompressedSize
            guard totalSize <= maximumTotalSize else {
                throw Failure.tooLargeArchive
            }
            entries.append(IndexEntry(name: name,
                                      method: method,
                                      checksum: checksum,
                                      compressedSize: compressedSize,
                                      uncompressedSize: uncompressedSize,
                                      localOffset: localOffset))
        }
        return entries
    }

    /// Reads every entry of a ZIP archive. Entry names keep their directory
    /// separators, so callers can look up `document.json` directly.
    static func entries(in data: Data) throws -> [Entry] {
        let index = try index(in: data)
        let bytes = [UInt8](data)
        return try index.map { try read($0, bytes: bytes) }
    }

    /// Reads one named entry without expanding the rest of the archive.
    static func entry(named name: String, in data: Data) throws -> Entry {
        let index = try index(in: data)
        guard let entry = index.first(where: { $0.name == name }) else {
            throw Failure.corruptArchive(String(format: String(localized: "the archive has no %@"),
                                               name))
        }
        return try read(entry, bytes: [UInt8](data))
    }

    /// Expands one central-directory record and verifies its checksum.
    private static func read(_ entry: IndexEntry, bytes: [UInt8]) throws -> Entry {
        // Read the payload from the local header, which repeats the name and
        // extra field before the bytes.
        guard entry.localOffset + 30 <= bytes.count,
              uint32(bytes, entry.localOffset) == 0x0403_4b50 else {
            throw Failure.corruptArchive(String(format: String(localized: "entry %@ has no local header"),
                                               entry.name))
        }
        let localNameLength = Int(uint16(bytes, entry.localOffset + 26))
        let localExtraLength = Int(uint16(bytes, entry.localOffset + 28))
        let payloadStart = entry.localOffset + 30 + localNameLength + localExtraLength
        guard payloadStart + entry.compressedSize <= bytes.count else {
            throw Failure.corruptArchive(String(format: String(localized: "entry %@ runs past the file"),
                                               entry.name))
        }
        let payload = Data(bytes[payloadStart..<payloadStart + entry.compressedSize])

        let contents: Data
        switch entry.method {
        case 0:
            guard entry.compressedSize == entry.uncompressedSize else {
                throw Failure.corruptArchive(String(localized: "a stored entry has mismatched sizes"))
            }
            contents = payload
        case 8:
            contents = try inflate(payload, size: entry.uncompressedSize)
        default:
            throw Failure.unsupportedCompression(entry.method)
        }
        guard crc32(contents) == entry.checksum else {
            throw Failure.corruptArchive(String(format: String(localized: "entry %@ failed its checksum"),
                                               entry.name))
        }
        return Entry(name: entry.name, data: contents)
    }

    /// Finds the end-of-central-directory record by scanning back over the optional
    /// comment, which is at most 65535 bytes.
    private static func endRecordOffset(in bytes: [UInt8]) throws -> Int {
        guard bytes.count >= 22 else {
            throw Failure.notAnArchive
        }
        let lowest = max(0, bytes.count - 22 - 65_535)
        var offset = bytes.count - 22
        while offset >= lowest {
            if uint32(bytes, offset) == 0x0605_4b50 {
                return offset
            }
            offset -= 1
        }
        throw Failure.notAnArchive
    }

    // MARK: - Writing

    /// Validates the entries, then builds a deterministic ZIP archive. Entries
    /// that would overflow the 32-bit offsets or names are refused rather than
    /// written with truncated values.
    static func checkedArchive(entries: [Entry]) throws -> Data {
        guard entries.count <= maximumEntries else {
            throw Failure.tooManyEntries
        }
        var names: Set<String> = []
        var totalSize = 0
        for entry in entries {
            try validate(name: entry.name)
            guard names.insert(entry.name).inserted else {
                throw Failure.duplicateEntry(entry.name)
            }
            guard entry.data.count <= maximumEntrySize else {
                throw Failure.tooLarge(entry.name)
            }
            totalSize += entry.data.count
            guard totalSize <= maximumTotalSize else {
                throw Failure.tooLargeArchive
            }
        }
        // Leave room for headers and the central directory inside 32-bit
        // offsets; an archive this large is far outside the app's use.
        guard totalSize + entries.count * 256 < Int(UInt32.max) else {
            throw Failure.tooLargeArchive
        }
        return archive(entries: entries)
    }

    /// Builds a ZIP archive from the entries, deflating each one when that shrinks
    /// it and storing it otherwise.
    static func archive(entries: [Entry]) -> Data {
        var body = Data()
        var central = Data()

        // Write each local header and payload, remembering where it started.
        for entry in entries {
            let name = Data(entry.name.utf8)
            let payload = deflate(entry.data)
            let method: UInt16 = payload == nil ? 0 : 8
            let stored = payload ?? entry.data
            let offset = UInt32(body.count)
            let checksum = crc32(entry.data)

            body.appendLE(UInt32(0x0403_4b50))
            body.appendLE(UInt16(20))
            body.appendLE(UInt16(0x0800))
            body.appendLE(method)
            body.appendLE(dosTime)
            body.appendLE(dosDate)
            body.appendLE(checksum)
            body.appendLE(UInt32(stored.count))
            body.appendLE(UInt32(entry.data.count))
            body.appendLE(UInt16(name.count))
            body.appendLE(UInt16(0))
            body.append(name)
            body.append(stored)

            // Mirror the entry in the central directory.
            central.appendLE(UInt32(0x0201_4b50))
            central.appendLE(UInt16(20))
            central.appendLE(UInt16(20))
            central.appendLE(UInt16(0x0800))
            central.appendLE(method)
            central.appendLE(dosTime)
            central.appendLE(dosDate)
            central.appendLE(checksum)
            central.appendLE(UInt32(stored.count))
            central.appendLE(UInt32(entry.data.count))
            central.appendLE(UInt16(name.count))
            central.appendLE(UInt16(0))
            central.appendLE(UInt16(0))
            central.appendLE(UInt16(0))
            central.appendLE(UInt16(0))
            central.appendLE(UInt32(0))
            central.appendLE(offset)
            central.append(name)
        }

        // Close with the directory and its end record.
        let directoryOffset = UInt32(body.count)
        body.append(central)
        body.appendLE(UInt32(0x0605_4b50))
        body.appendLE(UInt16(0))
        body.appendLE(UInt16(0))
        body.appendLE(UInt16(entries.count))
        body.appendLE(UInt16(entries.count))
        body.appendLE(UInt32(central.count))
        body.appendLE(directoryOffset)
        body.appendLE(UInt16(0))
        return body
    }

    // MARK: - Entry names

    /// Rejects names that are empty, too long, absolute or able to escape a
    /// directory if a caller ever extracts an entry.
    private static func validate(name: String) throws {
        let byteCount = name.utf8.count
        guard !name.isEmpty, byteCount <= 0xFFFF else {
            throw Failure.invalidEntryName(name)
        }
        guard !name.hasPrefix("/"),
              !name.contains("\\"),
              !name.contains("\0") else {
            throw Failure.invalidEntryName(name)
        }
        let components = name.split(separator: "/", omittingEmptySubsequences: false)
        guard !components.contains(where: { $0 == ".." || $0 == "." }) else {
            throw Failure.invalidEntryName(name)
        }
    }

    // MARK: - Deflate

    /// Compresses bytes with raw DEFLATE, or returns nil when the result would not
    /// be smaller than the input.
    private static func deflate(_ data: Data) -> Data? {
        guard !data.isEmpty else {
            return nil
        }
        let capacity = data.count + data.count / 8 + 64
        var output = [UInt8](repeating: 0, count: capacity)
        let written = data.withUnsafeBytes { source -> Int in
            guard let base = source.bindMemory(to: UInt8.self).baseAddress else {
                return 0
            }
            return output.withUnsafeMutableBufferPointer { destination in
                compression_encode_buffer(destination.baseAddress!, destination.count,
                                          base, data.count, nil, COMPRESSION_ZLIB)
            }
        }
        guard written > 0, written < data.count else {
            return nil
        }
        return Data(output.prefix(written))
    }

    /// Expands a raw DEFLATE stream into exactly `size` bytes.
    private static func inflate(_ data: Data, size: Int) throws -> Data {
        guard size > 0 else {
            return Data()
        }
        var output = [UInt8](repeating: 0, count: size)
        let written = data.withUnsafeBytes { source -> Int in
            guard let base = source.bindMemory(to: UInt8.self).baseAddress else {
                return 0
            }
            return output.withUnsafeMutableBufferPointer { destination in
                compression_decode_buffer(destination.baseAddress!, destination.count,
                                          base, data.count, nil, COMPRESSION_ZLIB)
            }
        }
        guard written == size else {
            throw Failure.corruptArchive(String(localized: "a deflated entry did not expand to its stated size"))
        }
        return Data(output)
    }

    // MARK: - Checksums

    /// The CRC-32 table ZIP records for each entry, built once.
    private static let crcTable: [UInt32] = (0..<256).map { index in
        var value = UInt32(index)
        for _ in 0..<8 {
            value = value & 1 == 1 ? 0xEDB8_8320 ^ (value >> 1) : value >> 1
        }
        return value
    }

    /// Computes the CRC-32 of `data`, the checksum ZIP stores for each entry.
    private static func crc32(_ data: Data) -> UInt32 {
        var value: UInt32 = 0xFFFF_FFFF
        for byte in data {
            value = crcTable[Int((value ^ UInt32(byte)) & 0xFF)] ^ (value >> 8)
        }
        return value ^ 0xFFFF_FFFF
    }
}

private extension Data {
    /// Appends a 16-bit value in ZIP's little-endian order.
    mutating func appendLE(_ value: UInt16) {
        append(UInt8(value & 0xFF))
        append(UInt8((value >> 8) & 0xFF))
    }

    /// Appends a 32-bit value in ZIP's little-endian order.
    mutating func appendLE(_ value: UInt32) {
        append(UInt8(value & 0xFF))
        append(UInt8((value >> 8) & 0xFF))
        append(UInt8((value >> 16) & 0xFF))
        append(UInt8((value >> 24) & 0xFF))
    }
}

/// Reads a little-endian 16-bit value at `offset`; zero when the offset is past the
/// end, so a truncated archive fails on its next bounds check instead of trapping.
private func uint16(_ bytes: [UInt8], _ offset: Int) -> UInt16 {
    guard offset >= 0, offset + 1 < bytes.count else {
        return 0
    }
    return UInt16(bytes[offset]) | UInt16(bytes[offset + 1]) << 8
}

/// Reads a little-endian 32-bit value at `offset`; zero when the offset is past the
/// end.
private func uint32(_ bytes: [UInt8], _ offset: Int) -> UInt32 {
    guard offset >= 0, offset + 3 < bytes.count else {
        return 0
    }
    return UInt32(bytes[offset])
        | UInt32(bytes[offset + 1]) << 8
        | UInt32(bytes[offset + 2]) << 16
        | UInt32(bytes[offset + 3]) << 24
}
