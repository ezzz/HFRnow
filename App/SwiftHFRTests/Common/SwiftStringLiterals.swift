import Foundation

/// The string literals of a Swift source, for the source tests that read the app's texts (#1929): comments left out, each
/// interpolation replaced by `…`, and the literals inside an interpolation returned too. A light scanner, not a parser: a quote
/// in a regex literal costs at most the rest of its line, since a one-line literal never crosses a line end.
struct SwiftStringLiterals {
    struct Literal: Equatable {
        let line: Int
        let text: String
    }

    private let bytes: [UInt8]
    private var index = 0
    private var line = 1
    private var found: [Literal] = []

    private init(_ source: String) { bytes = Array(source.utf8) }

    static func literals(in source: String) -> [Literal] {
        var scanner = SwiftStringLiterals(source)
        scanner.scanCode(insideInterpolation: false)
        return scanner.found
    }

    private func starts(with text: StaticString) -> Bool {
        guard index + text.utf8CodeUnitCount <= bytes.count else { return false }
        return text.withUTF8Buffer { expected in expected.indices.allSatisfy { bytes[index + $0] == expected[$0] } }
    }

    /// Moves over `count` bytes, counting the lines.
    private mutating func advance(_ count: Int = 1) {
        for _ in 0..<count where index < bytes.count {
            if bytes[index] == UInt8(ascii: "\n") { line += 1 }
            index += 1
        }
    }

    /// Reads code up to the end of the source, or up to the `)` that closes the interpolation.
    private mutating func scanCode(insideInterpolation: Bool) {
        var depth = 0
        while index < bytes.count {
            if starts(with: "//") {
                while index < bytes.count, bytes[index] != UInt8(ascii: "\n") { advance() }
            } else if starts(with: "\"") {
                scanLiteral()
            } else {
                let byte = bytes[index]
                if insideInterpolation {
                    if byte == UInt8(ascii: "\n") { return }
                    if byte == UInt8(ascii: "(") { depth += 1 }
                    if byte == UInt8(ascii: ")") {
                        if depth == 0 { return advance() }
                        depth -= 1
                    }
                }
                advance()
            }
        }
    }

    private mutating func scanLiteral() {
        let start = line
        let isMultiline = starts(with: "\"\"\"")
        advance(isMultiline ? 3 : 1)
        var text: [UInt8] = []
        while index < bytes.count {
            if isMultiline ? starts(with: "\"\"\"") : starts(with: "\"") {
                advance(isMultiline ? 3 : 1)
                break
            }
            if !isMultiline, starts(with: "\n") { break }
            if starts(with: "\\(") {
                advance(2)
                scanCode(insideInterpolation: true)
                text += Array("…".utf8)
            } else if starts(with: "\\n") || starts(with: "\\t") || starts(with: "\\\n") {
                advance(2)
                text.append(UInt8(ascii: " "))
            } else if starts(with: "\\") {
                advance()
                if index < bytes.count { text.append(bytes[index]) }
                advance()
            } else {
                text.append(bytes[index])
                advance()
            }
        }
        found.append(Literal(line: start, text: String(bytes: text, encoding: .utf8) ?? ""))
    }
}
