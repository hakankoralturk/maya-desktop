import AppKit

/// Menü çubuğu simgesi: kedi başı silueti (şablon görsel, açık/koyu temaya uyar).
enum StatusIcon {
    static func image(alert: Bool, sleeping: Bool) -> NSImage {
        let img = NSImage(size: NSSize(width: 22, height: 18), flipped: false) { _ in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            ctx.setFillColor(NSColor.black.cgColor)
            ctx.setStrokeColor(NSColor.black.cgColor)
            ctx.setLineJoin(.round)
            ctx.setLineWidth(1.3)
            let head = Shape.ellipse(CGPoint(10, 7.4), 7.5, 6.3)
            let earL = Shape.polygonCCW([CGPoint(3.4, 9.0), CGPoint(4.1, 16.3), CGPoint(9.0, 12.6)])
            let earR = Shape.polygonCCW([CGPoint(16.6, 9.0), CGPoint(15.9, 16.3), CGPoint(11.0, 12.6)])
            for p in [head, earL, earR] {
                ctx.addPath(p)
                ctx.drawPath(using: .fillStroke)
            }
            ctx.setBlendMode(.clear)
            if sleeping {
                ctx.setLineWidth(1.2)
                ctx.setLineCap(.round)
                for x in [CGFloat(7.0), 13.0] {
                    ctx.move(to: CGPoint(x - 1.5, 8.4))
                    ctx.addQuadCurve(to: CGPoint(x + 1.5, 8.4), control: CGPoint(x, 6.9))
                }
                ctx.strokePath()
            } else {
                for x in [CGFloat(7.1), 12.9] {
                    ctx.addPath(Shape.ellipse(CGPoint(x, 8.0), 1.1, 1.55))
                    ctx.fillPath()
                }
            }
            ctx.addPath(Shape.polygonCCW([CGPoint(9.0, 5.6), CGPoint(11.0, 5.6), CGPoint(10.0, 4.4)]))
            ctx.fillPath()
            if alert {
                ctx.addPath(Shape.ellipse(CGPoint(18.6, 14.6), 3.6, 3.6))
                ctx.fillPath()
                ctx.setBlendMode(.normal)
                ctx.addPath(Shape.ellipse(CGPoint(18.6, 14.6), 2.4, 2.4))
                ctx.fillPath()
            }
            return true
        }
        img.isTemplate = true
        return img
    }
}

/// Panelde ve uygulama simgesinde Maya: tepeden, başı yukarıda. Uyurken simit gibi kıvrılmış.
@MainActor
enum Portrait {
    static func frame(sleeping: Bool) -> (CatFrame, heading: CGFloat) {
        var face = FaceState()
        face.pupil = 0.5
        if sleeping { face.style = .sleep }
        let heading: CGFloat = sleeping ? deg(160) : .pi / 2
        let f = Rig.build(sleeping ? .sleep : .sit, gait: Gait(), walk: 0, tailPhase: 0.8, face: face,
                          heading: heading, lift: 0, breath: 1)
        return (f, heading)
    }

    /// `center`: kedinin gövde ortası; `scale`: tasarım biriminin punto karşılığı.
    static func draw(_ ctx: CGContext, center: CGPoint, scale: CGFloat, sleeping: Bool) {
        let (f, heading) = frame(sleeping: sleeping)
        ctx.saveGState()
        ctx.translateBy(x: center.x, y: center.y)
        ctx.rotate(by: heading)
        ctx.scaleBy(x: scale, y: scale)
        CatArt.draw(f, in: ctx)
        ctx.restoreGState()
    }

    static func image(size: CGFloat, sleeping: Bool) -> NSImage {
        NSImage(size: NSSize(width: size, height: size), flipped: false) { _ in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            MainActor.assumeIsolated {
                draw(ctx, center: CGPoint(size * 0.5, size * (sleeping ? 0.5 : 0.42)),
                     scale: size / (sleeping ? 50 : 58), sleeping: sleeping)
            }
            return true
        }
    }
}
