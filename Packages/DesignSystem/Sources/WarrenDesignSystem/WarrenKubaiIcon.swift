import CoreGraphics
import Foundation
import SwiftUI

/// Renders a 24×24 Kubai line icon (`kubai087/kubai-icons`, MIT) natively in
/// SwiftUI with crisp Retina stroke/fill rendering.
///
/// When `size` is provided, the icon takes an explicit square frame of
/// `size × size`. When `size` is `nil`, the icon inherits its optical box from
/// the surrounding `.font(...)` modifier (matching `Image(systemName:)` sizing
/// and baseline behavior) while rendering 100% Kubai vector paths.
public struct WarrenKubaiIcon: View {
    private let icon: WarrenKubaiIconName?
    private let fallbackSystemName: String?
    private let size: CGFloat?
    private let lineWidth: CGFloat

    public init(
        _ icon: WarrenKubaiIconName,
        size: CGFloat? = nil,
        lineWidth: CGFloat = 1.6
    ) {
        self.icon = icon
        self.fallbackSystemName = nil
        self.size = size
        self.lineWidth = lineWidth
    }

    public init(
        systemName: String,
        size: CGFloat? = nil,
        lineWidth: CGFloat = 1.6
    ) {
        self.icon = WarrenKubaiIconCatalog.icon(forSystemName: systemName)
        self.fallbackSystemName = systemName
        self.size = size
        self.lineWidth = lineWidth
    }

    public var body: some View {
        if let icon {
            if let size {
                canvas(for: icon)
                    .frame(width: size, height: size)
                    .accessibilityHidden(true)
            } else {
                // Hidden SF square establishes the exact optical box and baseline
                // for any `.font(.system(size: ...))` modifier without drawing
                // any SF Symbol pixels.
                Image(systemName: "square")
                    .hidden()
                    .overlay {
                        canvas(for: icon)
                    }
                    .accessibilityHidden(true)
            }
        } else if let fallbackSystemName {
            if let size {
                Image(systemName: fallbackSystemName)
                    .font(.system(size: size))
                    .frame(width: size, height: size)
            } else {
                Image(systemName: fallbackSystemName)
            }
        }
    }

    private func canvas(for icon: WarrenKubaiIconName) -> some View {
        let compiled = WarrenKubaiPathCache.paths(for: icon)
        let strokeWidth = lineWidth
        return Canvas { context, canvasSize in
            let side = min(canvasSize.width, canvasSize.height)
            guard side > 0 else { return }
            let scale = side / 24
            let dx = (canvasSize.width - side) / 2
            let dy = (canvasSize.height - side) / 2
            let transform = CGAffineTransform(translationX: dx, y: dy)
                .scaledBy(x: scale, y: scale)
            let style = StrokeStyle(
                lineWidth: strokeWidth * scale,
                lineCap: .round,
                lineJoin: .round
            )
            for item in compiled {
                let path = Path(item.cgPath).applying(transform)
                if item.isSolid {
                    context.fill(path, with: .foreground)
                } else {
                    context.stroke(path, with: .foreground, style: style)
                }
            }
        }
    }
}

private struct CompiledKubaiPath: @unchecked Sendable {
    let cgPath: CGPath
    let isSolid: Bool
}

private enum WarrenKubaiPathCache {
    private static let lock = NSLock()
    private static nonisolated(unsafe) var storage: [WarrenKubaiIconName: [CompiledKubaiPath]] = [:]

    static func paths(for icon: WarrenKubaiIconName) -> [CompiledKubaiPath] {
        lock.lock()
        if let cached = storage[icon] {
            lock.unlock()
            return cached
        }
        lock.unlock()

        let built = WarrenKubaiIconCatalog.segments(for: icon).map { segment in
            CompiledKubaiPath(
                cgPath: WarrenSVGPathParser.parse(segment.d),
                isSolid: segment.isSolid
            )
        }

        lock.lock()
        storage[icon] = built
        lock.unlock()
        return built
    }
}

