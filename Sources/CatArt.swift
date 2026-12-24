import AppKit

// Maya: siyah ağırlıklı, açık kahve lekeli üç renkli kedi, tepeden görünüş. Beyaz yalnızca
// patilerde, burnunun çevresinde, alnındaki ince çizgide ve birkaç küçük benekte.
// Işık sol üstten gelir, gölge sağ alta düşer. Kalın çizgi yok: hacim ışık-gölgeyle verilir.

enum Palette {
    static let fur = rgb(251, 248, 243)          // beyaz tüy
    static let black = rgb(46, 41, 40)           // ana renk
    static let leg = rgb(52, 46, 45)
    static let brown = rgb(214, 152, 94)
    static let edge = rgb(84, 64, 52, 0.26)
    static let innerEar = rgb(240, 172, 172)
    static let nose = rgb(226, 140, 146)
    static let noseShine = rgb(255, 225, 225, 0.8)
    static let irisIn = rgb(222, 218, 116)
    static let irisOut = rgb(126, 164, 70)
    static let pupil = rgb(24, 21, 21)
    static let eyeLine = rgb(58, 46, 42, 0.9)
    static let closedEye = rgb(222, 204, 188, 0.9)   // siyah başta kapalı göz çizgisi seçilsin
    static let whisker = rgb(176, 168, 162, 0.7)   // siyah başta da açık zeminde de seçilir
    static let follicle = rgb(150, 130, 122, 0.55)
    static let toe = rgb(150, 136, 126, 0.65)
    static let shine = rgb(255, 255, 255, 0.92)
    static let rim = rgb(64, 46, 34, 0.04)
    static let sheen = rgb(255, 255, 255, 0.16)
    static let tailShade = rgb(60, 36, 20, 0.1)
    static let shadow = rgb(26, 18, 14, 0.085)

    static let iris = gradient([irisIn, irisOut])
    /// Işık tarafı aydınlık, karşı taraf gölgede: düz renklere hacim katar.
    static let volume = gradient([rgb(255, 255, 255, 0.24), rgb(255, 255, 255, 0), rgb(48, 32, 22, 0), rgb(48, 32, 22, 0.17)],
                                 [0, 0.42, 0.55, 1])
}

enum CatArt {
    static let bleed: CGFloat = 0.45            // lekeler kenarın altına biraz taşar, boşluk kalmaz

    static func draw(_ f: CatFrame, in ctx: CGContext, headCache: HeadCache? = nil, liftScale: CGFloat = 1) {
        ctx.setLineJoin(.round)
        ctx.setLineCap(.round)
        drawShadow(f, ctx, liftScale: liftScale)
        drawLegs(f, ctx)
        if !f.tailTop { drawTail(f, ctx) }
        drawBody(f, ctx)
        drawHead(f, ctx, cache: headCache)
        if f.tailTop { drawTail(f, ctx) }
    }

    // MARK: Gövde

    /// Gövdenin dış hattı: omurga boyunca genişlik profili; önde göğüs, arkada sağrı yarım elips
    /// olarak kapanır. Otururken arka bacak kasları kalçayı yanlara şişirir (armut biçimi).
    static func bodyRing(_ f: CatFrame, grow g: CGFloat = 0) -> [CGPoint] {
        let profile: [(u: CGFloat, w: CGFloat)] = [(0.0, 8.6), (0.22, 10.1), (0.44, 9.9), (0.64, 9.0),
                                                    (0.84, 9.5), (1.0, 9.0)]
        var left: [CGPoint] = [], right: [CGPoint] = [], widths: [CGFloat] = []
        for (u, w0) in profile {
            let (p, a) = Rig.spine(f.length, f.bend, u)
            let n = CGPoint.polar(a + .pi / 2)
            var k = u < 0.55 ? f.chest : lerp(f.chest, f.hips, smoothstep((u - 0.55) / 0.35))
            if u > 0.05 && u < 0.5 { k *= f.breath }
            let bulge = f.haunch * 4.4 * exp(-pow((u - 0.95) / 0.32, 2))
            let w = w0 * k + bulge + g
            left.append(p + n * w)
            right.append(p - n * w)
            widths.append(w)
        }
        /// Yarım elips uç: `forward` ise önde (sağdan sola), değilse arkada (soldan sağa).
        func cap(_ u: CGFloat, _ w: CGFloat, along: CGFloat, forward: Bool) -> [CGPoint] {
            let (p, a) = Rig.spine(f.length, f.bend, u)
            let d = CGPoint.polar(a) * (forward ? 1 : -1), n = CGPoint.polar(a + .pi / 2)
            let angles: [CGFloat] = forward ? [-60, -30, 0, 30, 60] : [60, 30, 0, -30, -60]
            return angles.map { deg in
                let phi = deg * .pi / 180
                return p + d * (along * cos(phi)) + n * (w * sin(phi))
            }
        }
        let wBack = widths[widths.count - 1]
        return cap(0, widths[0], along: 6.2 + g, forward: true) + left
            + cap(1, wBack, along: wBack * 0.8, forward: false) + right.reversed()
    }

