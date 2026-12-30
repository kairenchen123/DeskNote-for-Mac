import AppKit
import SwiftUI
import UniformTypeIdentifiers

enum MarkdownFile {
    static var types: [UTType] { ["md", "markdown", "txt"].compactMap { UTType(filenameExtension: $0) } }

    static func load(_ url: URL) throws -> Note {
        let content = try String(contentsOf: url, encoding: .utf8)
        return Note(content.hasPrefix("\u{feff}") ? String(content.dropFirst()) : content)
    }

    static func write(_ note: Note, to url: URL) throws {
        try note.markdown.write(to: url, atomically: true, encoding: .utf8)
    }

    static func export(_ note: Note) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [UTType(filenameExtension: "md") ?? .plainText]
        panel.nameFieldStringValue = note.name.replacingOccurrences(of: "/", with: "-") + ".md"
        panel.title = "导出 Markdown"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do { try write(note, to: url) } catch { NSAlert(error: error).runModal() }
    }
}

final class LibraryState: ObservableObject {
    @Published var search = ""
    @Published var archived = false
    @Published var notes: [Note] = []
}

struct NoteLibrary: View {
    @ObservedObject var library: LibraryState
    let open: (UUID) -> Void
    let archive: (UUID) -> Void
    let chooseWidget: (UUID) -> Void
    private var search: String { library.search }
    private var archived: Bool { library.archived }
    @FocusState private var searching: Bool

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                TextField("搜索标题和正文", text: $library.search).textFieldStyle(.plain)
                    .focused($searching).onSubmit { if let n = matches.first { open(n.id) } }
                if !search.isEmpty {
                    Button { library.search = "" } label: { Image(systemName: "xmark.circle.fill") }.buttonStyle(.plain)
                }
                Picker("范围", selection: $library.archived) {
                    Text("便签").tag(false)
                    Text("已归档").tag(true)
                }.pickerStyle(.segmented).labelsHidden().frame(width: 146)
            }.padding(.horizontal, 16).padding(.top, 14)
            Divider()
            if matches.isEmpty {
                ContentUnavailableView(search.isEmpty ? (archived ? "暂无归档" : "暂无便签") : "没有匹配的便签",
                                       systemImage: search.isEmpty ? "tray" : "magnifyingglass")
            } else {
                List(matches, id: \.id) { note in
                    HStack(spacing: 12) {
                        Circle().fill(Color(nsColor: Paper.at(note.color).accent)).frame(width: 9, height: 9)
                        Button { open(note.id) } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(verbatim: note.name).font(.headline).lineLimit(1)
                                let line = note.markdown.split(whereSeparator: \.isNewline).dropFirst().first
                                Text(verbatim: line.map(String.init) ?? note.created.formatted(date: .abbreviated, time: .shortened))
                                    .font(.callout).foregroundStyle(.secondary).lineLimit(1)
                            }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                        }.buttonStyle(.plain).help(archived ? "恢复并打开" : "打开便签")
                        if !archived {
                            Button { chooseWidget(note.id) } label: {
                                Image(systemName: note.widget == true ? "square.grid.2x2.fill" : "square.grid.2x2")
                            }.help(note.widget == true ? "从小组件取消显示" : "显示在小组件")
                        }
                        Button { MarkdownFile.export(note) } label: { Image(systemName: "square.and.arrow.up") }
                            .help("导出 Markdown")
                        Button { archive(note.id) } label: {
                            Image(systemName: archived ? "arrow.uturn.backward" : "archivebox")
                        }.help(archived ? "恢复到桌面" : "归档")
                    }.padding(.vertical, 5).buttonStyle(.borderless)
                }.listStyle(.inset)
            }
        }.frame(minWidth: 420, minHeight: 290)
         .onAppear { searching = true }
    }

    private var matches: [Note] {
        library.notes.reversed().filter { $0.matches(search, archived: archived) }
    }
}