/// Minimal, allocation-light SVG 1.1 path parser supporting all commands emitted
/// by `kubai-icons` (`M/m`, `L/l`, `H/h`, `V/v`, `C/c`, `S/s`, `Q/q`, `T/t`,
/// `A/a`, `Z/z`).
enum WarrenSVGPathParser {
    static func parse(_ d: String) -> CGPath {
        let path = CGMutablePath()
        let tokens = tokenize(d)
        var index = 0
        var command: Character = " "
        var current = CGPoint.zero
        var subpathStart = CGPoint.zero
        var lastCubicControl: CGPoint?
        var lastQuadControl: CGPoint?

        func nextNumber() -> CGFloat? {
            guard index < tokens.count else { return nil }
            if case .number(let value) = tokens[index] {
                index += 1
                return value
            }
            return nil
        }

        func nextFlag() -> Bool? {
            guard let n = nextNumber() else { return nil }
            return n != 0
        }

        while index < tokens.count {
            if case .command(let cmd) = tokens[index] {
                command = cmd
                index += 1
            }

            switch command {
            case "M", "m":
                guard let x = nextNumber(), let y = nextNumber() else { break }
                let pt = command == "m"
                    ? CGPoint(x: current.x + x, y: current.y + y)
                    : CGPoint(x: x, y: y)
                path.move(to: pt)
                current = pt
                subpathStart = pt
                lastCubicControl = nil
                lastQuadControl = nil
                // Subsequent coordinate pairs after M/m are implicit L/l.
                command = command == "m" ? "l" : "L"

            case "L", "l":
                guard let x = nextNumber(), let y = nextNumber() else { break }
                let pt = command == "l"
                    ? CGPoint(x: current.x + x, y: current.y + y)
                    : CGPoint(x: x, y: y)
                path.addLine(to: pt)
                current = pt
                lastCubicControl = nil
                lastQuadControl = nil

            case "H", "h":
                guard let x = nextNumber() else { break }
                let pt = CGPoint(x: command == "h" ? current.x + x : x, y: current.y)
                path.addLine(to: pt)
                current = pt
                lastCubicControl = nil
                lastQuadControl = nil

            case "V", "v":
                guard let y = nextNumber() else { break }
                let pt = CGPoint(x: current.x, y: command == "v" ? current.y + y : y)
                path.addLine(to: pt)
                current = pt
                lastCubicControl = nil
                lastQuadControl = nil

            case "C", "c":
                guard let x1 = nextNumber(), let y1 = nextNumber(),
                      let x2 = nextNumber(), let y2 = nextNumber(),
                      let x = nextNumber(), let y = nextNumber() else { break }
                let rel = command == "c"
                let c1 = rel ? CGPoint(x: current.x + x1, y: current.y + y1) : CGPoint(x: x1, y: y1)
                let c2 = rel ? CGPoint(x: current.x + x2, y: current.y + y2) : CGPoint(x: x2, y: y2)
                let end = rel ? CGPoint(x: current.x + x, y: current.y + y) : CGPoint(x: x, y: y)
                path.addCurve(to: end, control1: c1, control2: c2)
                current = end
                lastCubicControl = c2
                lastQuadControl = nil

            case "S", "s":
                guard let x2 = nextNumber(), let y2 = nextNumber(),
                      let x = nextNumber(), let y = nextNumber() else { break }
                let rel = command == "s"
                let c1: CGPoint
                if let prev = lastCubicControl {
                    c1 = CGPoint(x: 2 * current.x - prev.x, y: 2 * current.y - prev.y)
                } else {
                    c1 = current
                }
                let c2 = rel ? CGPoint(x: current.x + x2, y: current.y + y2) : CGPoint(x: x2, y: y2)
                let end = rel ? CGPoint(x: current.x + x, y: current.y + y) : CGPoint(x: x, y: y)
                path.addCurve(to: end, control1: c1, control2: c2)
                current = end
                lastCubicControl = c2
                lastQuadControl = nil

            case "Q", "q":
                guard let x1 = nextNumber(), let y1 = nextNumber(),
                      let x = nextNumber(), let y = nextNumber() else { break }
                let rel = command == "q"
                let c = rel ? CGPoint(x: current.x + x1, y: current.y + y1) : CGPoint(x: x1, y: y1)
                let end = rel ? CGPoint(x: current.x + x, y: current.y + y) : CGPoint(x: x, y: y)
                path.addQuadCurve(to: end, control: c)
                current = end
                lastQuadControl = c
                lastCubicControl = nil

            case "T", "t":
                guard let x = nextNumber(), let y = nextNumber() else { break }
                let rel = command == "t"
                let c: CGPoint
                if let prev = lastQuadControl {
                    c = CGPoint(x: 2 * current.x - prev.x, y: 2 * current.y - prev.y)
                } else {
                    c = current
                }
                let end = rel ? CGPoint(x: current.x + x, y: current.y + y) : CGPoint(x: x, y: y)
                path.addQuadCurve(to: end, control: c)
                current = end
                lastQuadControl = c
                lastCubicControl = nil

            case "A", "a":
                guard let rx = nextNumber(), let ry = nextNumber(),
                      let xAxisRotation = nextNumber(),
                      let largeArc = nextFlag(), let sweep = nextFlag(),
                      let x = nextNumber(), let y = nextNumber() else { break }
                let end = command == "a"
                    ? CGPoint(x: current.x + x, y: current.y + y)
                    : CGPoint(x: x, y: y)
                addSVGArc(
                    to: path,
                    from: current,
                    to: end,
                    rx: rx,
                    ry: ry,
                    xAxisRotationDegrees: xAxisRotation,
                    largeArc: largeArc,
                    sweep: sweep
                )
                current = end
                lastCubicControl = nil
                lastQuadControl = nil

            case "Z", "z":
                path.closeSubpath()
                current = subpathStart
                lastCubicControl = nil
                lastQuadControl = nil

            default:
                index += 1
            }
        }
        return path
    }

