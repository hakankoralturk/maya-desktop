import AppKit

enum BowlKind: String {
    case food, water
}

/// Tepeden görünen seramik mama ve su kabı. Birimler kedi uzayıyla aynı, orijin kabın ortası.
/// Işık sol üstten gelir (kedideki gibi).
enum BowlArt {
    static let outer: CGFloat = 19       // dışa açılan taban
    static let rim: CGFloat = 15.6       // ağız kenarının dışı
    static let lip: CGFloat = 13.3       // ağız kenarının içi
    static let floor: CGFloat = 9.0      // kabın dibi

    struct Kibble {
        var p: CGPoint
        var rot: CGFloat
        var tone: Int
        var triangle: Bool
    }

    /// Önce dipteki tek kat (tabana yayılır), sonra ortada yükselen yığın. Seviye düştükçe
    /// üstteki taneler önce biter: yığın alçalır, sonra dipteki kat seyrelir.
    static let kibbles: [Kibble] = {
        var rng = SeededRandom(77)
        var list: [Kibble] = []
        func add(_ radius: CGFloat, _ count: Int) {
            for _ in 0..<count {
                let a = rng.next() * 2 * .pi
                let r = sqrt(rng.next()) * radius
                list.append(Kibble(p: CGPoint.polar(a, r), rot: rng.next() * 2 * .pi,
                                   tone: Int(rng.next() * 4) % 4, triangle: rng.next() > 0.55))
            }
        }
        add(11.6, 30)
        add(9.5, 22)
        add(6.8, 16)
        add(4.0, 9)
        return list
    }()

    static let tones = [rgb(176, 106, 52), rgb(150, 86, 42), rgb(196, 130, 70), rgb(128, 72, 36)]
    static let kibbleShadow = rgb(60, 34, 16, 0.32)
    static let kibbleShine = rgb(255, 232, 200, 0.5)
    static let shadow = rgb(26, 18, 14, 0.07)

    static func glaze(_ kind: BowlKind) -> (light: CGColor, dark: CGColor, rim: CGColor, paw: CGColor) {
        switch kind {
        case .food: return (rgb(240, 138, 112), rgb(196, 86, 70), rgb(250, 166, 144), rgb(232, 120, 100, 0.32))
        case .water: return (rgb(112, 172, 230), rgb(62, 118, 190), rgb(156, 202, 242), rgb(90, 150, 214, 0.32))
        }
    }

    static func circle(_ r: CGFloat, _ c: CGPoint = .zero) -> CGPath { Shape.ellipse(c, r, r) }

    /// - Parameters:
    ///   - level: 0…1 dolu
    ///   - fill: dolum animasyonu (başlangıç seviyesi, geçen süre)
    ///   - ripples: su halkaları (geçen süre, merkez)
    ///   - mouth: kedi yerken ağzının kaptaki yeri (taneler kıpırdar)
    static func draw(_ kind: BowlKind, level: CGFloat, time: Double, fill: (from: CGFloat, t: Double)?,
                     ripples: [(age: Double, at: CGPoint)], mouth: CGPoint?, in ctx: CGContext) {
        let light = Rig.screenLight
        let g = glaze(kind)

        // yere düşen yumuşak gölge
        ctx.saveGState()
        ctx.translateBy(x: -light.x * 2.2, y: -light.y * 2.2)
        for grow in [CGFloat(0.3), 1.6, 3.2] {
            ctx.setFillColor(shadow)
            ctx.addPath(circle(outer + grow))
            ctx.fillPath()
        }
        ctx.restoreGState()

        // dışa açılan gövde: ışık tarafı açık, karşısı koyu
        ctx.saveGState()
        ctx.addPath(circle(outer))
        ctx.clip()
        ctx.drawLinearGradient(gradient([g.light, g.dark]), start: light * outer, end: light * -outer, options: [])
        ctx.restoreGState()
        ctx.setStrokeColor(rgb(60, 30, 24, 0.22))
        ctx.setLineWidth(0.6)
        ctx.addPath(circle(outer - 0.3))
        ctx.strokePath()

        // ağız kenarı ve parlaması
        ctx.setFillColor(g.rim)
        ctx.addPath(circle(rim))
        ctx.fillPath()
        ctx.setStrokeColor(rgb(255, 255, 255, 0.6))
        ctx.setLineWidth(1.1)
        let la = light.angle
        ctx.addArc(center: .zero, radius: (rim + lip) / 2, startAngle: la - 0.55, endAngle: la + 0.45, clockwise: false)
        ctx.strokePath()

        // iç çanak: kenarın gölgesi ışık tarafındaki iç duvara düşer
        ctx.saveGState()
        ctx.addPath(circle(lip))
        ctx.clip()
        ctx.drawLinearGradient(gradient([rgb(206, 198, 188), rgb(240, 235, 227), rgb(252, 249, 244)], [0, 0.45, 1]),
                               start: light * lip, end: light * -lip, options: [])
        ctx.setFillColor(rgb(244, 239, 231))
        ctx.addPath(circle(floor, light * -0.6))
        ctx.fillPath()
        drawPaw(ctx, color: g.paw)

        switch kind {
        case .food: drawKibbles(ctx, level: level, time: time, fill: fill, mouth: mouth)
        case .water: drawWater(ctx, level: level, time: time, fill: fill, ripples: ripples)
        }
        // kenarın iç duvara bıraktığı ince gölge
        ctx.setStrokeColor(rgb(70, 50, 40, 0.16))
        ctx.setLineWidth(1.4)
        ctx.addPath(circle(lip))
        ctx.strokePath()
        ctx.restoreGState()
    }

