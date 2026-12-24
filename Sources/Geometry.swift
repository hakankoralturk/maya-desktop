import CoreGraphics
import Foundation

// MARK: - Vektör yardımcıları

extension CGPoint {
    @inline(__always) static func + (a: CGPoint, b: CGPoint) -> CGPoint { CGPoint(x: a.x + b.x, y: a.y + b.y) }
    @inline(__always) static func - (a: CGPoint, b: CGPoint) -> CGPoint { CGPoint(x: a.x - b.x, y: a.y - b.y) }
    @inline(__always) static func * (a: CGPoint, s: CGFloat) -> CGPoint { CGPoint(x: a.x * s, y: a.y * s) }
    @inline(__always) static func * (s: CGFloat, a: CGPoint) -> CGPoint { CGPoint(x: a.x * s, y: a.y * s) }
    @inline(__always) static prefix func - (a: CGPoint) -> CGPoint { CGPoint(x: -a.x, y: -a.y) }
    static func += (a: inout CGPoint, b: CGPoint) { a = a + b }

    init(_ x: CGFloat, _ y: CGFloat) { self.init(x: x, y: y) }

    var length: CGFloat { hypot(x, y) }
    var normalized: CGPoint {
        let l = length
        return l > 1e-6 ? CGPoint(x: x / l, y: y / l) : CGPoint(x: 1, y: 0)
    }
    /// +90° döndürülmüş hali (y yukarı koordinatlarda sola dik).
    var perp: CGPoint { CGPoint(x: -y, y: x) }
    var angle: CGFloat { atan2(y, x) }

    static func polar(_ a: CGFloat, _ r: CGFloat = 1) -> CGPoint { CGPoint(x: cos(a) * r, y: sin(a) * r) }

    func rotated(_ a: CGFloat) -> CGPoint {
        let c = cos(a), s = sin(a)
        return CGPoint(x: x * c - y * s, y: x * s + y * c)
    }
    func distance(to b: CGPoint) -> CGFloat { (self - b).length }
    func lerp(_ b: CGPoint, _ t: CGFloat) -> CGPoint { self + (b - self) * t }
    func clampedLength(_ m: CGFloat) -> CGPoint {
        let l = length
        return l > m ? self * (m / l) : self
    }
}

@inline(__always) func deg(_ d: CGFloat) -> CGFloat { d * .pi / 180 }
@inline(__always) func lerp(_ a: CGFloat, _ b: CGFloat, _ t: CGFloat) -> CGFloat { a + (b - a) * t }
@inline(__always) func clamp<T: Comparable>(_ v: T, _ lo: T, _ hi: T) -> T { min(max(v, lo), hi) }
@inline(__always) func smoothstep(_ t: CGFloat) -> CGFloat {
    let x = clamp(t, 0, 1)
    return x * x * (3 - 2 * x)
}
/// Kare hızından bağımsız üstel yaklaşma katsayısı.
@inline(__always) func approach(_ rate: CGFloat, _ dt: Double) -> CGFloat { 1 - exp(-rate * CGFloat(dt)) }
@inline(__always) func damp(_ v: CGFloat, _ target: CGFloat, _ rate: CGFloat, _ dt: Double) -> CGFloat {
    v + (target - v) * approach(rate, dt)
}
@inline(__always) func damp(_ v: CGPoint, _ target: CGPoint, _ rate: CGFloat, _ dt: Double) -> CGPoint {
    v + (target - v) * approach(rate, dt)
}
/// İki açı arasındaki en kısa fark (-π…π).
func angleDiff(_ a: CGFloat, _ b: CGFloat) -> CGFloat {
    var d = (a - b).truncatingRemainder(dividingBy: 2 * .pi)
    if d > .pi { d -= 2 * .pi }
    if d < -.pi { d += 2 * .pi }
    return d
}
func rnd(_ a: Double, _ b: Double) -> Double { Double.random(in: a...b) }
func chance(_ p: Double) -> Bool { Double.random(in: 0..<1) < p }

/// Her seferinde aynı sırayı üreten küçük rastgele sayı üreteci (desenler kare kare titremesin diye).
struct SeededRandom {
    private var state: UInt64
    init(_ seed: UInt64) { state = (seed &+ 0x9E37_79B9_7F4A_7C15) &* 0xBF58_476D_1CE4_E5B9 | 1 }
    mutating func next() -> CGFloat {
        state ^= state << 13
        state ^= state >> 7
        state ^= state << 17
        return CGFloat(state % 1_000_000) / 1_000_000
    }
}

// MARK: - Şekiller

enum Shape {
    /// Noktalardan geçen kapalı, yumuşak (Catmull-Rom) eğri.
    static func smoothClosed(_ p: [CGPoint], tension: CGFloat = 1) -> CGMutablePath {
        let path = CGMutablePath()
        let n = p.count
        guard n > 2 else { return path }
        path.move(to: p[0])
        for i in 0..<n {
            let p0 = p[(i - 1 + n) % n], p1 = p[i], p2 = p[(i + 1) % n], p3 = p[(i + 2) % n]
            path.addCurve(to: p2,
                          control1: p1 + (p2 - p0) * (tension / 6),
                          control2: p2 - (p3 - p1) * (tension / 6))
        }
        path.closeSubpath()
        return path
    }

