import SwiftUI
import WidgetKit
import Darwin

struct PaperEntry: TimelineEntry {
    let date = Date()
    var preview: WidgetPreview?
}

struct Provider: TimelineProvider {
    private func current() -> PaperEntry {
        guard let path = getpwuid(getuid())?.pointee.pw_dir else { return PaperEntry(preview: nil) }
        let directory = URL(fileURLWithPath: String(cString: path))
            .appendingPathComponent("Library/Application Support/DeskNote/Widget", isDirectory: true)
        return PaperEntry(preview: WidgetPreview.read(directory))
    }

    func placeholder(in context: Context) -> PaperEntry {
        PaperEntry(preview: WidgetPreview(Note("# 今日随记\n- [x] 整理灵感\n- [ ] 准备组会\n- [ ] 去图书馆")))
    }
    func getSnapshot(in context: Context, completion: @escaping (PaperEntry) -> Void) {
        completion(context.isPreview ? placeholder(in: context) : current())
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<PaperEntry>) -> Void) {
        completion(Timeline(entries: [current()], policy: .after(Date().addingTimeInterval(1800))))
    }
}

struct WidgetPaper: View {
    @Environment(\.widgetFamily) private var family
    let entry: PaperEntry
    private var paper: Paper { Paper.at(entry.preview?.color ?? 0) }
    private var accent: Color { Color(nsColor: paper.accent) }
    private var limit: Int { family == .systemLarge ? 10 : 4 }

    private func rich(_ value: String) -> Text {
        let options = AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        var text = (try? AttributedString(markdown: value, options: options)) ?? AttributedString(value)
        text.link = nil
        return Text(text)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let note = entry.preview {
                HStack(spacing: 4) {
                    rich(note.title).font(.headline).lineLimit(1)
                    Spacer(minLength: 0)
                    if note.total > 0 {
                        Text("\(note.completed)/\(note.total)").font(.caption.monospacedDigit()).foregroundStyle(accent)
                    } else { Image(systemName: "square.and.pencil").foregroundStyle(accent) }
                }
                if note.rows.isEmpty {
                    Text("点击继续写").font(.caption).foregroundStyle(.secondary)
                }
                ForEach(Array(note.rows.prefix(limit)), id: \.line) { row in
                    HStack(spacing: 6) {
                        if let done = row.done {
                            Link(destination: note.link(for: row)) {
                                Image(systemName: done ? "checkmark.square.fill" : "square")
                                    .foregroundStyle(accent).font(.system(size: 15))
                            }.buttonStyle(.plain).accessibilityLabel(done ? "标为未完成" : "标为完成")
                        }
                        rich(row.text).font(.system(size: 13)).strikethrough(row.done == true)
                            .opacity(row.done == true ? 0.58 : 1).lineLimit(1)
                    }
                }
            } else {
                Image(systemName: "square.and.pencil").font(.title2).foregroundStyle(accent)
                Text("新建便签").font(.headline)
                Text("点击开始记录").font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .foregroundStyle(Color(nsColor: paper.ink))
        .containerBackground(for: .widget) { Color(nsColor: paper.background) }
        .widgetURL(entry.preview?.link() ?? URL(string: "desknote://compose"))
    }
}

#if !WIDGET_TEST
@main
#endif
struct DeskNoteWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: WidgetPreview.kind, provider: Provider()) { entry in
            WidgetPaper(entry: entry)
        }
        .configurationDisplayName("DeskNote 便签")
        .description("点击书写，或在便签的更多菜单中选择“显示在小组件”。")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}