    /// Kap boşalınca dipte görünen pati izi.
    static func drawPaw(_ ctx: CGContext, color: CGColor) {
        ctx.setFillColor(color)
        ctx.addPath(Shape.ellipse(CGPoint(0, -1.4), 2.9, 2.3))
        for (x, y) in [(-2.9, 1.5), (-1.0, 3.0), (1.0, 3.0), (2.9, 1.5)] as [(CGFloat, CGFloat)] {
            ctx.addPath(Shape.ellipse(CGPoint(x, y), 0.95, 1.15))
        }
        ctx.fillPath()
    }

    static func drawKibbles(_ ctx: CGContext, level: CGFloat, time: Double, fill: (from: CGFloat, t: Double)?,
                            mouth: CGPoint?) {
        let n = kibbles.count
        let visible = min(n, Int((level * CGFloat(n)).rounded(.up)))
        guard visible > 0 else { return }
        let already = fill.map { min(visible, Int(($0.from * CGFloat(n)).rounded(.up))) } ?? visible
        for i in 0..<visible {
            let k = kibbles[i]
            var p = k.p
            var size: CGFloat = 1
            var alpha: CGFloat = 1
            if let f = fill, i >= already {
                // yukarıdan (kameraya yakın, büyük) düşer, yerine oturur
                let delay = Double(i - already) / Double(max(1, visible - already)) * 0.8
                let q = clamp(CGFloat((f.t - delay) / 0.28), 0, 1)
                if q <= 0 { continue }
                size = 1 + 0.9 * (1 - q) * (1 - q)
                alpha = min(1, q * 2.5)
                p = p + CGPoint(-2, 3) * (1 - q)
            }
            if let m = mouth, p.distance(to: m) < 5.5 {
                p = p + CGPoint(sin(CGFloat(time) * 31 + CGFloat(i)), cos(CGFloat(time) * 27 + CGFloat(i))) * 0.35
            }
            let shape = k.triangle ? triangle(p, 2.1 * size, k.rot) : Shape.ellipse(p, 1.95 * size, 1.65 * size, rotation: k.rot)
            ctx.saveGState()
            if alpha < 1 { ctx.setAlpha(alpha) }
            ctx.saveGState()
            ctx.translateBy(x: 0.55 * size, y: -0.7 * size)
            ctx.setFillColor(kibbleShadow)
            ctx.addPath(shape)
            ctx.fillPath()
            ctx.restoreGState()
            ctx.setFillColor(tones[k.tone])
            ctx.addPath(shape)
            ctx.fillPath()
            ctx.setFillColor(kibbleShine)
            ctx.addPath(Shape.ellipse(p + CGPoint(-0.55, 0.6) * size, 0.75 * size, 0.5 * size, rotation: -0.6))
            ctx.fillPath()
            ctx.restoreGState()
        }
    }

