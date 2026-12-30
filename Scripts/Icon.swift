// Run from the project root with swift Scripts/Icon.swift, then iconutil -c icns .build/AppIcon.iconset -o Resources/AppIcon.icns
import AppKit

let path = URL(fileURLWithPath: ".build/AppIcon.iconset")
try FileManager.default.createDirectory(at: path, withIntermediateDirectories: true)
func paint(_ hex: Int) -> NSColor {
    NSColor(srgbRed: CGFloat(hex >> 16) / 255, green: CGFloat((hex >> 8) & 255) / 255,
            blue: CGFloat(hex & 255) / 255, alpha: 1)
}
for points in [16,32,128,256,512] {
    for scale in [1,2] {
        let size = points * scale
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        let ctx = NSGraphicsContext.current!.cgContext
        ctx.scaleBy(x: CGFloat(size) / 1024, y: CGFloat(size) / 1024)
        let sheet = NSBezierPath(roundedRect: NSRect(x: 100,y: 100,width: 824,height: 824), xRadius: 187,yRadius: 187)
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -12 * CGFloat(size) / 1024), blur: 22 * CGFloat(size) / 1024, color: NSColor.black.withAlphaComponent(0.23).cgColor)
        paint(0xffedb4).setFill()
        sheet.fill()
        ctx.restoreGState()
        NSGradient(starting: paint(0xffe6a0), ending: paint(0xfff8d9))!.draw(in: sheet, angle: 90)
        sheet.addClip()
        NSGradient(starting: paint(0xf8ad29), ending: paint(0xffd056))!.draw(in: NSRect(x: 100,y: 715,width: 824,height: 209),angle: 90)
        func rounded(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat, _ color: Int) {
            paint(color).setFill()
            NSBezierPath(roundedRect: NSRect(x:x,y:y,width:w,height:h),xRadius:r,yRadius:r).fill()
        }
        rounded(391,797,242,33,17,0xfff4c8)
        rounded(218,458,162,162,46,0xbf741c)
        let tick = NSBezierPath()
        tick.move(to: NSPoint(x:255,y:539))
        tick.line(to: NSPoint(x:288,y:508))
        tick.line(to: NSPoint(x:346,y:572))
        tick.lineCapStyle = .round
        tick.lineJoinStyle = .round
        tick.lineWidth = 26
        paint(0xfffaf0).setStroke()
        tick.stroke()
        rounded(448,511,355,56,28,0x74451a)
        rounded(218,269,162,162,46,0xd6a455)
        rounded(242,293,114,114,25,0xffedb6)
        rounded(448,323,258,56,28,0x966129)
        NSGraphicsContext.restoreGraphicsState()
        let file = "icon_\(points)x\(points)" + (scale == 2 ? "@2x" : "") + ".png"
        try rep.representation(using: .png,properties: [:])!.write(to: path.appendingPathComponent(file))
    }
}
