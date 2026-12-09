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
        let sculpt = design.sculpt.flatMap { $0.isValid ? $0 : nil } ?? Sculpt()
        let anatomy = Anatomy(body: design.parts["body"], sculpt: sculpt)
        let painter = Painter(canvas: canvas, ink: ink)
        let shadowWidth = anatomy.width * 0.9
        painter.shape(ellipse(120 - shadowWidth / 2, 207, shadowWidth, 17), .black.opacity(0.16), outlined: false)
        if stage != .hatchling {
            drawWings(with: painter, anatomy: anatomy, colour: accent)
        }
        drawTail(with: painter, anatomy: anatomy, colour: accent)
        drawCrest(with: painter, anatomy: anatomy, base: base, accent: accent)
        drawFeet(with: painter, anatomy: anatomy, base: base, accent: accent)

        let body = anatomy.silhouette
        painter.canvas.fill(body, with: .linearGradient(
            Gradient(stops: [
                .init(color: .white.opacity(0.75), location: 0),
                .init(color: base, location: 0.35),
                .init(color: base, location: 1)
            ]),
            startPoint: CGPoint(x: anatomy.center(at: 0.2) - anatomy.width * 0.5, y: anatomy.top - 20),
            endPoint: CGPoint(x: 120 + anatomy.width * 0.32, y: Anatomy.floor)
        ))
        drawMarkings(in: canvas, body: body, anatomy: anatomy, accent: accent, sculpt: sculpt)
        painter.line(body)
        drawFace(with: painter, anatomy: anatomy, accent: accent, sculpt: sculpt)

        if stage == .champion {
            let crown = [
                CGPoint(x: -22, y: 9), CGPoint(x: -29, y: -17), CGPoint(x: -10, y: -9),
                CGPoint(x: 0, y: -27), CGPoint(x: 10, y: -9), CGPoint(x: 29, y: -17),
                CGPoint(x: 22, y: 9)
            ].map { CGPoint(x: anatomy.center(at: 0) + $0.x, y: anatomy.top + $0.y) }
            painter.shape(polygon(crown), .yellow)
        }
    }

    private func drawWings(with painter: Painter, anatomy: Anatomy, colour: Color) {
        for side in [-1.0, 1.0] {
            let shoulder = CGPoint(x: anatomy.center(at: 0.45) + side * anatomy.width * 0.28, y: anatomy.y(at: 0.58))
            let tip = CGPoint(x: 120 + 106 * side, y: max(39, anatomy.y(at: 0.14) - 24))
            let lower = CGPoint(x: 120 + 80 * side, y: anatomy.y(at: 0.72))
            let wing = Path { path in
                path.move(to: shoulder)
                path.addQuadCurve(to: tip, control: CGPoint(x: 120 + 82 * side, y: anatomy.y(at: -0.04)))
                path.addQuadCurve(to: lower, control: CGPoint(x: 120 + 88 * side, y: anatomy.y(at: 0.46)))
                path.addQuadCurve(to: shoulder, control: CGPoint(x: 120 + 66 * side, y: anatomy.y(at: 0.55)))
                path.closeSubpath()
            }
            painter.shape(wing, colour)
            if stage == .champion {
                painter.line(Path { path in
                    path.move(to: shoulder)
                    path.addQuadCurve(to: tip, control: CGPoint(x: 120 + 83 * side, y: anatomy.y(at: 0.28)))
                }, colour: ink.opacity(0.45), width: 2)
            }
        }
    }

    private func drawTail(with painter: Painter, anatomy: Anatomy, colour: Color) {
        let root = CGPoint(x: anatomy.center(at: 0.78) + anatomy.radius(at: 0.78) * 0.75, y: anatomy.y(at: 0.78))
        let end = CGPoint(x: 218, y: anatomy.y(at: 0.63))
        let bridge = Path { path in
            path.move(to: root)
            path.addQuadCurve(to: end, control: CGPoint(x: end.x - 18, y: root.y + 22))
        }
        switch design.parts["tail"] {
        case "curl":
            let curl = Path { path in
                path.addPath(bridge)
                path.addCurve(to: CGPoint(x: end.x - 10, y: end.y - 14),
                              control1: CGPoint(x: 235, y: end.y - 35),
                              control2: CGPoint(x: end.x - 19, y: end.y - 33))
            }
            painter.line(curl, width: 13)
            painter.line(curl, colour: colour, width: 8)
        case "fintail":
            painter.line(bridge, width: 13)
            painter.line(bridge, colour: colour, width: 8)
            painter.shape(polygon([
                CGPoint(x: end.x - 20, y: end.y),
                CGPoint(x: end.x + 8, y: end.y - 23),
                CGPoint(x: end.x + 3, y: end.y),
                CGPoint(x: end.x + 10, y: end.y + 19)
            ]), colour)
        case "bolt":
            painter.shape(polygon([
                root,
                CGPoint(x: end.x - 12, y: end.y + 4),
                CGPoint(x: end.x + 3, y: end.y - 23),
                CGPoint(x: end.x - 1, y: end.y - 4),
                CGPoint(x: end.x + 13, y: end.y - 11),
                CGPoint(x: end.x + 4, y: end.y + 13),
                CGPoint(x: end.x - 14, y: end.y + 10),
                CGPoint(x: root.x, y: root.y + 12)
            ]), colour)
        case "fluff":
            painter.line(bridge, width: 13)
            painter.line(bridge, colour: colour, width: 8)
            painter.shape(ellipse(end.x - 24, end.y - 12, 30, 31), colour)
            painter.shape(ellipse(end.x - 9, end.y - 24, 24, 30), colour)
        default: break
        }
    }

    private func drawCrest(with painter: Painter, anatomy: Anatomy, base: Color, accent: Color) {
        let y = anatomy.y(at: 0.20)
        let center = anatomy.center(at: 0.20)
        let spread = min(anatomy.radius(at: 0.20) * 0.69, 35)
        for side in [-1.0, 1.0] {
            let x = center + side * spread
            switch design.parts["head"] {
            case "ears":
                painter.shape(Path { path in
                    path.move(to: CGPoint(x: x - 12, y: y + 9))
                    path.addQuadCurve(to: CGPoint(x: x + side * 6, y: anatomy.top - 31),
                                      control: CGPoint(x: x - 20, y: anatomy.top - 26))
                    path.addQuadCurve(to: CGPoint(x: x + 13, y: y + 9),
                                      control: CGPoint(x: x + 20, y: anatomy.top - 28))
                    path.closeSubpath()
                }, base)
                painter.shape(ellipse(x - 5, anatomy.top - 21, 10, 29), accent, outlined: false)
            case "horns":
                let tip = CGPoint(x: x + side * 25, y: anatomy.top - 22)
                painter.shape(Path { path in
                    path.move(to: CGPoint(x: x - 13, y: y + 3))
                    path.addQuadCurve(to: tip, control: CGPoint(x: x - side * 3, y: anatomy.top - 15))
                    path.addQuadCurve(to: CGPoint(x: x + 13, y: y + 5),
                                      control: CGPoint(x: x + side * 10, y: anatomy.top - 1))
                    path.closeSubpath()
                }, accent)
            case "antennae":
                let tip = CGPoint(x: x + side * 17, y: anatomy.top - 25)
                painter.line(Path { path in
                    path.move(to: CGPoint(x: x, y: y + 5))
                    path.addQuadCurve(to: tip, control: CGPoint(x: x, y: anatomy.top - 11))
                })
                painter.shape(ellipse(tip.x - 8, tip.y - 8, 16, 16), accent)
            default: break
            }
        }

        switch design.parts["head"] {
        case "fin":
            painter.shape(Path { path in
                path.move(to: CGPoint(x: center - 26, y: y))
                path.addQuadCurve(to: CGPoint(x: center + 12, y: anatomy.top - 34),
                                  control: CGPoint(x: center - 2, y: anatomy.top - 28))
                path.addQuadCurve(to: CGPoint(x: center + 27, y: y),
                                  control: CGPoint(x: center + 9, y: anatomy.top - 10))
                path.closeSubpath()
            }, accent)
        case "leaf":
            painter.shape(Path { path in
                path.move(to: CGPoint(x: center - 11, y: y))
                path.addQuadCurve(to: CGPoint(x: center + 34, y: anatomy.top - 29),
                                  control: CGPoint(x: center - 14, y: anatomy.top - 33))
                path.addQuadCurve(to: CGPoint(x: center - 11, y: y),
                                  control: CGPoint(x: center + 37, y: anatomy.top - 1))
                path.closeSubpath()
            }, accent)
        default: break
        }
    }

    private func drawFeet(with painter: Painter, anatomy: Anatomy, base: Color, accent: Color) {
        for side in [-1.0, 1.0] {
            let x = anatomy.center(at: 0.90) + side * anatomy.radius(at: 0.90) * 0.72
            let size = min(43, anatomy.width * 0.30)
            painter.shape(ellipse(x - size / 2, Anatomy.floor - 23, size, 32), base)
            painter.line(Path { path in
                path.move(to: CGPoint(x: x + side * 6, y: Anatomy.floor + 1))
                path.addQuadCurve(to: CGPoint(x: x + side * 8, y: Anatomy.floor + 7),
                                  control: CGPoint(x: x + side * 8, y: Anatomy.floor + 4))
            }, colour: accent.opacity(0.84), width: 2.3)
        }
    }

    private func drawMarkings(in canvas: GraphicsContext, body: Path, anatomy: Anatomy, accent: Color, sculpt: Sculpt) {
        var surface = canvas
        surface.clip(to: body)
        let lowerShade = ellipse(120 - anatomy.width * 0.58, anatomy.y(at: 0.71), anatomy.width * 1.16, anatomy.height * 0.45)
        surface.fill(lowerShade, with: .color(ink.opacity(0.08)))
        var random = MarkingRandom(seed: sculpt.seed)
        switch design.parts["pattern"] {
        case "belly":
            let width = anatomy.width * (0.61 + random.next() * 0.12)
            surface.fill(ellipse(anatomy.center(at: 0.8) - width / 2, anatomy.y(at: 0.67), width, anatomy.height * 0.39),
                         with: .color(accent.opacity(0.86)))
        case "spots":
            for level in [0.39, 0.56, 0.74, 0.86] {
                for side in [-1.0, 1.0] {
                    let position = CGFloat(level) + (random.next() - 0.5) * 0.12
                    let x = anatomy.center(at: position) + side * anatomy.radius(at: position) * (0.72 + random.next() * 0.22)
                    let size = 5 + random.next() * (anatomy.width * 0.13)
                    surface.fill(ellipse(x - size / 2, anatomy.y(at: position) - size / 2, size, size * 0.90),
                                 with: .color(accent.opacity(0.88)))
                }
            }
        case "stripes":
            for level in [0.62, 0.77, 0.91] {
                for side in [-1.0, 1.0] {
                    let position = CGFloat(level) + (random.next() - 0.5) * 0.07
                    let x = anatomy.center(at: position)
                    let y = anatomy.y(at: position)
                    let outer = x + side * anatomy.width * 0.56
                    let inner = x + side * anatomy.width * (0.17 + random.next() * 0.12)
                    let stripe = Path { path in
                        path.move(to: CGPoint(x: outer, y: y - 13))
                        path.addQuadCurve(to: CGPoint(x: inner, y: y + 9),
                                          control: CGPoint(x: inner, y: y - 4))
                        path.addQuadCurve(to: CGPoint(x: outer, y: y + 4),
                                          control: CGPoint(x: inner + side * 19, y: y + 9))
                        path.closeSubpath()
                    }
                    surface.fill(stripe, with: .color(accent.opacity(0.88)))
                }
            }
        default: break
        }
    }

    private func drawFace(with painter: Painter, anatomy: Anatomy, accent: Color, sculpt: Sculpt) {
        let eyeLevel = anatomy.eyeLevel
        let eyeLine = anatomy.y(at: eyeLevel)
        let center = anatomy.center(at: eyeLevel)
        let faceRadius = anatomy.radius(at: eyeLevel)
        let eyeSize = min(17, max(9, faceRadius * 0.29))
        let eyeSpread = min(faceRadius - eyeSize - 4, faceRadius * (0.33 + sculpt.eyeSpread * 0.33))
        for side in [-1.0, 1.0] {
            let x = center + eyeSpread * side
            let cheekLine = anatomy.y(at: eyeLevel + 0.16)
            let cheekX = anatomy.center(at: eyeLevel + 0.16) + side * anatomy.radius(at: eyeLevel + 0.16) * 0.73
            let cheekWidth = 8 + sculpt.cheek * 12
            painter.shape(ellipse(cheekX - cheekWidth / 2, cheekLine, cheekWidth, 3 + 6 * sculpt.cheek),
                          accent.opacity(0.24 + 0.40 * sculpt.cheek), outlined: false)
            switch design.parts["eyes"] {
            case "sleepy":
                painter.line(Path { path in
                    path.move(to: CGPoint(x: x - eyeSize * 0.75, y: eyeLine))
                    path.addQuadCurve(to: CGPoint(x: x + eyeSize * 0.75, y: eyeLine),
                                      control: CGPoint(x: x, y: eyeLine + eyeSize * 0.77))
                }, width: 3.6)
            case "star":
                let tips = (0..<8).map { index -> CGPoint in
                    let angle = Double(index) * .pi / 4 - .pi / 2
                    let radius = eyeSize * (index.isMultiple(of: 2) ? 0.93 : 0.42)
                    return CGPoint(x: x + cos(angle) * radius, y: eyeLine + sin(angle) * radius)
                }
                painter.shape(polygon(tips), ink, outlined: false)
                painter.shape(ellipse(x - 2, eyeLine - 4, 4, 4), .white, outlined: false)
            default:
                let isWide = design.parts["eyes"] == "big"
                let pupil = eyeSize * (isWide ? 0.58 : 0.70)
                if isWide {
                    painter.shape(ellipse(x - eyeSize, eyeLine - eyeSize, eyeSize * 2, eyeSize * 2), .white)
                }
                painter.shape(ellipse(x - pupil, eyeLine - pupil, pupil * 2, pupil * 2), ink, outlined: false)
                painter.shape(ellipse(x - pupil * 0.18, eyeLine - pupil * 0.62, pupil * 0.57, pupil * 0.57),
                              .white, outlined: false)
            }
        }

        let mouthLevel = eyeLevel + 0.19
        let x = anatomy.center(at: mouthLevel)
        let y = anatomy.y(at: mouthLevel)
        let halfWidth = anatomy.radius(at: mouthLevel) * (0.24 + 0.19 * sculpt.jaw)
        let depth = 7 + 8 * sculpt.jaw
        if design.parts["mouth"] == "open" {
            painter.shape(ellipse(x - halfWidth, y - 4, halfWidth * 2, depth + 5), ink, outlined: false)
            painter.shape(ellipse(x - halfWidth * 0.51, y + depth * 0.34, halfWidth * 1.02, 5),
                          .pink, outlined: false)
        } else {
            painter.line(Path { path in
                path.move(to: CGPoint(x: x - halfWidth, y: y))
                if design.parts["mouth"] == "cat" {
                    path.addQuadCurve(to: CGPoint(x: x, y: y), control: CGPoint(x: x - halfWidth / 2, y: y + depth))
                    path.addQuadCurve(to: CGPoint(x: x + halfWidth, y: y), control: CGPoint(x: x + halfWidth / 2, y: y + depth))
                } else {
                    path.addQuadCurve(to: CGPoint(x: x + halfWidth, y: y), control: CGPoint(x: x, y: y + depth))
                }
            }, width: 3.5)
            if design.parts["mouth"] == "fang" {
                painter.shape(polygon([
                    CGPoint(x: x - halfWidth * 0.61, y: y + depth * 0.30),
                    CGPoint(x: x - halfWidth * 0.27, y: y + depth * 0.96),
                    CGPoint(x: x + halfWidth * 0.07, y: y + depth * 0.45)
                ]), .white)
            }
        }
    }
}

