import AppKit
import IOSurface

/// Kenarlıksız, şeffaf, odak çalmayan ve tüm masaüstü alanlarında görünen pencere.
final class OverlayPanel: NSPanel {
    init(size: CGSize) {
        super.init(contentRect: CGRect(origin: .zero, size: size),
                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        level = .floating
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        ignoresMouseEvents = true
        becomesKeyOnlyIfNeeded = true
        isMovable = false
        animationBehavior = .none
    }

    /// Kediye, kaplara ya da yumağa sağ tıklanınca.
    var onMenu: (() -> Void)?
    override func rightMouseDown(with event: NSEvent) { onMenu?() }

    /// Pencereyi, `center` ortasında kalacak biçimde yerleştirir; `center`ın pencere içindeki yerini döndürür.
    /// Boy tam puntoya yuvarlanır: macOS kesirli boyu kendisi yuvarladığından, aksi halde pencere her
    /// karede yeniden boyutlanır ve içeriği ekrana gelmeyebilir. Konum piksele oturur.
    @discardableResult
    func place(center: CGPoint, size: CGSize) -> CGPoint {
        let whole = CGSize(width: size.width.rounded(.up), height: size.height.rounded(.up))
        let bs = backingScaleFactor
        let corner = center - CGPoint(whole.width / 2, whole.height / 2)
        let origin = CGPoint((corner.x * bs).rounded() / bs, (corner.y * bs).rounded() / bs)
        if frame.size != whole {
            setFrame(CGRect(origin: origin, size: whole), display: false)
        } else if frame.origin != origin {
            setFrameOrigin(origin)
        }
        return center - origin
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

/// Pencere sunucusuyla paylaşılan tamponlara çizip sonucu doğrudan katmana veren tuval. Kopyalama,
/// yeni bellek ayırma ve doku yüklemesi olmaz; AppKit'in çizim sırasını beklemez.
final class SurfaceCanvas {
    let layer = CALayer()
    private var buffers: [Buffer] = []
    private var next = 0

    /// Ekranın renk uzayında, pencere sunucusuyla paylaşılan bir çizim tamponu.
    private struct Buffer {
        let surface: IOSurface
        let ctx: CGContext

        init?(width: Int, height: Int, space: CGColorSpace) {
            guard let surface = IOSurface(properties: [.width: width, .height: height, .bytesPerElement: 4,
                                                       .pixelFormat: 0x4247_5241 /* 'BGRA' */]) else { return nil }
            if let plist = space.copyPropertyList() {
                surface.setAttachment(plist, forKey: kIOSurfaceColorSpace as String)
            }
            surface.lock(options: [], seed: nil)
            defer { surface.unlock(options: [], seed: nil) }
            guard let ctx = CGContext(data: surface.baseAddress, width: width, height: height, bitsPerComponent: 8,
                                      bytesPerRow: surface.bytesPerRow, space: space,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue
                                                | CGBitmapInfo.byteOrder32Little.rawValue) else { return nil }
            self.surface = surface
            self.ctx = ctx
        }
    }

    init() {
        layer.actions = ["contents": NSNull(), "bounds": NSNull(), "position": NSNull()]
        layer.anchorPoint = .zero
        layer.contentsGravity = .bottomLeft
    }

    /// Yeni kareyi çizer (`body` punto biriminde çizer). Boş tampon yoksa çizmez ve `false` döner.
    func render(size: CGSize, window: NSWindow?, _ body: (CGContext) -> Void) -> Bool {
        let scale = window?.backingScaleFactor ?? 2
        let pw = Int((size.width * scale).rounded()), ph = Int((size.height * scale).rounded())
        guard pw > 0, ph > 0 else { return false }
        let space = window?.screen?.colorSpace?.cgColorSpace ?? CGColorSpace(name: CGColorSpace.sRGB)!
        if buffers.first.map({ $0.ctx.width != pw || $0.ctx.height != ph || $0.ctx.colorSpace != space }) ?? true {
            buffers = (0..<3).compactMap { _ in Buffer(width: pw, height: ph, space: space) }
            next = 0
        }
        // Pencere sunucusunun hâlâ okuduğu tampona yazma (yırtılma olmasın).
        guard let index = (0..<buffers.count).lazy.map({ (self.next + $0) % self.buffers.count })
                .first(where: { !self.buffers[$0].surface.isInUse }) else { return false }
        next = (index + 1) % buffers.count
        let surface = buffers[index].surface, ctx = buffers[index].ctx
        surface.lock(options: [], seed: nil)
        ctx.clear(CGRect(x: 0, y: 0, width: pw, height: ph))
        ctx.saveGState()
        ctx.scaleBy(x: scale, y: scale)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
        body(ctx)
        NSGraphicsContext.restoreGraphicsState()
        ctx.restoreGState()
        ctx.flush()
        surface.unlock(options: [], seed: nil)

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if layer.contentsScale != scale { layer.contentsScale = scale }
        layer.contents = surface
        CATransaction.commit()
        return true
    }
}

/// Kediyi ve efektlerini çizen görünüm.
final class CatView: NSView {
    var frameData: CatFrame?
    var catScale: CGFloat = 1
    var center = CGPoint.zero          // kedinin görünüm içindeki yeri
    var heading: CGFloat = 0
    var liftScale: CGFloat = 1         // havadayken büyür
    var landSquash: CGFloat = 0
    var origin = CGPoint.zero          // pencerenin dünya konumu (efektler için)
    var effects: Effects?
    private(set) var hitPath: CGPath?
    private let headCache = HeadCache()
    private let canvas = SurfaceCanvas()

    var onPress: ((CGPoint) -> Void)?
    var onDrag: ((CGPoint) -> Void)?
    var onRelease: ((CGPoint) -> Void)?

    override init(frame: NSRect) {
        super.init(frame: frame)
        layer = canvas.layer
        wantsLayer = true
    }

    required init?(coder: NSCoder) { fatalError() }

    override var isFlipped: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    private func catTransform() -> CGAffineTransform {
        let k = catScale * liftScale
        // yere konunca bir an yanlara yayılır
        return CGAffineTransform(translationX: center.x, y: center.y).rotated(by: heading)
            .scaledBy(x: k * (1 - 0.03 * landSquash), y: k * (1 + 0.07 * landSquash))
    }

    /// Yeni kareyi çizer; çizemediyse `false` döner (sonraki karede yeniden denenir).
    @discardableResult
    func render() -> Bool {
        var t = catTransform()
        if let f = frameData { hitPath = CatArt.hitPath(f).copy(using: &t) }
        return canvas.render(size: bounds.size, window: window) { ctx in
            if let f = frameData {
                ctx.saveGState()
                ctx.concatenate(t)
                CatArt.draw(f, in: ctx, headCache: headCache, liftScale: liftScale)
                ctx.restoreGState()
            }
            if let effects {
                MainActor.assumeIsolated { effects.draw(ctx, origin: origin, scale: catScale) }
            }
        }
    }

    func hitTest(local p: CGPoint) -> Bool {
        hitPath?.contains(p) ?? false
    }

    override func mouseDown(with event: NSEvent) {
        if event.modifierFlags.contains(.control) { rightMouseDown(with: event) } else { onPress?(NSEvent.mouseLocation) }
    }
    override func rightMouseDown(with event: NSEvent) { (window as? OverlayPanel)?.onMenu?() }
    override func mouseDragged(with event: NSEvent) { onDrag?(NSEvent.mouseLocation) }
    override func mouseUp(with event: NSEvent) { onRelease?(NSEvent.mouseLocation) }
}
