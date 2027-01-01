import AppKit
import simd

/// Tepeden görünen yün yumağı. Yuvarlanırken gerçekten döner: üstündeki iplikler küre yüzeyinde
/// durur, dönüş hareket yönünden hesaplanır. Işık sol üstten gelir (kedi ve kaplardaki gibi).
enum YarnArt {
    static let radius: CGFloat = 8.5

    private static let light = rgb(150, 220, 204)
    private static let mid = rgb(86, 178, 162)
    private static let dark = rgb(38, 116, 108)
    private static let body = gradient([light, mid, dark], [0, 0.45, 1])
    private static let groove = rgb(24, 92, 86, 0.5)
    private static let strand = rgb(206, 244, 234, 0.55)
    private static let threadColor = rgb(86, 178, 162)
    private static let threadEdge = rgb(24, 92, 86, 0.55)
    private static let shadow = rgb(26, 18, 14, 0.09)

    /// Sarımlar: üç ayrı yöne sarılmış, birbirine koşut iplik demetleri (birim küre üzerinde).
    private static let windings: [[SIMD3<Double>]] = {
        let axes: [SIMD3<Double>] = [[0.25, 0.15, 0.95], [0.9, 0.3, -0.25], [-0.35, 0.9, 0.2]]
        var list: [[SIMD3<Double>]] = []
        for (i, axis) in axes.enumerated() {
            let n = simd_normalize(axis)
            let u = simd_normalize(simd_cross(n, abs(n.x) < 0.8 ? [1, 0, 0] : [0, 1, 0]))
            let v = simd_cross(n, u)
            for h in [-0.5, -0.17, 0.17, 0.5] {
                let c = h + Double(i) * 0.05, r = (1 - c * c).squareRoot()
                list.append((0...26).map { k in
                    let a = Double(k) / 26 * 2 * .pi
                    return n * c + (u * cos(a) + v * sin(a)) * r
                })
            }
        }
        return list
    }()

    /// Orijin yumağın ortası. `thread`: arkasından sürüklenen ipin noktaları (yumağa göre).
    /// `lift` 0…1: elde tutulurken yerden yükseklik.
    static func draw(spin: simd_quatd, thread: [CGPoint], lift: CGFloat, in ctx: CGContext) {
        let sun = Rig.screenLight
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)

        // ip yerde sürünür
        if thread.count > 2 {
            let path = Shape.smoothOpen(thread)
            ctx.saveGState()
            ctx.translateBy(x: -sun.x * 0.8, y: -sun.y * 0.8)
            ctx.setStrokeColor(shadow)
            ctx.setLineWidth(2.4)
            ctx.addPath(path)
            ctx.strokePath()
            ctx.restoreGState()
            for (w, c) in [(CGFloat(1.9), threadEdge), (1.2, threadColor)] {
                ctx.setStrokeColor(c)
                ctx.setLineWidth(w)
                ctx.addPath(path)
                ctx.strokePath()
            }
        }

        // gölge: kaldırılınca uzaklaşır
        ctx.saveGState()
        let off = -(1.6 + 7 * lift)
        ctx.translateBy(x: sun.x * off, y: sun.y * off)
        ctx.setFillColor(shadow)
        for g in [CGFloat(0.2), 1.2, 2.6] {
            ctx.addPath(Shape.ellipse(.zero, radius + g, radius + g))
            ctx.fillPath()
        }
        ctx.restoreGState()

        ctx.saveGState()
        let k = 1 + 0.14 * lift
        ctx.scaleBy(x: k, y: k)
        ctx.addPath(Shape.ellipse(.zero, radius, radius))
        ctx.clip()
        ctx.drawRadialGradient(body, startCenter: sun * (radius * 0.45), startRadius: 0,
                               endCenter: .zero, endRadius: radius * 1.12, options: [.drawsAfterEndLocation])
        for (color, width, shift) in [(groove, CGFloat(0.95), CGFloat(0)), (strand, 0.5, 0.45)] {
            ctx.setStrokeColor(color)
            ctx.setLineWidth(width)
            for w in windings {
                var pen = false
                for q in w {
                    let r = spin.act(q)
                    // yalnızca bize bakan yarısı görünür
                    if r.z > 0.02 {
                        let p = CGPoint(r.x, r.y) * radius + sun * shift
                        if pen { ctx.addLine(to: p) } else { ctx.move(to: p); pen = true }
                    } else { pen = false }
                }
            }
            ctx.strokePath()
        }
        ctx.restoreGState()
    }
}