    static func bodyPaths(_ f: CatFrame, grow g: CGFloat = 0) -> [CGPath] {
        [Shape.smoothClosed(bodyRing(f, grow: g))]
    }

    static func drawBody(_ f: CatFrame, _ ctx: CGContext) {
        let paths = bodyPaths(f)
        fill(ctx, bodyPaths(f, grow: 0.5), Palette.edge)
        fill(ctx, paths, Palette.black)

        ctx.saveGState()
        for p in bodyPaths(f, grow: bleed) { ctx.addPath(p) }
        ctx.clip()
        // siyah tüy üstünde kahve lekeler ve birkaç küçük beyaz benek: (omurga konumu, yana uzaklık, yarıçaplar)
        let patches: [(u: CGFloat, v: CGFloat, rx: CGFloat, ry: CGFloat, c: CGColor, seed: UInt64)] = [
            (0.42, -3.6, 8.6, 6.2, Palette.brown, 41),     // sırtın sağında kahve
            (0.95, 4.2, 6.0, 4.6, Palette.brown, 42),      // sol kalça
            (0.1, 4.6, 4.2, 3.2, Palette.brown, 43),       // sol omuz
            (-0.16, 0, 2.4, 2.8, Palette.fur, 44),         // göğüste küçük beyaz önlük (çoğu başın altında)
            (0.68, -8.4, 1.8, 1.4, Palette.fur, 45),       // sağ böğürde beyaz benek
        ]
        for p in patches {
            let (c, a) = Rig.spine(f.length, f.bend, p.u)
            let side = p.v * (p.u > 0.6 ? f.hips : f.chest) + (p.u > 0.7 ? (p.v > 0 ? 3 : -3) * f.haunch : 0)
            let center = c + CGPoint.polar(a + .pi / 2, side)
            softBlob(ctx, center, p.rx * (0.6 + 0.4 * f.length / 26), p.ry, rotation: a, seed: p.seed, color: p.c)
        }
        shade(ctx, ring: bodyRing(f), light: f.light, extent: f.length * 0.5 + 12)
        ctx.restoreGState()
    }

