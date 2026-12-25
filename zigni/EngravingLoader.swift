import SwiftUI

/// Viñeta provisional en la misma tinta y escala que las portadas.
struct EngravingLoader: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var start = Date()

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 24, paused: reduceMotion)) { timeline in
            let time = max(0, timeline.date.timeIntervalSince(start))
            let phase = time.truncatingRemainder(dividingBy: 8)
            let progress = reduceMotion ? 1 : min(1, phase / 5.5)
            BookEngraving(title: "", rose: Self.quill, progress: progress)
                .opacity(reduceMotion ? 1 : min(1, (8 - phase) / 1.25))
        }
    }

    static let inkwell = makeQuill(includeFeather: false)
    static let quill = makeQuill(includeFeather: true)
    static let feather = RoseStudy(source: "feather",
        ink: .init(lines: [], circles: [], curves: featherOutline),
        shade: .init(lines: [], circles: [], curves: featherHatching))

    private static let featherOutline: [[CGFloat]] = [
            [147,137,168,101,207,65,257,34],
            [161,115,171,94,174,76,197,62],
            [197,62,193,67,191,70,190,74],
            [190,74,207,49,237,42,257,34],
            [257,34,244,56,238,70,214,81],
            [214,81,218,80,224,79,227,78],
            [227,78,207,100,184,99,161,115],
            [151,137,176,96,216,63,246,42]
    ]

    private static let featherHatching: [[CGFloat]] = {
        var curves: [[CGFloat]] = []
        for i in 0..<10 {
            let x = CGFloat(i) * 6
            let y = 106 - x * 0.94 + x * x * 0.002
            curves.append([170+x,y,177+x,y-3,184+x,y-4,188+x,y-8])
            curves.append([170+x,y-5,173+x,y-12,175+x,y-17,180+x,y-22])
        }
        return curves
    }()

    private static func makeQuill(includeFeather: Bool) -> RoseStudy {
        let outline = includeFeather ? featherOutline : []
        // Tintero de cristal, boca elíptica y pluma curvada.
        let ink = RoseStudy.Layer(lines: [
            [130,144,130,151,117,161,120,186,126,190,166,190,172,186,175,161,162,151,162,144],
            [117,161,127,165,165,165,175,161], [127,165,129,186,163,186,165,165],
            [130,151,140,154,154,154,162,151], [140,154,127,165], [154,154,165,165]
        ], circles: [], curves: outline + [
            [127,138,127,132,165,132,165,138],
            [165,138,165,144,127,144,127,138],
            [127,138,126,149,166,149,165,138],
            [132,138,136,135,156,135,160,138],
            [132,138,136,141,156,141,160,138]
        ])
        var lines: [[CGFloat]] = [[94,191,199,191],[109,194,182,194],[122,197,159,197]]
        for i in 0..<12 {
            let x = CGFloat(i) * 2.5
            lines.append([130+x,183,135+x,171])
        }
        let curves = includeFeather ? featherHatching : []
        return RoseStudy(source: "quill", ink: ink, shade: .init(lines: lines, circles: [], curves: curves))
    }
}

#Preview {
    EngravingLoader().background(ReadingTheme.paper)
}
