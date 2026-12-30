import Foundation

/// Unpacks `.gz` downloads (RFC 1952). Foundation only reads the raw deflate
/// stream inside, so this steps over the header itself.
nonisolated enum Gzip {
    /// Writes the contents of `source` to `target`, then deletes `source`.
    static func unpack(_ source: URL, to target: URL) throws {
        let data = try Data(contentsOf: source, options: .mappedIfSafe)
        try decompress(data).write(to: target, options: .atomic)
        try FileManager.default.removeItem(at: source)
    }

    static func decompress(_ data: Data) throws -> Data {
        let corrupt = CocoaError(.fileReadCorruptFile)
        // 10-byte header, then optional fields, deflate data, 8-byte trailer.
        guard data.count > 18, data.prefix(3).elementsEqual([0x1f, 0x8b, 0x08]) else { throw corrupt }
        let start = data.startIndex
        let end = data.endIndex - 8
        let flags = data[start + 3]
        var body = start + 10
        if flags & 0x04 != 0 { body += 2 + Int(data[body]) + Int(data[body + 1]) << 8 }   // extra field
        for flag: UInt8 in [0x08, 0x10] where flags & flag != 0 {                         // name, comment
            guard body < end, let terminator = data[body..<end].firstIndex(of: 0) else { throw corrupt }
            body = terminator + 1
        }
        if flags & 0x02 != 0 { body += 2 }                                               // header checksum
        guard body < end else { throw corrupt }

        let output = try (Data(data[body..<end]) as NSData).decompressed(using: .zlib) as Data
        // The trailer's last four bytes are the unpacked size.
        let size = data.suffix(4).reversed().reduce(UInt32(0)) { $0 << 8 | UInt32($1) }
        guard UInt32(truncatingIfNeeded: output.count) == size else { throw corrupt }
        return output
    }
}