private struct Anatomy {
    static let floor: CGFloat = 206
    private static let levels: [CGFloat] = [0, 0.13, 0.32, 0.49, 0.66, 0.82, 0.95, 1]

    let width: CGFloat
    let height: CGFloat
    let eyeLevel: CGFloat
    private let radii: [CGFloat]
    private let centers: [CGFloat]

    init(body: String?, sculpt: Sculpt) {
        let profile = Profile(body: body)
        width = profile.width * (0.77 + sculpt.width * 0.46)
        height = min(166, profile.height * (0.81 + sculpt.height * 0.38))
        eyeLevel = profile.eyes
        let halfWidth = width / 2
        var contour = profile.radii
        contour[3] *= 0.93 + sculpt.cheek * 0.14
        contour[4] *= 0.77 + sculpt.cheek * 0.46
        contour[5] *= 0.73 + sculpt.jaw * 0.54
        contour[6] *= 0.67 + sculpt.jaw * 0.66
        radii = contour.map { $0 * halfWidth }
        centers = Self.levels.map { level in
            120 + profile.lean * halfWidth * (1 - 2 * level)
        }
    }

    var top: CGFloat { Self.floor - height }
    func y(at level: CGFloat) -> CGFloat { top + height * level }
    func radius(at level: CGFloat) -> CGFloat { interpolate(radii, at: level) }
    func center(at level: CGFloat) -> CGFloat { interpolate(centers, at: level) }

