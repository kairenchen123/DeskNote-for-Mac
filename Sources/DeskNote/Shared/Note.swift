import Foundation

final class Note: Codable {
    var id: UUID
    var markdown: String
    var color: Int
    var frame: String
    var pinned: Bool
    var hidden: Bool
    var created: Date
    // Optional flags preserve compatibility with 0.1 notebooks.
    var widget: Bool?
    var archived: Bool?

    init(_ markdown: String = "", color: Int = 0) {
        id = UUID()
        self.markdown = markdown
        self.color = color
        frame = ""
        pinned = false
        hidden = false
        created = Date()
    }

    var name: String {
        for line in markdown.components(separatedBy: .newlines) {
            let block = Markdown.block(line)
            let title = String(line.dropFirst(block.prefix.count)).trimmingCharacters(in: .whitespaces)
            if !title.isEmpty { return String(title.prefix(28)) }
        }
        return "无标题便签"
    }
}

struct Notebook {
    let directory: URL
    var file: URL { directory.appendingPathComponent("notes.json") }
    var backup: URL { directory.appendingPathComponent("notes.previous.json") }

    func read() throws -> [Note]? {
        guard FileManager.default.fileExists(atPath: file.path) else { return nil }
        let notes = try JSONDecoder().decode([Note].self, from: Data(contentsOf: file))
        guard Set(notes.map(\.id)).count == notes.count else { throw CocoaError(.fileReadCorruptFile) }
        return notes
    }

    func write(_ notes: [Note]) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(notes)
        if FileManager.default.fileExists(atPath: file.path) {
            let old = try Data(contentsOf: file)
            guard old != data else { return }
            try old.write(to: backup, options: .atomic)
        }
        try data.write(to: file, options: .atomic)
    }
}

extension Note {
    func matches(_ search: String, archived inArchive: Bool) -> Bool {
        let query = search.trimmingCharacters(in: .whitespacesAndNewlines)
        return (archived == true) == inArchive && (query.isEmpty || markdown.localizedCaseInsensitiveContains(query))
    }

    func setArchived(_ value: Bool) {
        archived = value ? true : nil
        hidden = value
        if value { widget = nil }
    }
}
