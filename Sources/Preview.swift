import AppKit
import simd

/// Ekrana pencere açmadan çizimleri PNG'ye döker (geliştirme ve simge üretimi için).
@MainActor
enum Preview {
    static func image(_ w: Int, _ h: Int, scale: CGFloat = 2, _ draw: (CGContext) -> Void) -> CGImage {
        let ctx = CGContext(data: nil, width: Int(CGFloat(w) * scale), height: Int(CGFloat(h) * scale),
                            bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.scaleBy(x: scale, y: scale)
        let ns = NSGraphicsContext(cgContext: ctx, flipped: false)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = ns
        draw(ctx)
        NSGraphicsContext.restoreGraphicsState()
        return ctx.makeImage()!
    }

    static func save(_ img: CGImage, _ path: String) {
        let rep = NSBitmapImageRep(cgImage: img)
        let data = rep.representation(using: .png, properties: [:])!
        try! data.write(to: URL(fileURLWithPath: path))
    }

    static func label(_ s: String, at p: CGPoint, size: CGFloat = 11, color: NSColor = NSColor(white: 0.3, alpha: 1)) {
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: size, weight: .medium),
            .foregroundColor: color,
        ]
        NSAttributedString(string: s, attributes: attrs).draw(at: p)
    }

    /// Masaüstü duvar kâğıdını andıran yumuşak degrade.
    static func wallpaper(_ ctx: CGContext, _ rect: CGRect, dark: Bool = false) {
        ctx.saveGState()
        ctx.clip(to: rect)
        let colors = dark ? [rgb(52, 70, 112), rgb(96, 82, 130), rgb(150, 110, 140)]
                          : [rgb(150, 182, 226), rgb(190, 176, 222), rgb(238, 196, 206)]
        ctx.drawLinearGradient(gradient(colors, [0, 0.55, 1]), start: CGPoint(rect.minX, rect.maxY),
                               end: CGPoint(rect.maxX, rect.minY), options: [])
        ctx.restoreGState()
    }

    struct Sample {
        var name: String
        var pose: Pose
        var walk: CGFloat = 0
        var trot: CGFloat = 0
        var run: CGFloat = 0
        var phase: CGFloat = 0
        var face = FaceState()
        var heading: CGFloat = .pi / 2
        var lift: CGFloat = 0
    }

    static func drawCat(_ ctx: CGContext, _ s: Sample, at p: CGPoint, scale: CGFloat) {
        var gait = Gait()
        gait.phase = s.phase
        gait.trot = s.trot
        gait.run = s.run
        var face = s.face
        if s.pose.eyes < 0.5 && face.style == .normal { face.style = .sleep }
        let f = Rig.build(s.pose, gait: gait, walk: s.walk, tailPhase: 1, face: face, heading: s.heading,
                          lift: s.lift, breath: 1)
        let ls = f.liftScale
        ctx.saveGState()
        ctx.translateBy(x: p.x, y: p.y)
        ctx.rotate(by: s.heading)
        ctx.scaleBy(x: scale * ls, y: scale * ls)
        CatArt.draw(f, in: ctx, liftScale: ls)
        ctx.restoreGState()
    }

    static func drawBall(_ ctx: CGContext, at p: CGPoint, scale: CGFloat, angle: Double, lift: CGFloat = 0) {
        ctx.saveGState()
        ctx.translateBy(x: p.x, y: p.y)
        ctx.scaleBy(x: scale, y: scale)
        let thread = [CGPoint(0, 0), CGPoint(-7, -4), CGPoint(-13, -9), CGPoint(-14, -16), CGPoint(-9, -20), CGPoint(-3, -18)]
        YarnArt.draw(spin: simd_quatd(angle: angle, axis: simd_normalize([0.4, 1, 0.1])), thread: thread, lift: lift, in: ctx)
        ctx.restoreGState()
    }

    /// Koşu döngüsünden ardışık kareler ve yuvarlanan yumak.
    static func renderRun(_ path: String) {
        let n = 8, cw: CGFloat = 120, ch: CGFloat = 230
        let img = image(Int(cw) * n, Int(ch)) { ctx in
            wallpaper(ctx, CGRect(x: 0, y: 0, width: cw * CGFloat(n), height: ch))
            for i in 0..<n {
                let k = CGFloat(i) / CGFloat(n)
                drawCat(ctx, Sample(name: "", pose: .run, walk: 1, trot: 1, run: 1, phase: k),
                        at: CGPoint(cw * (CGFloat(i) + 0.5), 105), scale: 1.7)
                drawBall(ctx, at: CGPoint(cw * (CGFloat(i) + 0.5), 208), scale: 1.7, angle: Double(k) * 3, lift: i == n - 1 ? 1 : 0)
            }
        }
        save(img, path)
    }

    static func renderPoses(_ path: String) {
        var happy = FaceState(); happy.style = .happy
        var alert = FaceState(); alert.pupil = 0.9
        var meow = Pose.sit; meow.headScale = 1.17
        var turning = Pose.stand; turning.bend = 0.7; turning.headTurn = 0.4
        var tailUp = Pose.stand; tailUp.tailAngle = 0; tailUp.tailCurl = deg(70); tailUp.tailLength = 0.62
        var looking = Pose.sit; looking.headTurn = 0.8
        let samples: [Sample] = [
            Sample(name: "ayakta", pose: .stand),
            Sample(name: "yürüyüş 0", pose: .stand, walk: 1, phase: 0),
            Sample(name: "yürüyüş .25", pose: .stand, walk: 1, phase: 0.25),
            Sample(name: "yürüyüş .5", pose: .stand, walk: 1, phase: 0.5),
            Sample(name: "tırıs, kuyruk dik", pose: tailUp, walk: 1, trot: 1, phase: 0.2),
            Sample(name: "dönüş", pose: turning, walk: 1, phase: 0.6),
            Sample(name: "oturuş", pose: .sit),
            Sample(name: "yana bakış", pose: looking),
            Sample(name: "sevilince", pose: .sit, face: happy),
            Sample(name: "miyav", pose: meow),
            Sample(name: "çöreklenmiş", pose: .loaf),
            Sample(name: "uyku", pose: .sleep),
            Sample(name: "yalanma", pose: .groom),
            Sample(name: "gerinme", pose: .stretch),
            Sample(name: "yemek", pose: .eat),
            Sample(name: "taşınıyor", pose: .carried, lift: 32),
            Sample(name: "pusu", pose: .crouch, face: alert),
            Sample(name: "sıçrama", pose: .leap, lift: 22),
            Sample(name: "çapraz", pose: .stand, walk: 1, phase: 0.4, heading: deg(35)),
            Sample(name: "aşağı", pose: .stand, heading: -.pi / 2),
            Sample(name: "koşu: açılış", pose: .run, walk: 1, trot: 1, run: 1, phase: 0.42, face: alert),
            Sample(name: "koşu: toplanma", pose: .run, walk: 1, trot: 1, run: 1, phase: 0.92, face: alert),
            Sample(name: "uyandı", pose: .rouse),
            Sample(name: "kuyruk kovalama", pose: .chaseTail, walk: 1, phase: 0.3, face: alert),
            Sample(name: "pati atma", pose: .bat(1, left: true), face: alert),
        ]
        let cols = 5
        let cw: CGFloat = 200, ch: CGFloat = 200
        let rows = (samples.count + cols - 1) / cols
        let W = Int(cw) * cols, H = Int(ch) * rows
        let img = image(W, H) { ctx in
            ctx.setFillColor(rgb(206, 214, 226))
            ctx.fill(CGRect(x: 0, y: 0, width: W, height: H))
            for (i, s) in samples.enumerated() {
                let col = i % cols, row = i / cols
                let ox = CGFloat(col) * cw, oy = CGFloat(H) - CGFloat(row + 1) * ch
                let cell = CGRect(x: ox + 3, y: oy + 3, width: cw - 6, height: ch - 6)
                if (row + col) % 2 == 0 {
                    ctx.setFillColor(rgb(236, 239, 244))
                    ctx.fill(cell)
                } else {
                    wallpaper(ctx, cell)
                }
                label(s.name, at: CGPoint(ox + 10, oy + ch - 22))
                if s.name == "pati atma" { drawBall(ctx, at: CGPoint(ox + cw / 2 - 26, oy + ch / 2 + 66), scale: 2.2, angle: 0.5) }
                drawCat(ctx, s, at: CGPoint(ox + cw / 2, oy + ch / 2 - 10), scale: 2.2)
            }
        }
        save(img, path)
    }

    /// Tek büyük kedi ve kaplar: ayrıntıları incelemek için.
    static func renderCloseup(_ path: String) {
        let img = image(900, 460) { ctx in
            wallpaper(ctx, CGRect(x: 0, y: 0, width: 900, height: 460))
            drawCat(ctx, Sample(name: "", pose: .stand, heading: deg(70)), at: CGPoint(250, 210), scale: 4.6)
            var alert = FaceState(); alert.pupil = 0.7
            drawCat(ctx, Sample(name: "", pose: .sit, face: alert), at: CGPoint(660, 170), scale: 4.6)
        }
        save(img, path)
    }

    /// Yürüyüş döngüsünden ardışık kareler.
    static func renderWalk(_ path: String, trot: CGFloat) {
        let n = 8
        let cw: CGFloat = 150, ch: CGFloat = 170
        let img = image(Int(cw) * 4, Int(ch) * 2) { ctx in
            ctx.setFillColor(rgb(236, 240, 245))
            ctx.fill(CGRect(x: 0, y: 0, width: cw * 4, height: ch * 2))
            for i in 0..<n {
                var pose = Pose.stand
                if trot > 0 { pose.tailAngle = 0; pose.tailCurl = deg(70); pose.tailLength = 0.62 }
                let s = Sample(name: "", pose: pose, walk: 1, trot: trot, phase: CGFloat(i) / CGFloat(n))
                drawCat(ctx, s, at: CGPoint(CGFloat(i % 4) * cw + cw / 2, ch * CGFloat(1 - i / 4) + ch / 2 - 8),
                        scale: 2)
            }
        }
        save(img, path)
    }

    /// Uygulama simgesi (1024 × 1024): minderinde kıvrılmış uyuyan Maya.
    static func renderIcon(_ path: String) {
        let img = image(1024, 1024, scale: 1) { ctx in
            let rect = CGRect(x: 100, y: 100, width: 824, height: 824)
            let shape = CGPath(roundedRect: rect, cornerWidth: 186, cornerHeight: 186, transform: nil)
            ctx.saveGState()
            ctx.setShadow(offset: CGSize(width: 0, height: -10), blur: 24, color: rgb(60, 30, 40, 0.35))
            ctx.addPath(shape)
            ctx.setFillColor(rgb(250, 214, 190))
            ctx.fillPath()
            ctx.restoreGState()
            ctx.saveGState()
            ctx.addPath(shape)
            ctx.clip()
            ctx.drawLinearGradient(gradient([rgb(255, 226, 200), rgb(246, 196, 186), rgb(206, 192, 236)], [0, 0.55, 1]),
                                   start: CGPoint(180, 924), end: CGPoint(844, 100), options: [])
            ctx.drawRadialGradient(gradient([rgb(255, 255, 255, 0.5), rgb(255, 255, 255, 0)]),
                                   startCenter: CGPoint(360, 780), startRadius: 0,
                                   endCenter: CGPoint(360, 780), endRadius: 520, options: [])
            // minder: yumuşak gölge, kenar ve hafif çukur
            let c = CGPoint(512, 500)
            ctx.saveGState()
            ctx.setShadow(offset: CGSize(width: 14, height: -22), blur: 40, color: rgb(90, 40, 50, 0.32))
            ctx.setFillColor(rgb(136, 160, 214))
            ctx.addPath(Shape.ellipse(c, 330, 330))
            ctx.fillPath()
            ctx.restoreGState()
            ctx.saveGState()
            ctx.addPath(Shape.ellipse(c, 330, 330))
            ctx.clip()
            ctx.drawLinearGradient(gradient([rgb(176, 198, 240), rgb(112, 136, 196)]),
                                   start: CGPoint(300, 760), end: CGPoint(720, 240), options: [])
            ctx.drawRadialGradient(gradient([rgb(70, 86, 140, 0.0), rgb(70, 86, 140, 0.0), rgb(70, 86, 140, 0.35)], [0, 0.72, 1]),
                                   startCenter: c, startRadius: 0, endCenter: c, endRadius: 270, options: [])
            ctx.setStrokeColor(rgb(255, 255, 255, 0.35))
            ctx.setLineWidth(5)
            ctx.setLineDash(phase: 0, lengths: [16, 14])
            ctx.addPath(Shape.ellipse(c, 300, 300))
            ctx.strokePath()
            ctx.restoreGState()
            Portrait.draw(ctx, center: c + CGPoint(-8, 6), scale: 10.5, sleeping: true)
            ctx.restoreGState()
        }
        save(img, path)
    }

    /// Masaüstü sahnesi: kaplar, yemek yiyen, uyuyan ve sevilen kedi, balon ve kalpler.
    static func renderScene(_ path: String) {
        let W = 900, H = 520
        let img = image(W, H) { ctx in
            wallpaper(ctx, CGRect(x: 0, y: 0, width: W, height: H))
            let s: CGFloat = 1.8
            func bowl(_ kind: BowlKind, at p: CGPoint, level: CGFloat, mouth: CGPoint? = nil) {
                ctx.saveGState()
                ctx.translateBy(x: p.x, y: p.y)
                ctx.scaleBy(x: s, y: s)
                BowlArt.draw(kind, level: level, time: 0.3, fill: nil,
                             ripples: kind == .water ? [(0.25, CGPoint(2, 3)), (0.65, CGPoint(2, 3))] : [],
                             mouth: mouth, in: ctx)
                ctx.restoreGState()
            }
            // yemek yiyen kedi: başı kabın üstünde
            let food = CGPoint(330, 170)
            bowl(.food, at: food, level: 0.75)
            bowl(.water, at: CGPoint(420, 150), level: 0.7)
            let eatHeading = deg(-25)
            let reach = (Pose.eat.length / 2 + Pose.eat.neck + 2.5) * s
            drawCat(ctx, Sample(name: "", pose: .eat, heading: eatHeading),
                    at: food - CGPoint.polar(eatHeading, reach), scale: s)
            // boş kap
            bowl(.food, at: CGPoint(520, 110), level: 0)
            // uyuyan kedi
            drawCat(ctx, Sample(name: "", pose: .sleep, heading: deg(160)), at: CGPoint(700, 330), scale: s)
            // sevilen, oturan kedi
            var happy = FaceState(); happy.style = .happy
            drawCat(ctx, Sample(name: "", pose: .sit, face: happy, heading: deg(80)), at: CGPoint(170, 360), scale: s)
            let fx = Effects()
            fx.hearts(at: CGPoint(178, 420), scale: s, count: 3)
            fx.update(0.5)
            fx.say("Karnım tok!")
            fx.bubbleAnchor = CGPoint(330, 300)
            fx.update(0.4)
            fx.draw(ctx, origin: .zero, scale: s)
        }
        save(img, path)
    }
}
