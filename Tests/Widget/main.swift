import AppKit
import SwiftUI
import WidgetKit

// Render the actual SwiftUI content independently of the OS gallery, using fixtures only.
@MainActor
func render(_ note: Note?, _ name: String, width: CGFloat, height: CGFloat) throws {
    let entry = PaperEntry(preview: note.map(WidgetPreview.init))
    let color = Paper.at(note?.color ?? 0)
    let view = WidgetPaper(entry: entry).padding(16).frame(width: width, height: height)
        .background(Color(nsColor: color.background)).clipShape(RoundedRectangle(cornerRadius: 20))
    let renderer = ImageRenderer(content: view)
    renderer.scale = 2
    guard let image = renderer.cgImage,
          let data = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
    else { fatalError("无法渲染小组件") }
    try data.write(to: URL(fileURLWithPath: ".build/widget-\(name).png"))
    print("✓ 渲染 \(name)")
}

try MainActor.assumeIsolated {
let app = NSApplication.shared
app.setActivationPolicy(.accessory)
app.finishLaunching()
try render(nil, "empty", width: 162, height: 162)
try render(Note("# 今日随记\n- [x] 整理灵感\n- [ ] 准备组会\n- [ ] 去图书馆"), "tasks", width: 162, height: 162)
try render(Note("# 组会笔记\n周五 15:00，会议室见。\n- [ ] 演示新版本\n- [x] 更新 **图表**",color:1), "medium", width: 344, height: 162)
}
