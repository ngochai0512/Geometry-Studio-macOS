// A minimal ZIP container: read named entries and write an archive, stored or deflated.
//
// The GeoGebra interchange format is a ZIP holding one XML file, so the app needs
// just enough of the container to open that file and write it back. Only the two
// methods ZIP actually uses for text are supported: store (0) and deflate (8).

import Compression
import Foundation

enum ZipArchive {
    /// One named file inside the archive.
    struct Entry {
        var name: String
        var data: Data
    }

    enum Failure: LocalizedError, Equatable {
        case notAnArchive
        case unsupportedCompression(UInt16)
        case corruptArchive(String)

        var errorDescription: String? {
            switch self {
            case .notAnArchive:
                return "This file is not a readable archive."
            case .unsupportedCompression(let method):
                return "The archive uses compression method \(method), which this build cannot read."
            case .corruptArchive(let detail):
                return "The archive is damaged: \(detail)."
            }
        }
    }

    /// A fixed DOS date and time, so writing the same sketch twice produces the same
    /// bytes. The value is 1 January 2026 at midnight.
    private static let dosDate: UInt16 = (46 << 9) | (1 << 5) | 1
    private static let dosTime: UInt16 = 0
    /// The largest entry this reader will expand, so a crafted archive cannot ask for
    /// an unbounded allocation.
    private static let maximumEntrySize = 64 * 1024 * 1024

    // MARK: - Reading

    /// Reads every entry of a ZIP archive. Entry names keep their directory
    /// separators, so callers can look up `geogebra.xml` directly.
    static func entries(in data: Data) throws -> [Entry] {
        let bytes = [UInt8](data)
        let end = try endRecordOffset(in: bytes)
        let count = Int(uint16(bytes, end + 10))
        var cursor = Int(uint32(bytes, end + 16))
        var entries: [Entry] = []
        entries.reserveCapacity(count)

        // Walk the central directory, which carries the reliable sizes even when
        // the local header deferred them to a data descriptor.
        for _ in 0..<count {
            guard cursor + 46 <= bytes.count,
                  uint32(bytes, cursor) == 0x0201_4b50 else {
                throw Failure.corruptArchive("central directory entry is missing")
            }
            let method = uint16(bytes, cursor + 10)
            let compressedSize = Int(uint32(bytes, cursor + 20))
            let uncompressedSize = Int(uint32(bytes, cursor + 24))
            let nameLength = Int(uint16(bytes, cursor + 28))
            let extraLength = Int(uint16(bytes, cursor + 30))
            let commentLength = Int(uint16(bytes, cursor + 32))
            let localOffset = Int(uint32(bytes, cursor + 42))
            guard uncompressedSize <= maximumEntrySize else {
                throw Failure.corruptArchive("an entry is larger than this build will expand")
            }
            let nameStart = cursor + 46
            guard nameStart + nameLength <= bytes.count else {
                throw Failure.corruptArchive("an entry name runs past the file")
            }
            let name = String(decoding: bytes[nameStart..<nameStart + nameLength], as: UTF8.self)
            cursor = nameStart + nameLength + extraLength + commentLength

            // Read the payload from the local header, which repeats the name and
            // extra field before the bytes.
            guard localOffset + 30 <= bytes.count,
                  uint32(bytes, localOffset) == 0x0403_4b50 else {
                throw Failure.corruptArchive("entry \(name) has no local header")
            }
            let localNameLength = Int(uint16(bytes, localOffset + 26))
            let localExtraLength = Int(uint16(bytes, localOffset + 28))
            let payloadStart = localOffset + 30 + localNameLength + localExtraLength
            guard payloadStart + compressedSize <= bytes.count else {
                throw Failure.corruptArchive("entry \(name) runs past the file")
            }
            let payload = Data(bytes[payloadStart..<payloadStart + compressedSize])

            let contents: Data
            switch method {
            case 0:
                contents = payload
            case 8:
                contents = try inflate(payload, size: uncompressedSize)
            default:
                throw Failure.unsupportedCompression(method)
            }
            entries.append(Entry(name: name, data: contents))
        }
        return entries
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
            throw Failure.corruptArchive("a deflated entry did not expand to its stated size")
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