    var silhouette: Path {
        let right = Self.levels.indices.map { point($0, side: 1) }
        let left = Self.levels.indices.dropFirst().dropLast().reversed().map { point($0, side: -1) }
        let points = right + left
        return Path { path in
            path.move(to: points[0])
            for index in points.indices {
                let p0 = points[(index + points.count - 1) % points.count]
                let p1 = points[index]
                let p2 = points[(index + 1) % points.count]
                let p3 = points[(index + 2) % points.count]
                // Use neighbouring points to keep the contour smooth between the horizontal rings.
                let out = CGPoint(x: p1.x + (p2.x - p0.x) / 6, y: p1.y + (p2.y - p0.y) / 6)
                let incoming = CGPoint(x: p2.x - (p3.x - p1.x) / 6, y: p2.y - (p3.y - p1.y) / 6)
                path.addCurve(to: p2, control1: out, control2: incoming)
            }
            path.closeSubpath()
        }
    }

    private func point(_ ring: Int, side: CGFloat) -> CGPoint {
        CGPoint(x: centers[ring] + side * radii[ring], y: y(at: Self.levels[ring]))
    }

    private func interpolate(_ values: [CGFloat], at level: CGFloat) -> CGFloat {
        let end = Self.levels.dropFirst().firstIndex(where: { level <= $0 }) ?? Self.levels.count - 1
        let start = end - 1
        let fraction = (level - Self.levels[start]) / (Self.levels[end] - Self.levels[start])
        return values[start] + (values[end] - values[start]) * fraction
    }