    /// Hacim: ışık yönünde degrade ve gölge tarafa kayık yumuşak kenar koyuluğu (kırpılı bağlamda).
    /// Kenar koyuluğu, iç içe geçen saydam halkalarla (çift-tek dolgu) çizilir: kalın kontur
    /// hesaplamaktan çok daha ucuzdur. Halkalar gölge tarafına kaydırılır.
    static func shade(_ ctx: CGContext, ring: [CGPoint], light: CGPoint, extent: CGFloat) {
        ctx.drawLinearGradient(Palette.volume, start: light * extent, end: light * -extent,
                               options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        ctx.saveGState()
        ctx.translateBy(x: -light.x * 1.3, y: -light.y * 1.3)
        ctx.setFillColor(Palette.rim)
        let outer = Shape.smoothClosed(ring)
        for inset in [CGFloat(1.2), 2.8, 4.8] {
            ctx.addPath(outer)
            ctx.addPath(Shape.smoothClosed(Shape.inflated(ring, by: -inset)))
            ctx.fillPath(using: .evenOdd)
        }
        ctx.restoreGState()
    }

    /// Kenarı yumuşak leke: tüylü sınır için saydam, biraz büyük bir kopya; üstüne kendisi.
    static func softBlob(_ ctx: CGContext, _ c: CGPoint, _ rx: CGFloat, _ ry: CGFloat, rotation: CGFloat,
                         seed: UInt64, color: CGColor) {
        ctx.setFillColor(color)
        ctx.saveGState()
        for (grow, alpha) in [(CGFloat(0.75), CGFloat(0.22)), (0.35, 0.35)] {
            ctx.setAlpha(alpha)
            ctx.addPath(Shape.blob(c, rx + grow, ry + grow, rotation: rotation, seed: seed, wobble: 0.24, count: 11))
            ctx.fillPath()
        }
        ctx.restoreGState()
        ctx.addPath(Shape.blob(c, rx, ry, rotation: rotation, seed: seed, wobble: 0.24, count: 11))
        ctx.fillPath()
    }

    static func fill(_ ctx: CGContext, _ paths: [CGPath], _ color: CGColor) {
        ctx.setFillColor(color)
        for p in paths { ctx.addPath(p) }
        ctx.fillPath()
    }

    // MARK: Bacaklar

    static func legShapes(_ f: CatFrame, grow g: CGFloat = 0) -> (legs: [CGPath], paws: [CGPath]) {
        var legs: [CGPath] = [], paws: [CGPath] = []
        for i in 0..<4 {
            let front = i < 2
            let up = 1 + 0.12 * f.pawLift[i]
            let j = f.joints[i], p = f.paws[i], a = f.pawAngles[i]
            legs.append(Shape.capsule(j, (front ? 3.4 : 4.3) + g, p, (front ? 2.6 : 2.8) + g))
            paws.append(Shape.ellipse(p + CGPoint.polar(a, 0.7), 3.4 * up + g, 2.85 * up + g, rotation: a))
        }
        return (legs, paws)
    }

    static func drawLegs(_ f: CatFrame, _ ctx: CGContext) {
        let shapes = legShapes(f)
        let grown = legShapes(f, grow: 0.5)
        fill(ctx, grown.legs + grown.paws, Palette.edge)
        fill(ctx, shapes.legs, Palette.leg)
        fill(ctx, shapes.paws, Palette.fur)
        // parmak araları
        ctx.setStrokeColor(Palette.toe)
        ctx.setLineWidth(0.5)
        for i in 0..<4 {
            let a = f.pawAngles[i], p = f.paws[i] + CGPoint.polar(a, 0.7)
            let fwd = CGPoint.polar(a), side = fwd.perp
            for k in [CGFloat(-1), 1] {
                ctx.move(to: p + fwd * 1.3 + side * (k * 1.05))
                ctx.addLine(to: p + fwd * 3.0 + side * (k * 1.2))
            }
        }
        ctx.strokePath()
    }

    // MARK: Kuyruk

    /// Uca doğru incelen tüp.
    static func tailPath(_ pts: [CGPoint], grow: CGFloat = 0) -> CGMutablePath {
        let n = pts.count
        func radius(_ i: Int) -> CGFloat { lerp(3.4, 2.3, CGFloat(i) / CGFloat(n - 1)) + grow }
        var left: [CGPoint] = [], right: [CGPoint] = []
        for i in 0..<n {
            let a = pts[max(i - 1, 0)], b = pts[min(i + 1, n - 1)]
            let nn = (b - a).normalized.perp * radius(i)
            left.append(pts[i] + nn)
            right.append(pts[i] - nn)
        }
        let dEnd = (pts[n - 1] - pts[n - 2]).normalized
        let dStart = (pts[1] - pts[0]).normalized
        let rt = radius(n - 1)
        var ring = left
        ring.append(pts[n - 1] + dEnd * rt * 0.72 + dEnd.perp * rt * 0.72)
        ring.append(pts[n - 1] + dEnd * rt)
        ring.append(pts[n - 1] + dEnd * rt * 0.72 - dEnd.perp * rt * 0.72)
        ring.append(contentsOf: right.reversed())
        ring.append(pts[0] - dStart * radius(0))
        return Shape.smoothClosed(ring)
    }

    static func drawTail(_ f: CatFrame, _ ctx: CGContext) {
        let pts = f.tail
        let n = pts.count
        let path = tailPath(pts)
        fill(ctx, [tailPath(pts, grow: 0.6)], Palette.edge)
        fill(ctx, [path], Palette.black)
        ctx.saveGState()
        ctx.addPath(tailPath(pts, grow: bleed))
        ctx.clip()
        // siyah kuyrukta iki kahve halka
        ctx.setFillColor(Palette.brown)
        for i in 0..<(n - 1) {
            let t = (CGFloat(i) + 0.5) / CGFloat(n - 1)
            guard (t > 0.16 && t < 0.36) || (t > 0.58 && t < 0.72) else { continue }
            let a = pts[i], b = pts[i + 1]
            let d = (b - a).normalized, nn = d.perp * 7
            let ext = d * 0.6
            ctx.addPath(Shape.polygonCCW([a - ext + nn, a - ext - nn, b + ext - nn, b + ext + nn]))
        }
        ctx.fillPath()
        // yuvarlak hacim: ışık tarafında parlaklık, karşı tarafta gölge
        func offsetLine(_ k: CGFloat) {
            for i in 0..<n {
                let a = pts[max(i - 1, 0)], b = pts[min(i + 1, n - 1)]
                let side = (b - a).normalized.perp
                let toward = side.x * f.light.x + side.y * f.light.y >= 0 ? side : -side
                let p = pts[i] + toward * (k * lerp(3.4, 2.3, CGFloat(i) / CGFloat(n - 1)))
                if i == 0 { ctx.move(to: p) } else { ctx.addLine(to: p) }
            }
        }
        ctx.setStrokeColor(Palette.tailShade)
        ctx.setLineWidth(2.4)
        offsetLine(-0.95)
        ctx.strokePath()
        ctx.setStrokeColor(Palette.sheen)
        ctx.setLineWidth(1.5)
        offsetLine(0.45)
        ctx.strokePath()
        ctx.restoreGState()
    }

    // MARK: Gölge

    /// Yere düşen yumuşak gölge: siluet üç kat, giderek büyüyerek çizilir. Kedi havadaysa gölge
    /// uzaklaşır, dağılır ve soluklaşır; yerde kaldığı için kedinin büyümesinden etkilenmez.
    static func drawShadow(_ f: CatFrame, _ ctx: CGContext, liftScale: CGFloat) {
        let off = f.light * -(1.8 + f.lift * 0.5)
        let spread = 1 + f.lift * 0.09
        let alpha = 1 / (1 + f.lift * 0.035)
        ctx.saveGState()
        ctx.scaleBy(x: 1 / liftScale, y: 1 / liftScale)
        ctx.translateBy(x: off.x, y: off.y)
        ctx.setAlpha(alpha)
        for g in [CGFloat(0.7), 2.6] {
            let grow = g * spread
            var paths = bodyPaths(f, grow: grow)
            paths.append(Shape.ellipse(f.head, 9.3 * f.headScale + grow, 8.6 * f.headScale + grow,
                                       rotation: f.headAngle))
            paths.append(tailPath(f.tail, grow: grow))
            for p in f.paws { paths.append(Shape.ellipse(p, 3.4 + grow, 3.0 + grow)) }
            fill(ctx, paths, Palette.shadow)
        }
        ctx.restoreGState()
    }

    // MARK: Baş

    /// Başın sabit biçimi (yerel: +x burun yönü): yuvarlak kafatası, kısa ve geniş burun.
    static let headRing: [CGPoint] = {
        let half: [CGPoint] = [CGPoint(9.4, 0), CGPoint(9.1, 1.9), CGPoint(8.2, 3.6), CGPoint(6.6, 5.1),
                               CGPoint(4.4, 7.2), CGPoint(1.0, 8.8), CGPoint(-3.2, 8.7), CGPoint(-6.5, 6.6),
                               CGPoint(-8.5, 3.4), CGPoint(-9.0, 0)]
        let mirrored = half.dropFirst().dropLast().reversed().map { CGPoint($0.x, -$0.y) }
        return half + mirrored
    }()
    static let headPath = Shape.smoothClosed(headRing)
    static let headEdge = Shape.smoothClosed(Shape.inflated(headRing, by: 0.5))
    static let headClip = Shape.smoothClosed(Shape.inflated(headRing, by: bleed))

    static func drawHead(_ f: CatFrame, _ ctx: CGContext, cache: HeadCache? = nil) {
        ctx.saveGState()
        ctx.translateBy(x: f.head.x, y: f.head.y)
        ctx.rotate(by: f.headAngle)
        ctx.scaleBy(x: f.headScale, y: f.headScale)
        if let cache { cache.draw(f, ctx) } else { drawHeadLocal(f, ctx) }
        ctx.restoreGState()
    }

    /// Baş, kendi merkezinde (0,0), burun +x yönünde çizilir.
    static func drawHeadLocal(_ f: CatFrame, _ ctx: CGContext) {
        let light = f.light.rotated(-f.headAngle)
        fill(ctx, [headEdge], Palette.edge)
        fill(ctx, [headPath], Palette.black)

        ctx.saveGState()
        ctx.addPath(headClip)
        ctx.clip()
        // siyah baş; sağ kulağın çevresinde kahve leke, burnun çevresi ve alında ince çizgi beyaz
        softBlob(ctx, CGPoint(-3.8, -5.0), 5.8, 4.5, rotation: -0.15, seed: 32, color: Palette.brown)
        softBlob(ctx, CGPoint(3.2, 0), 4.8, 1.0, rotation: 0, seed: 33, color: Palette.fur)
        softBlob(ctx, CGPoint(8.3, 0), 2.6, 3.5, rotation: 0, seed: 34, color: Palette.fur)
        shade(ctx, ring: headRing, light: light, extent: 10.5)
        ctx.restoreGState()

        drawEar(1, f, light, ctx)
        drawEar(-1, f, light, ctx)
        drawEye(1, f, ctx)
        drawEye(-1, f, ctx)
        drawMuzzle(f, ctx)
    }

    static func drawEar(_ s: CGFloat, _ f: CatFrame, _ light: CGPoint, _ ctx: CGContext) {
        let twitch = s > 0 ? f.face.earTwitchL : f.face.earTwitchR
        let back = clamp(f.earsBack + twitch * 0.8, 0, 1.2)
        func m(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x, y * s) }
        // kulaklar kafatasının arka yarısında dikilir; tepeden bakınca dışa doğru üçgenler
        let bf = m(2.0, 7.0), bb = m(-4.8, 6.3)
        let tipAngle = deg(102) + deg(40) * back, tipR = 13.4 - 2.2 * back
        let tip = CGPoint(cos(tipAngle) * tipR, sin(tipAngle) * tipR * s)
        let ear = CGMutablePath()
        ear.move(to: bf)
        ear.addQuadCurve(to: tip, control: bf.lerp(tip, 0.5) + m(0.9, 0.2))
        ear.addQuadCurve(to: bb, control: tip.lerp(bb, 0.5) + m(-0.9, -0.1))
        ear.addQuadCurve(to: bf, control: m(-1.4, 8.0))
        ear.closeSubpath()
        ctx.setStrokeColor(Palette.edge)
        ctx.setLineWidth(1.3)
        ctx.addPath(ear)
        ctx.strokePath()
        ctx.setFillColor(s > 0 ? Palette.black : Palette.brown)
        ctx.addPath(ear)
        ctx.fillPath()
        // öne bakan kulak içi: ön kenar boyunca pembe şerit
        let open = clamp(1 - back, 0, 1)
        if open > 0.05 {
            let inner = CGMutablePath()
            inner.move(to: bf + m(-0.9, 0.5))
            inner.addQuadCurve(to: bf.lerp(tip, 0.8), control: bf.lerp(tip, 0.45) + m(0.3, 0.1))
            inner.addQuadCurve(to: m(-1.6, 7.6), control: m(-1.4, 10.0))
            inner.closeSubpath()
            ctx.saveGState()
            ctx.setAlpha(0.9 * open)
            ctx.setFillColor(Palette.innerEar)
            ctx.addPath(inner)
            ctx.fillPath()
            ctx.restoreGState()
        }
        // ışık alan kenarda hafif parlaklık
        if light.y * s > 0 {
            ctx.setStrokeColor(Palette.sheen)
            ctx.setLineWidth(0.8)
            ctx.move(to: bb.lerp(tip, 0.15))
            ctx.addLine(to: bb.lerp(tip, 0.8))
            ctx.strokePath()
        }
    }

