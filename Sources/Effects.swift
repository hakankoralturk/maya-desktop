import AppKit

/// Kalpler, uyku "z"leri, konuşma balonu ve iniş tozu. Konumlar dünya (ekran) koordinatında.
@MainActor
final class Effects {
    struct Particle {
        enum Kind { case heart, z, dust }
        var kind: Kind
        var pos: CGPoint
        var vel: CGPoint
        var age: Double = 0
        var life: Double
        var size: CGFloat
        var phase: CGFloat
    }

    struct Bubble {
        var text: String
        var age: Double = 0
        var life: Double = 3.2
    }

    private(set) var particles: [Particle] = []
    private(set) var bubble: Bubble?
    var bubbleAnchor = CGPoint.zero
    var bubbleSide: CGFloat = 1
    var isEmpty: Bool { particles.isEmpty && bubble == nil }
    /// Uyku "z"leri yavaş süzülür; diğer efektler akıcı çizilmeli.
    var needsSmoothMotion: Bool { bubble != nil || particles.contains { $0.kind != .z } }

    func hearts(at p: CGPoint, scale s: CGFloat, count: Int) {
        for i in 0..<count {
            particles.append(Particle(
                kind: .heart,
                pos: p + CGPoint(CGFloat.random(in: -10...10) * s, CGFloat(i) * -6 * s),
                vel: CGPoint(CGFloat.random(in: -8...8) * s, CGFloat.random(in: 34...46) * s),
                life: rnd(1.4, 1.9), size: CGFloat.random(in: 5.5...7.5) * max(s, 0.8),
                phase: CGFloat.random(in: 0...6)))
        }
    }

    func z(at p: CGPoint, scale s: CGFloat, facing: CGFloat) {
        particles.append(Particle(
            kind: .z, pos: p, vel: CGPoint(facing * 9 * s, 16 * s),
            life: 2.6, size: 9 * max(s, 0.8), phase: CGFloat.random(in: 0...6)))
    }

    /// Yere konunca gövdenin çevresinden dışa doğru yayılan toz.
    func dust(at p: CGPoint, scale s: CGFloat) {
        for k in 0..<9 {
            let a = CGFloat(k) / 9 * 2 * .pi + CGFloat.random(in: -0.25...0.25)
            let dir = CGPoint.polar(a)
            particles.append(Particle(
                kind: .dust, pos: p + CGPoint(dir.x * 22, dir.y * 15) * s,
                vel: dir * (CGFloat.random(in: 18...34) * s),
                life: rnd(0.45, 0.7), size: CGFloat.random(in: 2.5...4) * s, phase: 0))
        }
    }

    func say(_ text: String) {
        bubble = Bubble(text: text)
    }

    func clear() {
        particles = []
        bubble = nil
    }

    func update(_ dt: Double) {
        for i in particles.indices {
            particles[i].age += dt
            particles[i].pos = particles[i].pos + particles[i].vel * CGFloat(dt)
            if particles[i].kind == .dust { particles[i].vel = particles[i].vel * CGFloat(exp(-dt * 4)) }
        }
        particles.removeAll { $0.age >= $0.life }
        if var b = bubble {
            b.age += dt
            bubble = b.age < b.life ? b : nil
        }
    }

    // MARK: Çizim

    func draw(_ ctx: CGContext, origin: CGPoint, scale s: CGFloat) {
        for p in particles {
            let local = p.pos - origin
            let k = CGFloat(p.age / p.life)
            switch p.kind {
            case .heart:
                let grow = min(1, k * 5)
                let alpha = k > 0.6 ? 1 - (k - 0.6) / 0.4 : 1
                let sway = sin(CGFloat(p.age) * 4 + p.phase) * 4 * s
                Effects.drawHeart(ctx, at: local + CGPoint(sway, 0), size: p.size * (0.5 + 0.5 * grow), alpha: alpha)
            case .z:
                let alpha = k < 0.15 ? k / 0.15 : (k > 0.6 ? 1 - (k - 0.6) / 0.4 : 1)
                let sway = sin(CGFloat(p.age) * 2.2 + p.phase) * 3 * s
                Effects.drawZ(ctx, at: local + CGPoint(sway, 0), size: p.size * (0.7 + 0.7 * k), alpha: alpha)
            case .dust:
                ctx.setFillColor(rgb(200, 190, 180, 0.45 * (1 - k)))
                let r = p.size * (0.6 + k)
                ctx.addPath(Shape.ellipse(local, r, r * 0.7))
                ctx.fillPath()
            }
        }
        if let b = bubble {
            drawBubble(ctx, b, anchor: bubbleAnchor - origin, scale: max(s, 0.85))
        }
    }

    static func heartPath(_ c: CGPoint, _ r: CGFloat) -> CGMutablePath {
        let p = CGMutablePath()
        p.move(to: c + CGPoint(0, -r))
        p.addCurve(to: c + CGPoint(-r, r * 0.3), control1: c + CGPoint(-r * 0.5, -r * 0.55), control2: c + CGPoint(-r, -r * 0.15))
        p.addArc(center: c + CGPoint(-r * 0.5, r * 0.3), radius: r * 0.5, startAngle: .pi, endAngle: 0, clockwise: true)
        p.addArc(center: c + CGPoint(r * 0.5, r * 0.3), radius: r * 0.5, startAngle: .pi, endAngle: 0, clockwise: true)
        p.addCurve(to: c + CGPoint(0, -r), control1: c + CGPoint(r, -r * 0.15), control2: c + CGPoint(r * 0.5, -r * 0.55))
        p.closeSubpath()
        return p
    }