/// Masaüstündeki yumak: fizik (yuvarlanma, sürtünme, kenardan ve kaplardan sekme), pencere ve etkileşim.
@MainActor
final class Ball {
    let panel: OverlayPanel
    let view: BallView
    private(set) var center = CGPoint.zero
    private(set) var vel = CGPoint.zero
    var scale: CGFloat = 1
    /// Kullanıcı yumağı attı ya da yumağa tıkladı.
    var onThrow: (() -> Void)?

    private var spin = simd_quatd(angle: 0.6, axis: simd_normalize([1, 0.4, 0.2]))
    private var thread: [CGPoint] = []
    private var shown = false
    private var fade: CGFloat = 0
    private var lift: CGFloat = 0
    private var idle: Double = 0
    fileprivate var held = false
    private var holdAt = CGPoint.zero
    /// Son kare çizilemediyse (tamponlar meşguldü) bir sonrakinde yeniden çizilir.
    private var pending = false

    static let baseSize = CGSize(width: 96, height: 96)
    private static let links = 9, linkLength: CGFloat = 3.6

    init(scale: CGFloat) {
        self.scale = scale
        panel = OverlayPanel(size: Ball.baseSize)
        view = BallView(frame: CGRect(origin: .zero, size: Ball.baseSize))
        panel.contentView = view
        panel.alphaValue = 0
        view.ball = self
    }

    /// Kedi için: yumak ortadaysa bilgisi.
    var info: BallInfo? { shown ? BallInfo(center: center, vel: vel, held: held) : nil }
    var isAnimating: Bool { held || vel.length > 0.5 || lift > 0.01 || (shown ? fade < 1 : fade > 0) }

    func show(at p: CGPoint) {
        idle = 0
        guard !shown else { return }
        shown = true
        center = p
        vel = .zero
        let back = CGPoint.polar(CGFloat.random(in: 0...(2 * .pi)))
        thread = (0..<Ball.links).map { p + back * (CGFloat($0) * Ball.linkLength * scale) }
        layout()
        panel.orderFrontRegardless()
    }

    func hide() {
        shown = false
        held = false
        vel = .zero
    }

    /// Patiyle ya da elle verilen hız.
    func hit(_ v: CGPoint) {
        vel = v.clampedLength(620 * scale)
        idle = 0
    }

    fileprivate func grab(_ m: CGPoint) {
        held = true
        holdAt = m
        vel = .zero
        idle = 0
    }

    fileprivate func drag(to m: CGPoint) { holdAt = m }

    fileprivate func release(_ v: CGPoint, clicked: Bool) {
        held = false
        // yalnızca tıklanınca rastgele bir yöne yuvarlanır
        hit(clicked ? CGPoint.polar(CGFloat.random(in: 0...(2 * .pi)), 190 * scale) : v)
        onThrow?()
    }

    /// `inUse`: kedi oynuyor. Kimse ilgilenmezse yumak bir süre sonra kaybolur.
    func update(_ dt: Double, bounds: CGRect, obstacles: [CGPoint], inUse: Bool) {
        guard shown || fade > 0 else { return }
        let f = CGFloat(dt), s = scale
        let was = isAnimating
        if inUse || held { idle = 0 } else { idle += dt }
        if idle > 120 { shown = false }

        let before = center
        if held {
            center = damp(center, holdAt, 28, dt)
        } else if vel.length > 0 {
            center += vel * f
            // sürtünme: hızla orantılı, sonunda da tümüyle durduran sabit pay
            let v = vel.length * exp(-1.15 * f) - 26 * s * f
            vel = v > 2 * s ? vel.normalized * v : .zero
        }
        if !held {          // dururken de: ekran değişmiş ya da kap üstüne taşınmış olabilir
            for o in obstacles { bounce(off: o) }
            bounce(bounds)
        }
        lift = damp(lift, held ? 1 : 0, 12, dt)
        if lift < 0.01 { lift = 0 }
        roll(center - before)
        dragThread()
        fade = clamp(fade + (shown ? 1 : -1) * f * 4, 0, 1)

        guard was || isAnimating || center != before || pending else { return }
        panel.alphaValue = fade
        layout()
        if shown {
            if !panel.isVisible { panel.orderFrontRegardless() }
        } else if fade == 0 { panel.orderOut(nil) }
    }