    private enum Token {
        case command(Character)
        case number(CGFloat)
    }

    private static func tokenize(_ d: String) -> [Token] {
        var result: [Token] = []
        let chars = Array(d.unicodeScalars)
        let count = chars.count
        var i = 0

        func isDigit(_ s: UnicodeScalar) -> Bool {
            s.value >= 48 && s.value <= 57
        }

        while i < count {
            let c = chars[i]
            if c == " " || c == "\t" || c == "\n" || c == "\r" || c == "," {
                i += 1
                continue
            }
            if (c.value >= 65 && c.value <= 90) || (c.value >= 97 && c.value <= 122) {
                result.append(.command(Character(c)))
                i += 1
                continue
            }
            let start = i
            if c == "+" || c == "-" {
                i += 1
            }
            var hasDot = false
            while i < count {
                let ch = chars[i]
                if isDigit(ch) {
                    i += 1
                } else if ch == "." && !hasDot {
                    hasDot = true
                    i += 1
                } else {
                    break
                }
            }
            if i < count && (chars[i] == "e" || chars[i] == "E") {
                i += 1
                if i < count && (chars[i] == "+" || chars[i] == "-") {
                    i += 1
                }
                while i < count && isDigit(chars[i]) {
                    i += 1
                }
            }
            if i == start {
                i += 1
                continue
            }
            let str = String(String.UnicodeScalarView(chars[start..<i]))
            if let value = Double(str) {
                result.append(.number(CGFloat(value)))
            }
        }
        return result
    }

