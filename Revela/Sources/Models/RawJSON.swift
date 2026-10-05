import Foundation

/// One JSON value kept exactly as it was read — bytes, not a re-encoding —
/// so something this build can't decode can still be written back unchanged.
struct RawJSON: Equatable {
    let bytes: Data

    init(_ bytes: Data) { self.bytes = bytes }

    /// The `"id"` of a roll-shaped object, if it has a readable one.
    var rollID: UUID? {
        guard let object = try? JSONSerialization.jsonObject(with: bytes) as? [String: Any],
              let id = object["id"] as? String else { return nil }
        return UUID(uuidString: id)
    }

    /// The exact bytes of each top-level element of a JSON array, in order
    /// (surrounding whitespace trimmed). Nil if `data` isn't a valid JSON array.
    static func arrayElements(of data: Data) -> [Data]? {
        guard (try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed])) is [Any]
        else { return nil }
        let bytes = [UInt8](data)
        var i = 0
        func skipSpace() {
            while i < bytes.count, [0x20, 0x09, 0x0A, 0x0D].contains(bytes[i]) { i += 1 }
        }
        skipSpace()
        // A UTF-8 BOM, if present, sits before the bracket.
        if bytes.count >= i + 3, bytes[i] == 0xEF, bytes[i + 1] == 0xBB, bytes[i + 2] == 0xBF { i += 3 }
        skipSpace()
        guard i < bytes.count, bytes[i] == UInt8(ascii: "[") else { return nil }
        i += 1

        var elements: [Data] = []
        var depth = 0
        var inString = false
        var escaped = false
        var start: Int?
        var end = i
        while i < bytes.count {
            let b = bytes[i]
            if inString {
                if escaped { escaped = false }
                else if b == UInt8(ascii: "\\") { escaped = true }
                else if b == UInt8(ascii: "\"") { inString = false }
                i += 1; end = i
                continue
            }
            switch b {
            case 0x20, 0x09, 0x0A, 0x0D:
                i += 1
                continue
            case UInt8(ascii: "\""):
                inString = true
            case UInt8(ascii: "["), UInt8(ascii: "{"):
                depth += 1
            case UInt8(ascii: "]") where depth == 0:
                if let s = start { elements.append(Data(bytes[s..<end])) }
                return elements
            case UInt8(ascii: "]"), UInt8(ascii: "}"):
                depth -= 1
            case UInt8(ascii: ",") where depth == 0:
                if let s = start { elements.append(Data(bytes[s..<end])) }
                start = nil
                i += 1
                continue
            default:
                break
            }
            if start == nil { start = i }
            i += 1; end = i
        }
        return nil
    }

    /// A JSON array of already-encoded elements, joined without re-encoding.
    static func array(of elements: [Data]) -> Data {
        var out = Data("[".utf8)
        for (n, element) in elements.enumerated() {
            if n > 0 { out.append(contentsOf: Array(",".utf8)) }
            out.append(element)
        }
        out.append(contentsOf: Array("]".utf8))
        return out
    }
}