    private func bounce(_ b: CGRect) {
        if center.x < b.minX { center.x = b.minX; vel.x = abs(vel.x) * 0.65 }
        if center.x > b.maxX { center.x = b.maxX; vel.x = -abs(vel.x) * 0.65 }
        if center.y < b.minY { center.y = b.minY; vel.y = abs(vel.y) * 0.65 }
        if center.y > b.maxY { center.y = b.maxY; vel.y = -abs(vel.y) * 0.65 }
    }

    private func bounce(off o: CGPoint) {
        let gap = (BowlArt.outer + YarnArt.radius) * scale
        let d = center - o
        guard d.length < gap else { return }
        let n = d.normalized
        center = o + n * gap
        let into = vel.x * n.x + vel.y * n.y
        if into < 0 { vel = (vel - n * (2 * into)) * 0.7 }
    }

    /// Kaymadan yuvarlanma: üst yüzey hareket yönüne döner.
    private func roll(_ d: CGPoint) {
        let l = d.length
        guard l > 0.001 else { return }
        let axis = SIMD3<Double>(-d.y / l, d.x / l, 0)
        spin = (simd_quatd(angle: Double(l / (YarnArt.radius * scale)), axis: axis) * spin).normalized
    }

    /// İpin her noktası bir öncekini belli bir uzaklıktan izler.
    private func dragThread() {
        guard !thread.isEmpty else { return }
        thread[0] = center
        for i in 1..<thread.count {
            thread[i] = thread[i - 1] + (thread[i] - thread[i - 1]).clampedLength(Ball.linkLength * scale)
        }
    }

    func layout() {
        let at = panel.place(center: center, size: CGSize(width: Ball.baseSize.width * scale,
                                                          height: Ball.baseSize.height * scale))
        pending = !view.render(at: at)
    }

    fileprivate func draw(in ctx: CGContext) {
        let k = 0.5 + 0.5 * smoothstep(fade)
        ctx.scaleBy(x: scale * k, y: scale * k)
        YarnArt.draw(spin: spin, thread: thread.map { ($0 - center) * (1 / scale) }, lift: lift, in: ctx)
    }

    func hitTest(_ p: CGPoint) -> Bool {
        shown && p.distance(to: center) <= (YarnArt.radius + 4) * scale
    }
}

final class BallView: NSView {
    weak var ball: Ball?
    private let canvas = SurfaceCanvas()
    private var press: CGPoint?
    private var dragged = false
    private var trail: [(t: TimeInterval, p: CGPoint)] = []
    var isDragging: Bool { press != nil }

    override init(frame: NSRect) {
        super.init(frame: frame)
        layer = canvas.layer
        wantsLayer = true
    }

    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    /// Kedi gibi doğrudan katmana çizer. `at`: yumağın görünüm içindeki yeri.
    func render(at: CGPoint) -> Bool {
        canvas.render(size: bounds.size, window: window) { ctx in
            ctx.translateBy(x: at.x, y: at.y)
            MainActor.assumeIsolated { ball?.draw(in: ctx) }
        }
    }

    override func mouseDown(with event: NSEvent) {
        if event.modifierFlags.contains(.control) { (window as? OverlayPanel)?.onMenu?(); return }
        let m = NSEvent.mouseLocation
        press = m
        dragged = false
        trail = [(event.timestamp, m)]
        MainActor.assumeIsolated { ball?.grab(m) }
        NSCursor.closedHand.push()
    }

    override func mouseDragged(with event: NSEvent) {
        guard let p = press else { return }
        let m = NSEvent.mouseLocation
        if m.distance(to: p) > 4 { dragged = true }
        trail.append((event.timestamp, m))
        trail.removeAll { event.timestamp - $0.t > 0.1 }
        MainActor.assumeIsolated { ball?.drag(to: m) }
    }

    override func mouseUp(with event: NSEvent) {
        guard press != nil else { return }
        press = nil
        NSCursor.pop()
        // son 0,1 saniyedeki hareket fırlatma hızını verir
        let m = NSEvent.mouseLocation
        trail.removeAll { event.timestamp - $0.t > 0.1 }
        var v = CGPoint.zero
        if let a = trail.first, event.timestamp - a.t > 0.008 { v = (m - a.p) * CGFloat(1 / (event.timestamp - a.t)) }
        let clicked = !dragged
        MainActor.assumeIsolated { ball?.release(v, clicked: clicked) }
    }
}
