import Foundation

/// The sandboxed widget sees only the chosen note's visible rows, never the notebook.
struct WidgetPreview: Codable, Equatable {
    struct Row: Codable, Equatable {
        var line: Int
        var text: String
        var done: Bool?
    }
    static let kind = "DeskNote.Paper"
    static let filename = "preview.json"
    var id: UUID
    var revision = UUID()
    var title: String
    var color: Int
    var rows: [Row] = []
    var completed = 0
    var total = 0

    init(_ note: Note) {
        id = note.id
        color = note.color
        let text = note.markdown as NSString
        var heading: String?
        for (i, line) in Markdown.lines(text).enumerated() {
            let value = String(text.substring(with: line.body).trimmingCharacters(in: .whitespaces).prefix(128))
            var row = Row(line: i, text: value)
            switch line.block.kind {
            case .task(let done):
                total += 1
                if done { completed += 1 }
                row.done = done
            case .divider: continue
            case .bullet: row.text = "•  " + value
            case .numbered: row.text = line.block.prefix + value
            default:
                if value.isEmpty { continue }
                if heading == nil && rows.isEmpty {
                    heading = String(value.prefix(45))
                    continue
                }
            }
            if rows.count < 11 { rows.append(row) }
        }
        title = heading ?? (total > 0 ? "待办清单" : "随手记")
    }

    func link(for row: Row? = nil) -> URL {
        if let row, row.done != nil {
            return URL(string: "desknote://task/\(id)/\(revision)/\(row.line)")!
        }
        return URL(string: "desknote://open/\(id)")!
    }

    func taskLine(_ url: URL, note: Note) -> Markdown.Line? {
        guard id == note.id, let row = rows.first(where: { $0.done != nil && link(for: $0) == url }) else { return nil }
        var latest = WidgetPreview(note)
        latest.revision = revision
        guard self == latest else { return nil }
        let lines = Markdown.lines(note.markdown as NSString)
        return lines.indices.contains(row.line) ? lines[row.line] : nil
    }

    static func read(_ directory: URL) -> Self? {
        guard let data = try? Data(contentsOf: directory.appendingPathComponent(filename)) else { return nil }
        return try? JSONDecoder().decode(Self.self, from: data)
    }

    @discardableResult
    static func publish(_ note: Note?, to directory: URL) throws -> Bool {
        let file = directory.appendingPathComponent(filename)
        let fm = FileManager.default
        guard let note else {
            guard fm.fileExists(atPath: file.path) else { return false }
            try fm.removeItem(at: file)
            return true
        }
        var preview = WidgetPreview(note)
        if let old = read(directory) {
            preview.revision = old.revision
            if old == preview { return false }
            preview.revision = UUID()
        }
        try fm.createDirectory(at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        try JSONEncoder().encode(preview).write(to: file, options: .atomic)
        return true
    }
}
