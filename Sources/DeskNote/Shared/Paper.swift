import AppKit

extension NSColor {
    convenience init(_ hex: Int) {
        self.init(srgbRed: CGFloat((hex >> 16) & 255) / 255, green: CGFloat((hex >> 8) & 255) / 255,
                  blue: CGFloat(hex & 255) / 255, alpha: 1)
    }

    static func adaptive(_ day: Int, _ night: Int) -> NSColor {
        NSColor(name: nil) { appearance in
            NSColor(appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? night : day)
        }
    }
}

struct Paper {
    let name: String
    let background: NSColor
    let ink: NSColor
    let accent: NSColor
    var secondary: NSColor { ink.withAlphaComponent(0.59) }
    var rule: NSColor { ink.withAlphaComponent(0.10) }

    init(_ name: String, _ light: Int, _ dark: Int, _ ink: Int, _ accent: Int, _ bright: Int) {
        self.name = name
        background = .adaptive(light, dark)
        self.ink = .adaptive(ink, 0xf4f3ef)
        self.accent = .adaptive(accent, bright)
    }
    static let all = [
        Paper("奶油黄", 0xfff9e3, 0x353027, 0x362e20, 0xb56b08, 0xffcc65),
        Paper("薄荷绿", 0xe5f6eb, 0x20382f, 0x19372a, 0x21825d, 0x89d6a7),
        Paper("雾霾蓝", 0xeaf3ff, 0x253347, 0x233753, 0x306ec6, 0x97c3ff),
        Paper("丁香紫", 0xf2edff, 0x342d43, 0x36294b, 0x7c51bc, 0xc0a2ff),
        Paper("樱花粉", 0xffeeef, 0x432b31, 0x482c32, 0xbe5367, 0xff9cae),
        Paper("素白", 0xfdfdfc, 0x29292c, 0x262729, 0x3f647c, 0xaccade)
    ]
    static func at(_ index: Int) -> Paper { all.indices.contains(index) ? all[index] : all[0] }
}