    static func drawEye(_ s: CGFloat, _ f: CatFrame, _ ctx: CGContext) {
        let open = clamp(f.eyeOpen, 0, 1)
        let hl: CGFloat = 2.25, hw: CGFloat = 1.3
        ctx.saveGState()
        ctx.translateBy(x: 5.5, y: 3.7 * s)
        ctx.rotate(by: s * 0.42)
        let closed = f.face.style != .normal || open < 0.15
        if closed {
            ctx.setStrokeColor(Palette.closedEye)
            ctx.setLineWidth(0.8)
            ctx.move(to: CGPoint(0.2, -hl))
            let bow: CGFloat = f.face.style == .happy ? 1.4 : 0.7
            ctx.addQuadCurve(to: CGPoint(0.2, hl), control: CGPoint(0.2 + bow, 0))
            ctx.strokePath()
            ctx.restoreGState()
            return
        }
        let w = hw * open
        let eye = CGMutablePath()
        eye.move(to: CGPoint(0, -hl))
        eye.addCurve(to: CGPoint(0, hl), control1: CGPoint(w * 1.35, -hl * 0.5), control2: CGPoint(w * 1.35, hl * 0.5))
        eye.addCurve(to: CGPoint(0, -hl), control1: CGPoint(-w * 1.2, hl * 0.5), control2: CGPoint(-w * 1.2, -hl * 0.5))
        eye.closeSubpath()
        ctx.saveGState()
        ctx.addPath(eye)
        ctx.clip()
        ctx.drawRadialGradient(Palette.iris, startCenter: CGPoint(0.3, 0), startRadius: 0,
                               endCenter: CGPoint(0.3, 0), endRadius: hl, options: [.drawsAfterEndLocation])
        ctx.setFillColor(Palette.pupil)
        ctx.addPath(Shape.ellipse(CGPoint(0.2, 0), 0.75 + 0.5 * f.face.pupil, 0.3 + 1.1 * f.face.pupil))
        ctx.fillPath()
        ctx.setFillColor(Palette.shine)
        ctx.addPath(Shape.ellipse(CGPoint(0.55, 0.75 * s), 0.42, 0.42))
        ctx.fillPath()
        ctx.restoreGState()
        ctx.setStrokeColor(Palette.eyeLine)
        ctx.setLineWidth(0.45)
        ctx.addPath(eye)
        ctx.strokePath()
        ctx.restoreGState()
    }

