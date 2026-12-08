import SwiftUI

struct CreatureArt: View {
    let design: Design
    let stage: Growth
    private let ink = Color(red: 0.13, green: 0.12, blue: 0.23)

    var body: some View {
        Canvas { context, size in
            let scale = min(size.width, size.height) / 240
            var canvas = context
            canvas.translateBy(x: (size.width - scale * 240) / 2, y: (size.height - scale * 240) / 2)
            canvas.scaleBy(x: scale, y: scale)
            draw(in: canvas)
        }
        .accessibilityHidden(true)
    }

    private func draw(in canvas: GraphicsContext) {
        let base = design.colours.first?.paint ?? .mint
        let accent = design.colours.last?.paint ?? .yellow
        func shape(_ path: Path, _ colour: Color, bordered: Bool = true) {
            canvas.fill(path, with: .color(colour))
            if bordered {
                canvas.stroke(path, with: .color(ink), style: StrokeStyle(lineWidth: 4.5, lineCap: .round, lineJoin: .round))
            }
        }
        func line(_ path: Path, colour: Color? = nil, width: CGFloat = 4.5) {
            canvas.stroke(path, with: .color(colour ?? ink), style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
        }
        func oval(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> Path {
            Path(ellipseIn: CGRect(x: x, y: y, width: w, height: h))
        }
        func points(_ values: [CGPoint]) -> Path {
            Path { path in
                path.addLines(values)
                path.closeSubpath()
            }
        }

        shape(oval(58, 205, 124, 19), .black.opacity(0.16), bordered: false)
        if stage != .hatchling {
            for direction in [-1.0, 1.0] {
                let x = 120 + 46 * direction
                let wing = Path { path in
                    path.move(to: CGPoint(x: x, y: 147))
                    path.addQuadCurve(to: CGPoint(x: 120 + 112 * direction, y: 60),
                                      control: CGPoint(x: 120 + 108 * direction, y: 143))
                    path.addQuadCurve(to: CGPoint(x: 120 + 52 * direction, y: 95),
                                      control: CGPoint(x: 120 + 73 * direction, y: 67))
                    path.closeSubpath()
                }
                shape(wing, accent)
            }
        }
        switch design.parts["tail"] {
        case "curl":
            line(Path { path in
                path.move(to: CGPoint(x: 166, y: 174))
                path.addCurve(to: CGPoint(x: 209, y: 139),
                              control1: CGPoint(x: 234, y: 194), control2: CGPoint(x: 234, y: 119))
                path.addQuadCurve(to: CGPoint(x: 207, y: 151), control: CGPoint(x: 195, y: 141))
            }, colour: accent, width: 10)
        case "fintail":
            shape(points([CGPoint(x: 170, y: 157), CGPoint(x: 219, y: 124), CGPoint(x: 213, y: 150),
                          CGPoint(x: 227, y: 172), CGPoint(x: 168, y: 177)]), accent)
        case "bolt":
            shape(points([CGPoint(x: 169, y: 163), CGPoint(x: 206, y: 119), CGPoint(x: 202, y: 142),
                          CGPoint(x: 229, y: 131), CGPoint(x: 206, y: 172), CGPoint(x: 202, y: 160),
                          CGPoint(x: 175, y: 181)]), accent)
        case "fluff":
            shape(oval(178, 158, 42, 30), accent)
            shape(oval(199, 142, 29, 33), accent)
        default: break
        }

        let wide: CGFloat
        let top: CGFloat
        switch design.parts["body"] {
        case "round": (wide, top) = (145, 57)
        case "tall": (wide, top) = (100, 47)
        case "pear": (wide, top) = (130, 72)
        case "blob": (wide, top) = (154, 74)
        default: (wide, top) = (135, 64)
        }
        let shapeBox = CGRect(x: 120 - wide / 2, y: top, width: wide, height: 208 - top)
        shape(oval(66, 183, 49, 32), base)
        shape(oval(126, 183, 49, 32), base)
        for direction in [-1.0, 1.0] {
            let x = 120 + direction * wide * 0.29
            switch design.parts["head"] {
            case "ears":
                shape(oval(x - 13, top - 36, 25, 54), base)
                shape(oval(x - 6, top - 27, 12, 35), accent, bordered: false)
            case "horns":
                shape(points([CGPoint(x: x - 15, y: top + 16), CGPoint(x: x + direction * 17, y: top - 22),
                              CGPoint(x: x + 16, y: top + 16)]), accent)
            case "antennae":
                line(Path { p in
                    p.move(to: CGPoint(x: x, y: top + 12))
                    p.addQuadCurve(to: CGPoint(x: x + direction * 15, y: top - 27),
                                   control: CGPoint(x: x, y: top - 13))
                })
                shape(oval(x + direction * 15 - 8, top - 34, 16, 16), accent)
            default: break
            }
        }
        switch design.parts["head"] {
        case "fin":
            shape(points([CGPoint(x: 92, y: top + 7), CGPoint(x: 121, y: top - 38),
                          CGPoint(x: 150, y: top + 8)]), accent)
        case "leaf":
            shape(Path { p in
                p.move(to: CGPoint(x: 111, y: top + 10))
                p.addQuadCurve(to: CGPoint(x: 153, y: top - 34), control: CGPoint(x: 105, y: top - 30))
                p.addQuadCurve(to: CGPoint(x: 111, y: top + 10), control: CGPoint(x: 159, y: top + 3))
                p.closeSubpath()
            }, accent)
        default: break
        }

        let body = Path(roundedRect: shapeBox, cornerRadius: min(wide, shapeBox.height) * 0.47)
        shape(body, base)
        var markings = canvas
        markings.clip(to: body)
        if design.parts["pattern"] == "belly" {
            markings.fill(oval(72, 153, 96, 69), with: .color(accent.opacity(0.8)))
        } else if design.parts["pattern"] == "spots" {
            for (x, y, size) in [(66.0, 159.0, 16.0), (149, 168, 25), (81, 182, 13), (161, 111, 18)] {
                markings.fill(oval(x, y, size, size), with: .color(accent.opacity(0.85)))
            }
        } else if design.parts["pattern"] == "stripes" {
            for y in [130.0, 151.0, 173.0] {
                markings.fill(points([CGPoint(x: 45, y: y + 18), CGPoint(x: 200, y: y),
                                       CGPoint(x: 200, y: y + 9), CGPoint(x: 45, y: y + 27)]), with: .color(accent))
            }
        }
        let y = top + shapeBox.height * 0.44
        for x in [94.0, 146.0] {
            switch design.parts["eyes"] {
            case "sleepy":
                line(Path { path in
                    path.move(to: CGPoint(x: x - 11, y: y))
                    path.addQuadCurve(to: CGPoint(x: x + 11, y: y), control: CGPoint(x: x, y: y + 12))
                })
            case "star":
                let tips = (0..<8).map { index -> CGPoint in
                    let angle = Double(index) * .pi / 4 - .pi / 2
                    let radius = index.isMultiple(of: 2) ? 14.0 : 5.0
                    return CGPoint(x: x + cos(angle) * radius, y: y + sin(angle) * radius)
                }
                shape(points(tips), ink, bordered: false)
            default:
                if design.parts["eyes"] == "big" { shape(oval(x - 17, y - 17, 34, 34), .white) }
                shape(oval(x - 9, y - 9, 18, 18), ink, bordered: false)
                shape(oval(x - 1, y - 6, 5, 5), .white, bordered: false)
            }
        }
        let mouthY = y + 29
        if design.parts["mouth"] == "open" {
            shape(oval(105, mouthY - 6, 30, 21), ink, bordered: false)
            shape(oval(113, mouthY + 4, 14, 7), .pink, bordered: false)
        } else {
            line(Path { path in
                path.move(to: CGPoint(x: 102, y: mouthY))
                if design.parts["mouth"] == "cat" {
                    path.addQuadCurve(to: CGPoint(x: 120, y: mouthY), control: CGPoint(x: 110, y: mouthY + 11))
                    path.addQuadCurve(to: CGPoint(x: 138, y: mouthY), control: CGPoint(x: 131, y: mouthY + 11))
                } else {
                    path.addQuadCurve(to: CGPoint(x: 138, y: mouthY), control: CGPoint(x: 120, y: mouthY + 16))
                }
            })
            if design.parts["mouth"] == "fang" {
                shape(points([CGPoint(x: 111, y: mouthY + 5), CGPoint(x: 118, y: mouthY + 14),
                              CGPoint(x: 123, y: mouthY + 7)]), .white)
            }
        }
        if stage == .champion {
            shape(points([CGPoint(x: 100, y: top + 7), CGPoint(x: 94, y: top - 18),
                          CGPoint(x: 112, y: top - 11), CGPoint(x: 120, y: top - 29),
                          CGPoint(x: 129, y: top - 11), CGPoint(x: 146, y: top - 18),
                          CGPoint(x: 139, y: top + 7)]), .yellow)
        }
    }
}