    private struct Profile {
        let width: CGFloat
        let height: CGFloat
        let eyes: CGFloat
        let lean: CGFloat
        let radii: [CGFloat]

        init(body: String?) {
            switch body {
            case "blob":
                (width, height, eyes, lean, radii) = (151, 124, 0.41, -0.05, [0, 0.57, 0.86, 0.97, 1, 0.91, 0.62, 0])
            case "round":
                (width, height, eyes, lean, radii) = (143, 144, 0.43, 0, [0, 0.67, 0.94, 1, 0.94, 0.76, 0.40, 0])
            case "tall":
                (width, height, eyes, lean, radii) = (99, 153, 0.37, 0, [0, 0.75, 0.98, 1, 0.93, 0.75, 0.42, 0])
            case "pear":
                (width, height, eyes, lean, radii) = (142, 140, 0.37, -0.03, [0, 0.42, 0.56, 0.71, 0.94, 1, 0.58, 0])
            default:
                (width, height, eyes, lean, radii) = (133, 140, 0.41, 0.15, [0, 0.56, 0.82, 0.97, 1, 0.83, 0.42, 0])
            }
        }
    }
}

private struct Painter {
    let canvas: GraphicsContext
    let ink: Color

    func shape(_ path: Path, _ colour: Color, outlined: Bool = true) {
        canvas.fill(path, with: .color(colour))
        if outlined { line(path) }
    }

    func line(_ path: Path, colour: Color? = nil, width: CGFloat = 4.2) {
        canvas.stroke(path, with: .color(colour ?? ink),
                      style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
    }
}

private func ellipse(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat) -> Path {
    Path(ellipseIn: CGRect(x: x, y: y, width: width, height: height))
}

private func polygon(_ points: [CGPoint]) -> Path {
    Path { path in
        path.addLines(points)
        path.closeSubpath()
    }
}

private struct MarkingRandom {
    private var state: UInt64

    init(seed: Int) {
        state = UInt64(truncatingIfNeeded: seed)
    }

    mutating func next() -> CGFloat {
        state &+= 0x9e3779b97f4a7c15
        var bits = state
        bits = (bits ^ (bits >> 30)) &* 0xbf58476d1ce4e5b9
        bits = (bits ^ (bits >> 27)) &* 0x94d049bb133111eb
        return CGFloat(Double((bits ^ (bits >> 31)) >> 11) / 9_007_199_254_740_992)
    }
}