    static func drawMuzzle(_ f: CatFrame, _ ctx: CGContext) {
        // bıyık kökleri
        ctx.setFillColor(Palette.follicle)
        for s in [CGFloat(1), -1] {
            for (x, y) in [(7.6, 2.5), (8.3, 2.0), (6.9, 3.2)] as [(CGFloat, CGFloat)] {
                ctx.addPath(Shape.ellipse(CGPoint(x, y * s), 0.28, 0.28))
            }
        }
        ctx.fillPath()
        // burun
        let nose = CGMutablePath()
        nose.move(to: CGPoint(9.4, 0))
        nose.addQuadCurve(to: CGPoint(7.9, 1.35), control: CGPoint(9.0, 1.1))
        nose.addQuadCurve(to: CGPoint(7.9, -1.35), control: CGPoint(7.4, 0))
        nose.addQuadCurve(to: CGPoint(9.4, 0), control: CGPoint(9.0, -1.1))
        nose.closeSubpath()
        ctx.setFillColor(Palette.nose)
        ctx.addPath(nose)
        ctx.fillPath()
        ctx.setFillColor(Palette.noseShine)
        ctx.addPath(Shape.ellipse(CGPoint(8.5, 0.45), 0.5, 0.32))
        ctx.fillPath()
        // bıyıklar: yanlara ve biraz öne açılır; kaş bıyıkları gözlerin üstünden geriye
        ctx.setStrokeColor(Palette.whisker)
        ctx.setLineWidth(0.42)
        for s in [CGFloat(1), -1] {
            for k in 0..<3 {
                let kk = CGFloat(k)
                let start = CGPoint(7.8 - kk * 0.6, (2.7 + kk * 0.5) * s)
                let ang = s * (deg(74) + kk * deg(15))
                let len = 10.5 - kk * 0.7
                let end = start + CGPoint.polar(ang, len)
                let ctrl = start.lerp(end, 0.5) + CGPoint(1.1, 0)       // bıyıklar öne doğru kavislenir
                ctx.move(to: start)
                ctx.addQuadCurve(to: end, control: ctrl)
            }
            let b0 = CGPoint(3.6, 5.8 * s)
            ctx.move(to: b0)
            ctx.addQuadCurve(to: b0 + CGPoint(-2.4, 4.0 * s), control: b0 + CGPoint(0.4, 2.4 * s))
        }
        ctx.strokePath()
    }