    /// Converts an SVG elliptical arc (W3C SVG 1.1 F.6.5) into cubic Bezier
    /// curves appended to `path`.
    private static func addSVGArc(
        to path: CGMutablePath,
        from start: CGPoint,
        to end: CGPoint,
        rx rawRx: CGFloat,
        ry rawRy: CGFloat,
        xAxisRotationDegrees: CGFloat,
        largeArc: Bool,
        sweep: Bool
    ) {
        if start == end { return }
        var rx = abs(Double(rawRx))
        var ry = abs(Double(rawRy))
        if rx < 1e-9 || ry < 1e-9 {
            path.addLine(to: end)
            return
        }

        let phi = Double(xAxisRotationDegrees) * .pi / 180.0
        let cosPhi = cos(phi)
        let sinPhi = sin(phi)

        let dx2 = (Double(start.x) - Double(end.x)) / 2.0
        let dy2 = (Double(start.y) - Double(end.y)) / 2.0
        let x1p = cosPhi * dx2 + sinPhi * dy2
        let y1p = -sinPhi * dx2 + cosPhi * dy2

        let rxSq = rx * rx
        let rySq = ry * ry
        let x1pSq = x1p * x1p
        let y1pSq = y1p * y1p

        let lambda = x1pSq / rxSq + y1pSq / rySq
        if lambda > 1.0 {
            let root = sqrt(lambda)
            rx *= root
            ry *= root
        }

        let rx2 = rx * rx
        let ry2 = ry * ry
        let num = max(0.0, rx2 * ry2 - rx2 * y1pSq - ry2 * x1pSq)
        let den = rx2 * y1pSq + ry2 * x1pSq
        let factor = (largeArc == sweep ? -1.0 : 1.0) * (den > 0 ? sqrt(num / den) : 0.0)
        let cxp = factor * (rx * y1p / ry)
        let cyp = factor * (-ry * x1p / rx)

        let cx = cosPhi * cxp - sinPhi * cyp + (Double(start.x) + Double(end.x)) / 2.0
        let cy = sinPhi * cxp + cosPhi * cyp + (Double(start.y) + Double(end.y)) / 2.0

        func vectorAngle(ux: Double, uy: Double, vx: Double, vy: Double) -> Double {
            let dot = ux * vx + uy * vy
            let mag = sqrt((ux * ux + uy * uy) * (vx * vx + vy * vy))
            let ratio = max(-1.0, min(1.0, mag > 0 ? dot / mag : 1.0))
            let sign = (ux * vy - uy * vx) < 0 ? -1.0 : 1.0
            return sign * acos(ratio)
        }

        let ux = (x1p - cxp) / rx
        let uy = (y1p - cyp) / ry
        let vx = (-x1p - cxp) / rx
        let vy = (-y1p - cyp) / ry

        let theta1 = vectorAngle(ux: 1, uy: 0, vx: ux, vy: uy)
        var deltaTheta = vectorAngle(ux: ux, uy: uy, vx: vx, vy: vy)
        if !sweep && deltaTheta > 0 {
            deltaTheta -= 2.0 * .pi
        } else if sweep && deltaTheta < 0 {
            deltaTheta += 2.0 * .pi
        }

        let segments = max(1, Int(ceil(abs(deltaTheta) / (.pi / 2.0))))
        let delta = deltaTheta / Double(segments)
        let alpha = (4.0 / 3.0) * tan(delta / 4.0)

        var angle = theta1
        for _ in 0..<segments {
            let nextAngle = angle + delta
            let cosA = cos(angle), sinA = sin(angle)
            let cosB = cos(nextAngle), sinB = sin(nextAngle)

            let p1x = cosA - alpha * sinA
            let p1y = sinA + alpha * cosA
            let p2x = cosB + alpha * sinB
            let p2y = sinB - alpha * cosB
            let p3x = cosB
            let p3y = sinB

            func mapPoint(_ px: Double, _ py: Double) -> CGPoint {
                let x = cosPhi * rx * px - sinPhi * ry * py + cx
                let y = sinPhi * rx * px + cosPhi * ry * py + cy
                return CGPoint(x: x, y: y)
            }

            path.addCurve(
                to: mapPoint(p3x, p3y),
                control1: mapPoint(p1x, p1y),
                control2: mapPoint(p2x, p2y)
            )
            angle = nextAngle
        }
    }
}