    static func triangle(_ c: CGPoint, _ r: CGFloat, _ rot: CGFloat) -> CGPath {
        // köşeleri yuvarlatılmış üçgen: kenar ortalarından geçer, köşeler kontrol noktası
        let pts = (0..<3).map { c + CGPoint.polar(rot + CGFloat($0) * 2 * .pi / 3, r) }
        let p = CGMutablePath()
        p.move(to: pts[2].lerp(pts[0], 0.5))
        for i in 0..<3 { p.addQuadCurve(to: pts[i].lerp(pts[(i + 1) % 3], 0.5), control: pts[i]) }
        p.closeSubpath()
        return p
    }

    static func drawWater(_ ctx: CGContext, level: CGFloat, time: Double, fill: (from: CGFloat, t: Double)?,
                          ripples: [(age: Double, at: CGPoint)]) {
        var lv = level
        var slosh: CGFloat = 0
        if let f = fill {
            let q = clamp(CGFloat(f.t / 1.1), 0, 1)
            lv = lerp(f.from, level, smoothstep(q))
            slosh = 1 - q
        }
        guard lv > 0.005 else { return }
        // dolu kapta su eğimli iç duvarı da örter
        let r = lerp(floor + 0.5, lip - 0.35, sqrt(lv))
        let surface = circle(r)
        ctx.saveGState()
        ctx.addPath(surface)
        ctx.clip()
        ctx.drawRadialGradient(gradient([rgb(64, 132, 204, 0.72 + 0.12 * lv), rgb(120, 184, 238, 0.5)]),
                               startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: r, options: [])
        // halkalar
        ctx.setLineWidth(0.6)
        for rp in ripples {
            let q = CGFloat(rp.age / 1.1)
            guard q < 1 else { continue }
            ctx.setStrokeColor(rgb(255, 255, 255, 0.6 * (1 - q)))
            ctx.addPath(circle(1 + 11 * q, rp.at))
            ctx.strokePath()
        }
        // yüzeyde gökyüzü yansıması
        let wob = slosh * sin(CGFloat(time) * 13) * 1.2
        let light = Rig.screenLight
        ctx.setFillColor(rgb(255, 255, 255, 0.32))
        ctx.addPath(Shape.ellipse(light * (r * 0.42) + light.perp * wob, r * 0.34, r * 0.11, rotation: light.angle + .pi / 2))
        ctx.fillPath()
        ctx.restoreGState()
        ctx.setStrokeColor(rgb(255, 255, 255, 0.45))
        ctx.setLineWidth(0.5)
        ctx.addPath(surface)
        ctx.strokePath()
    }
}

/// Masaüstündeki tek bir kap: pencere, durum ve etkileşim.
@MainActor
final class Bowl {
    let kind: BowlKind
    let panel: OverlayPanel
    let view: BowlView
    var center: CGPoint
    var level: Double
    var scale: CGFloat = 1
    var onMoved: (() -> Void)?
    var onClick: (() -> Void)?

    private var fillFrom: CGFloat = 0
    private var fillStart: Double?
    private var shakeStart: Double?
    private var ripples: [(t0: Double, at: CGPoint)] = []
    private var nextRipple: Double = 0
    private var time: Double = 0
    private var mouth: CGPoint?
    var isAnimating: Bool { fillStart != nil || shakeStart != nil || !ripples.isEmpty }

    static let baseSize = CGSize(width: 64, height: 64)
    static let hitRadius: CGFloat = 21

    init(kind: BowlKind, center: CGPoint, level: Double, scale: CGFloat) {
        self.kind = kind
        self.center = center
        self.level = level
        self.scale = scale
        panel = OverlayPanel(size: Bowl.baseSize)
        view = BowlView(frame: CGRect(origin: .zero, size: Bowl.baseSize))
        panel.contentView = view
        view.bowl = self
        layout()
    }

    var info: BowlInfo { BowlInfo(center: center, level: level) }

    /// Kabı doldurur. Zaten doluysa kap sallanır ve taneler/su kıpırdar: tıklamanın karşılığı hep görünür.
    func fill() {
        if level >= 0.995 {
            shakeStart = time
            if kind == .water { ripples.append((time, .zero)) }
        } else {
            fillFrom = CGFloat(level)
            fillStart = time
            level = 1
            if kind == .water { nextRipple = time }
        }
        view.needsDisplay = true
    }