    static func drawHeart(_ ctx: CGContext, at c: CGPoint, size r: CGFloat, alpha: CGFloat) {
        ctx.saveGState()
        ctx.setAlpha(alpha)
        let path = heartPath(c, r)
        ctx.setShadow(offset: CGSize(width: 0, height: -0.5), blur: 2, color: rgb(160, 40, 80, 0.35))
        ctx.addPath(path)
        ctx.setFillColor(rgb(255, 98, 138))
        ctx.fillPath()
        ctx.setShadow(offset: .zero, blur: 0, color: nil)
        ctx.addPath(path)
        ctx.clip()
        let g = gradient([rgb(255, 160, 190), rgb(255, 98, 138, 0)])
        ctx.drawRadialGradient(g, startCenter: c + CGPoint(-r * 0.35, r * 0.35), startRadius: 0,
                               endCenter: c + CGPoint(-r * 0.35, r * 0.35), endRadius: r * 0.9, options: [])
        ctx.setFillColor(rgb(255, 255, 255, 0.85))
        ctx.addPath(Shape.ellipse(c + CGPoint(-r * 0.45, r * 0.42), r * 0.2, r * 0.13, rotation: 0.6))
        ctx.fillPath()
        ctx.restoreGState()
    }

    static func roundedFont(_ size: CGFloat, _ weight: NSFont.Weight) -> NSFont {
        let base = NSFont.systemFont(ofSize: size, weight: weight)
        if let d = base.fontDescriptor.withDesign(.rounded), let f = NSFont(descriptor: d, size: size) { return f }
        return base
    }

    static func drawZ(_ ctx: CGContext, at c: CGPoint, size: CGFloat, alpha: CGFloat) {
        let attrs: [NSAttributedString.Key: Any] = [
            .font: roundedFont(size, .heavy),
            .foregroundColor: NSColor(srgbRed: 0.47, green: 0.55, blue: 0.86, alpha: alpha),
            .strokeColor: NSColor(white: 1, alpha: alpha * 0.95),
            .strokeWidth: -5.0,
        ]
        let str = NSAttributedString(string: "z", attributes: attrs)
        let sz = str.size()
        ctx.saveGState()
        ctx.translateBy(x: c.x, y: c.y)
        ctx.rotate(by: -0.18)
        str.draw(at: CGPoint(-sz.width / 2, -sz.height / 2))
        ctx.restoreGState()
    }

    private func drawBubble(_ ctx: CGContext, _ b: Bubble, anchor: CGPoint, scale s: CGFloat) {
        let k = b.age
        let appear = min(1, k / 0.32)
        // hafif yaylanan açılış
        let pop = 1 + 0.18 * sin(appear * .pi) * (1 - appear * 0.4)
        let sc = (0.35 + 0.65 * smoothstep(CGFloat(appear))) * pop
        let alpha = k > b.life - 0.4 ? CGFloat((b.life - k) / 0.4) : 1
        let attrs: [NSAttributedString.Key: Any] = [
            .font: Effects.roundedFont(12 * s, .semibold),
            .foregroundColor: NSColor(srgbRed: 0.27, green: 0.21, blue: 0.19, alpha: 1),
        ]
        let str = NSAttributedString(string: b.text, attributes: attrs)
        let ts = str.size()
        let w = ts.width + 20 * s, h = ts.height + 10 * s
        let tailX = anchor.x
        let rect = CGRect(x: tailX - w * 0.5 + bubbleSide * w * 0.22, y: anchor.y + 8 * s, width: w, height: h)

        ctx.saveGState()
        ctx.translateBy(x: anchor.x, y: anchor.y)
        ctx.scaleBy(x: sc, y: sc)
        ctx.translateBy(x: -anchor.x, y: -anchor.y)
        ctx.setAlpha(alpha)
        let path = CGMutablePath()
        path.addRoundedRect(in: rect, cornerWidth: h / 2, cornerHeight: h / 2)
        let tail = CGMutablePath()
        tail.move(to: CGPoint(tailX - 5 * s, rect.minY + 1))
        tail.addQuadCurve(to: anchor + CGPoint(-bubbleSide * 2 * s, 1 * s), control: CGPoint(tailX - 2 * s, rect.minY - 3 * s))
        tail.addQuadCurve(to: CGPoint(tailX + 6 * s, rect.minY + 1), control: CGPoint(tailX + 2 * s, rect.minY - 2 * s))
        tail.closeSubpath()
        ctx.setShadow(offset: CGSize(width: 0, height: -1.5), blur: 5, color: rgb(40, 30, 30, 0.28))
        ctx.setFillColor(rgb(255, 253, 250))
        ctx.addPath(path)
        ctx.addPath(tail)
        ctx.fillPath()
        ctx.setShadow(offset: .zero, blur: 0, color: nil)
        ctx.setStrokeColor(rgb(56, 44, 40, 0.7))
        ctx.setLineWidth(2.2)
        ctx.addPath(path)
        ctx.addPath(tail)
        ctx.strokePath()
        ctx.setFillColor(rgb(255, 253, 250))
        ctx.addPath(path)
        ctx.fillPath()
        ctx.addPath(tail)
        ctx.fillPath()
        str.draw(at: CGPoint(rect.midX - ts.width / 2, rect.midY - ts.height / 2 + 0.5))
        ctx.restoreGState()
    }
}
