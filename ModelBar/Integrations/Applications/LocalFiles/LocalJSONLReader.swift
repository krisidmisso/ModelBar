import Foundation

/// Read-only line reader for line-delimited JSON files.
nonisolated enum LocalJSONLReader {

    /// Reads the file at `url` and returns non-empty trimmed lines in order.
    /// Blank lines and trailing newlines are dropped. Underlying read errors
    /// are rethrown.
    static func readLines(at url: URL) throws -> [Data] {
        let data = try Data(contentsOf: url)
        var lines: [Data] = []
        var current = Data()

        for byte in data {
            if byte == UInt8(ascii: "\n") {
                if let trimmed = trimmedLine(current) {
                    lines.append(trimmed)
                }
                current.removeAll(keepingCapacity: true)
            } else {
                current.append(byte)
            }
        }
        if let trimmed = trimmedLine(current) {
            lines.append(trimmed)
        }
        return lines
    }

    private static func trimmedLine(_ line: Data) -> Data? {
        var slice = line[...]
        while let first = slice.first, isTrimmable(first) {
            slice = slice.dropFirst()
        }
        while let last = slice.last, isTrimmable(last) {
            slice = slice.dropLast()
        }
        guard !slice.isEmpty else { return nil }
        return Data(slice)
    }

    private static func isTrimmable(_ byte: UInt8) -> Bool {
        byte == UInt8(ascii: " ") || byte == UInt8(ascii: "\t")
            || byte == UInt8(ascii: "\r") || byte == UInt8(ascii: "\n")
    }
}
