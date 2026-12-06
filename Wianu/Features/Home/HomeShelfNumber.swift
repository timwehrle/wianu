import CoreText
import SwiftUI

struct HomeShelfNumber: View {
    let number: Int

    var body: some View {
        Text("\(number)")
            .font(.system(size: 150, weight: .black, design: .rounded))
            .monospacedDigit()
            .hidden()
            .glassEffect(.regular, in: HomeNumeralShape(number: number))
            .accessibilityHidden(true)
    }
}

struct HomeNumeralShape: Shape {
    let number: Int

    func path(in rect: CGRect) -> Path {
        let baseFont = NSFont.systemFont(ofSize: 150, weight: .black)
        let descriptor = baseFont.fontDescriptor.withDesign(.rounded) ?? baseFont.fontDescriptor
        let font = NSFont(descriptor: descriptor, size: 150) ?? baseFont
        let line = CTLineCreateWithAttributedString(NSAttributedString(
            string: "\(number)", attributes: [.font: font]
        ))
        var ascent: CGFloat = 0
        var descent: CGFloat = 0
        let width = CGFloat(CTLineGetTypographicBounds(line, &ascent, &descent, nil))
        let baseline = rect.midY + (ascent - descent) / 2
        let path = CGMutablePath()

        let runs = CTLineGetGlyphRuns(line) as? [CTRun] ?? []
        for run in runs {
            let count = CTRunGetGlyphCount(run)
            var glyphs = Array(repeating: CGGlyph(), count: count)
            var positions = Array(repeating: CGPoint.zero, count: count)
            CTRunGetGlyphs(run, CFRange(), &glyphs)
            CTRunGetPositions(run, CFRange(), &positions)
            for index in 0 ..< count {
                guard let glyphPath = CTFontCreatePathForGlyph(font, glyphs[index], nil) else { continue }
                let transform = CGAffineTransform(
                    a: 1, b: 0, c: 0, d: -1,
                    tx: rect.midX - width / 2 + positions[index].x,
                    ty: baseline - positions[index].y
                )
                path.addPath(glyphPath, transform: transform)
            }
        }
        return Path(path)
    }
}