    // MARK: Tıklama alanı

    static func hitPath(_ f: CatFrame) -> CGPath {
        let p = CGMutablePath()
        for b in bodyPaths(f, grow: 2) { p.addPath(b) }
        p.addPath(Shape.ellipse(f.head, 11 * f.headScale, 10 * f.headScale, rotation: f.headAngle))
        return p
    }
}

/// Başın hazır görüntüsü. Kedi düz yürürken ya da otururken başın görünümü (kulaklar, gözler,
/// ışığın geldiği yön) çoğu karede aynıdır: her seferinde vektörden çizmek yerine, iki kat
/// çözünürlükte hazırlanmış görüntü yerine konur. Görünüm değişirken doğrudan vektör çizilir.
final class HeadCache {
    struct Key: Equatable {
        var ears, eye, pupil, twitchL, twitchR, light, scale: Int
        var style: EyeStyle
    }

    static let bounds = CGRect(x: -12, y: -22, width: 30, height: 44)
    static let supersample: CGFloat = 2

    private var key: Key?
    private var image: CGImage?
    private var imageRect = CGRect.zero
    private var candidate: Key?

    func draw(_ f: CatFrame, _ ctx: CGContext) {
        let m = ctx.ctm
        let sx = hypot(m.a, m.b), sy = hypot(m.c, m.d)
        guard sx > 0.01, abs(sx - sy) < 0.002 * sx, abs(m.a * m.c + m.b * m.d) < 0.002 * sx * sy else {
            CatArt.drawHeadLocal(f, ctx)
            return
        }
        func q(_ v: CGFloat, _ k: CGFloat) -> Int { Int((v * k).rounded()) }
        let lightAngle = f.light.rotated(-f.headAngle).angle
        let k = Key(ears: q(f.earsBack, 60), eye: q(f.eyeOpen, 40), pupil: q(f.face.pupil, 30),
                    twitchL: q(f.face.earTwitchL, 60), twitchR: q(f.face.earTwitchR, 60),
                    light: q(lightAngle, 180 / (5 * .pi)), scale: q(sx, 100), style: f.face.style)
        if k != key {
            // İki karedir aynı görünüm: artık sabit, görüntüyü hazırla. Yoksa doğrudan çiz.
            guard k == candidate else {
                candidate = k
                CatArt.drawHeadLocal(f, ctx)
                return
            }
            var g = f
            g.headAngle = 0
            g.light = CGPoint.polar(CGFloat(k.light) * 5 * .pi / 180)
            render(g, key: k, pixelsPerUnit: sx * Self.supersample, space: ctx.colorSpace)
        }
        guard let image else { CatArt.drawHeadLocal(f, ctx); return }
        ctx.saveGState()
        ctx.interpolationQuality = .high
        ctx.draw(image, in: imageRect)
        ctx.restoreGState()
    }

    private func render(_ f: CatFrame, key k: Key, pixelsPerUnit px: CGFloat, space: CGColorSpace?) {
        let b = Self.bounds
        let w = Int((b.width * px).rounded(.up)), h = Int((b.height * px).rounded(.up))
        guard let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                space: space ?? CGColorSpace(name: CGColorSpace.sRGB)!,
                                bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue
                                    | CGBitmapInfo.byteOrder32Little.rawValue) else { image = nil; return }
        c.scaleBy(x: px, y: px)
        c.translateBy(x: -b.minX, y: -b.minY)
        c.setLineJoin(.round)
        c.setLineCap(.round)
        CatArt.drawHeadLocal(f, c)
        image = c.makeImage()
        imageRect = CGRect(x: b.minX, y: b.minY, width: CGFloat(w) / px, height: CGFloat(h) / px)
        key = image == nil ? nil : k
    }
}
