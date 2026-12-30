import Foundation

enum Markdown {
    enum Kind: Equatable {
        case text, heading(Int), bullet, task(Bool), numbered(Int), quote, divider
    }
    struct Block {
        var kind: Kind
        var prefix: String
        var length: Int { prefix.utf16.count }
        var next: String? {
            switch kind {
            case .task: return "- [ ] "
            case .bullet, .quote: return prefix
            case .numbered(let number): return "\(number + 1). "
            default: return nil
            }
        }
    }

    static func block(_ line: String) -> Block {
        for start in ["- ", "* ", ""] {
            for mark in ["[ ] ", "[] ", "[x] ", "[X] "] {
                let prefix = start + mark
                if line.hasPrefix(prefix) { return Block(kind: .task(mark.lowercased() == "[x] "), prefix: prefix) }
            }
        }
        if line == "---" { return Block(kind: .divider, prefix: line) }
        if line.hasPrefix("#") {
            let hashes = line.prefix(while: { $0 == "#" })
            if hashes.count <= 6, line.dropFirst(hashes.count).first == " " {
                return Block(kind: .heading(hashes.count), prefix: String(hashes) + " ")
            }
        }
        for prefix in ["- ", "* ", "+ ", "> "] where line.hasPrefix(prefix) {
            return Block(kind: prefix == "> " ? .quote : .bullet, prefix: prefix)
        }
        let digits = line.prefix(while: { $0.isNumber })
        if digits.count <= 8, let n = Int(digits), line.dropFirst(digits.count).hasPrefix(". ") {
            return Block(kind: .numbered(n), prefix: String(digits) + ". ")
        }
        return Block(kind: .text, prefix: "")
    }

    struct Line {
        let range: NSRange
        let block: Block
        var start: Int { range.location + block.length }
        var body: NSRange { NSRange(location: start, length: range.length - block.length) }
        var marker: NSRange { NSRange(location: range.location, length: block.length) }
    }

    static func line(_ text: NSString, at location: Int) -> Line {
        var start = 0, end = 0
        text.getLineStart(&start, end: nil, contentsEnd: &end, for: NSRange(location: location, length: 0))
        let r = NSRange(location: start, length: end - start)
        return Line(range: r, block: block(text.substring(with: r)))
    }

    static func lines(_ text: NSString) -> [Line] {
        var result: [Line] = []
        var i = 0
        while i < text.length {
            let item = line(text, at: i)
            result.append(item)
            i = NSMaxRange(text.lineRange(for: NSRange(location: i, length: 0)))
        }
        return result
    }

    struct Change {
        let range: NSRange
        let text: String
    }

    static func enter(_ text: NSString, selection: NSRange) -> Change? {
        let current = line(text, at: selection.location)
        guard let prefix = current.block.next, selection.location >= current.start,
              NSMaxRange(selection) <= NSMaxRange(current.range) else { return nil }
        if current.body.length == 0 { return Change(range: current.marker, text: "") }
        return Change(range: selection, text: "\n" + prefix)
    }

    static func toggle(_ line: Line) -> Change? {
        guard case let .task(done) = line.block.kind else { return nil }
        return Change(range: line.marker, text: done ? "- [ ] " : "- [x] ")
    }

    static func format(_ line: Line, with prefix: String) -> Change {
        let same: Bool
        switch (line.block.kind, block(prefix).kind) {
        case (.task, .task), (.bullet, .bullet), (.heading, .heading): same = true
        default: same = line.block.prefix == prefix
        }
        return Change(range: line.marker, text: same ? "" : prefix)
    }
}