    func layout() {
        let s = scale
        let size = CGSize(width: Bowl.baseSize.width * s, height: Bowl.baseSize.height * s)
        let origin = center - CGPoint(size.width / 2, size.height / 2)
        let bs = panel.backingScaleFactor
        let snapped = CGPoint((origin.x * bs).rounded() / bs, (origin.y * bs).rounded() / bs)
        if panel.frame.size != size || panel.frame.origin != snapped {
            panel.setFrame(CGRect(origin: snapped, size: size), display: false)
            view.frame = CGRect(origin: .zero, size: size)
        }
        view.offset = origin - snapped
        view.needsDisplay = true
    }

    /// Her karede çağrılır; yalnızca bir şey değişiyorsa yeniden çizer.
    /// `mouth`: kedi bu kaptan yiyip içerken ağzının dünyadaki yeri.
    func update(_ dt: Double, mouthWorld: CGPoint?) {
        time += dt
        mouth = mouthWorld.map { ($0 - center) * (1 / scale) }
        var animating = false
        if let f = fillStart {
            if time - f > 1.6 { fillStart = nil } else { animating = true }
            if kind == .water, time - f < 0.9, time >= nextRipple {
                ripples.append((time, CGPoint(CGFloat.random(in: -1.5...1.5), CGFloat.random(in: -1.5...1.5))))
                nextRipple = time + 0.14
            }
        }
        if let sh = shakeStart {
            if time - sh > 0.5 { shakeStart = nil } else { animating = true }
        }
        if kind == .water, let m = mouth, time >= nextRipple {
            ripples.append((time, m))
            nextRipple = time + 0.33
        }
        ripples.removeAll { time - $0.t0 > 1.1 }
        if !ripples.isEmpty { animating = true }
        if animating || mouth != nil { view.needsDisplay = true }
    }

    func draw(in ctx: CGContext) {
        let fillState: (from: CGFloat, t: Double)? = fillStart.map { (fillFrom, time - $0) }
        if let sh = shakeStart {
            let k = CGFloat(time - sh)
            ctx.translateBy(x: 1.3 * sin(k * 48) * (1 - k / 0.5), y: 0)
        }
        BowlArt.draw(kind, level: CGFloat(level), time: time, fill: fillState,
                     ripples: ripples.map { (time - $0.t0, $0.at) }, mouth: kind == .food ? mouth : nil, in: ctx)
    }

    func hitTest(_ global: CGPoint) -> Bool {
        global.distance(to: center) <= Bowl.hitRadius * scale
    }
}

final class BowlView: NSView {
    weak var bowl: Bowl?
    var offset = CGPoint.zero
    private var pressPoint: CGPoint?
    private var grabOffset = CGPoint.zero
    private var dragged = false
    var isDragging: Bool { pressPoint != nil }

    override var isFlipped: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext, let bowl else { return }
        ctx.saveGState()
        ctx.translateBy(x: bounds.midX + offset.x, y: bounds.midY + offset.y)
        MainActor.assumeIsolated {
            ctx.scaleBy(x: bowl.scale, y: bowl.scale)
            bowl.draw(in: ctx)
        }
        ctx.restoreGState()
    }

    override func mouseDown(with event: NSEvent) {
        if event.modifierFlags.contains(.control) { (window as? OverlayPanel)?.onMenu?(); return }
        guard let bowl else { return }
        let m = NSEvent.mouseLocation
        pressPoint = m
        dragged = false
        MainActor.assumeIsolated { grabOffset = bowl.center - m }
    }

    override func mouseDragged(with event: NSEvent) {
        guard let bowl, let p = pressPoint else { return }
        let m = NSEvent.mouseLocation
        if !dragged && m.distance(to: p) > 4 {
            dragged = true
            NSCursor.closedHand.push()
        }
        if dragged {
            MainActor.assumeIsolated {
                bowl.center = m + grabOffset
                bowl.layout()
            }
        }
    }

    override func mouseUp(with event: NSEvent) {
        guard let bowl, pressPoint != nil else { return }
        if dragged { NSCursor.pop() }
        let wasDrag = dragged
        pressPoint = nil
        dragged = false
        MainActor.assumeIsolated {
            if wasDrag { bowl.onMoved?() } else { bowl.onClick?() }
        }
    }
}