    /// Noktalardan geçen açık, yumuşak eğri.
    static func smoothOpen(_ p: [CGPoint], tension: CGFloat = 1) -> CGMutablePath {
        let path = CGMutablePath()
        guard p.count > 1 else { return path }
        path.move(to: p[0])
        for i in 0..<(p.count - 1) {
            let p0 = p[max(i - 1, 0)], p1 = p[i], p2 = p[i + 1], p3 = p[min(i + 2, p.count - 1)]
            path.addCurve(to: p2,
                          control1: p1 + (p2 - p0) * (tension / 6),
                          control2: p2 - (p3 - p1) * (tension / 6))
        }
        return path
    }

    /// İki ucu farklı yarıçaplı yuvarlak "hap" (bacak ve kuyruk parçaları). Saat yönünün tersine.
    static func capsule(_ a: CGPoint, _ ra: CGFloat, _ b: CGPoint, _ rb: CGFloat) -> CGMutablePath {
        let path = CGMutablePath()
        let d = a.distance(to: b)
        if d <= abs(ra - rb) + 0.01 {
            let (c, r) = ra >= rb ? (a, ra) : (b, rb)
            return ellipse(c, r, r)
        }
        let base = (b - a).angle
        let th = acos(clamp((ra - rb) / d, -1, 1))
        path.addArc(center: a, radius: ra, startAngle: base + th, endAngle: base + 2 * .pi - th, clockwise: false)
        path.addArc(center: b, radius: rb, startAngle: base - th, endAngle: base + th, clockwise: false)
        path.closeSubpath()
        return path
    }

    /// Saat yönünün tersine çizilmiş elips (birleşik kırpmalarda delik oluşmasın diye).
    static func ellipse(_ c: CGPoint, _ rx: CGFloat, _ ry: CGFloat, rotation: CGFloat = 0) -> CGMutablePath {
        let k: CGFloat = 0.552_284_75
        let t = CGAffineTransform(translationX: c.x, y: c.y).rotated(by: rotation)
        let path = CGMutablePath()
        path.move(to: CGPoint(rx, 0), transform: t)
        path.addCurve(to: CGPoint(0, ry), control1: CGPoint(rx, ry * k), control2: CGPoint(rx * k, ry), transform: t)
        path.addCurve(to: CGPoint(-rx, 0), control1: CGPoint(-rx * k, ry), control2: CGPoint(-rx, ry * k), transform: t)
        path.addCurve(to: CGPoint(0, -ry), control1: CGPoint(-rx, -ry * k), control2: CGPoint(-rx * k, -ry), transform: t)
        path.addCurve(to: CGPoint(rx, 0), control1: CGPoint(rx * k, -ry), control2: CGPoint(rx, -ry * k), transform: t)
        path.closeSubpath()
        return path
    }

    /// Kapalı bir nokta halkasını dışa doğru `g` kadar şişirir (yaklaşık ofset eğrisi).
    /// Dış hatları kontur yerine dolgu ile çizmek için kullanılır: çok daha ucuzdur.
    static func inflated(_ p: [CGPoint], by g: CGFloat) -> [CGPoint] {
        let n = p.count
        guard n > 2, g != 0 else { return p }
        var area: CGFloat = 0
        for i in 0..<n { area += p[i].x * p[(i + 1) % n].y - p[(i + 1) % n].x * p[i].y }
        let outward: CGFloat = area >= 0 ? -1 : 1
        return (0..<n).map { i in
            let t = (p[(i + 1) % n] - p[(i - 1 + n) % n]).normalized
            return p[i] + t.perp * (g * outward)
        }
    }

    /// Organik, düzensiz leke (kedinin renkli benekleri).
    static func blob(_ c: CGPoint, _ rx: CGFloat, _ ry: CGFloat, rotation: CGFloat = 0,
                     seed: UInt64, wobble: CGFloat = 0.2, count: Int = 9) -> CGMutablePath {
        var rng = SeededRandom(seed)
        var pts: [CGPoint] = []
        pts.reserveCapacity(count)
        for i in 0..<count {
            let t = CGFloat(i) / CGFloat(count) * 2 * .pi + rng.next() * 0.25
            let f = 1 + (rng.next() * 2 - 1) * wobble
            pts.append(c + CGPoint(cos(t) * rx * f, sin(t) * ry * f).rotated(rotation))
        }
        return smoothClosed(pts)
    }

    /// Çokgeni saat yönünün tersine olacak şekilde çizer.
    static func polygonCCW(_ pts: [CGPoint]) -> CGMutablePath {
        var area: CGFloat = 0
        for i in 0..<pts.count {
            let a = pts[i], b = pts[(i + 1) % pts.count]
            area += a.x * b.y - b.x * a.y
        }
        let ordered = area >= 0 ? pts : pts.reversed()
        let path = CGMutablePath()
        path.addLines(between: ordered)
        path.closeSubpath()
        return path
    }
}

// MARK: - Renk

func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: r / 255, green: g / 255, blue: b / 255, alpha: a)
}

func gradient(_ colors: [CGColor], _ locations: [CGFloat]? = nil) -> CGGradient {
    CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: colors as CFArray, locations: locations)!
}
