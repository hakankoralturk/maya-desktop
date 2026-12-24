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

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

/// Kediyi ve efektlerini çizen görünüm. Her karede pencere sunucusuyla paylaşılan bir tampona
/// çizer ve katmana verir; böylece Core Animation'ın senkron çizim yolu atlanır, işlemci yükü düşük kalır.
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
    private var buffers: [Buffer] = []
    private var nextBuffer = 0
    private let canvas = CALayer()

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

    var onPress: ((CGPoint) -> Void)?
    var onDrag: ((CGPoint) -> Void)?
    var onRelease: ((CGPoint) -> Void)?

    override init(frame: NSRect) {
        super.init(frame: frame)
        canvas.actions = ["contents": NSNull(), "bounds": NSNull(), "position": NSNull()]
        canvas.anchorPoint = .zero
        canvas.contentsGravity = .bottomLeft
        layer = canvas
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

    /// Yeni kareyi çizer. Çizim doğrudan pencere sunucusuyla paylaşılan IOSurface tamponlarına yapılır:
    /// kopyalama, yeni bellek ayırma ve doku yüklemesi olmaz. Boş tampon yoksa çizmez ve `false` döner.
    @discardableResult
    func render() -> Bool {
        let scale = window?.backingScaleFactor ?? 2
        let pw = Int((bounds.width * scale).rounded()), ph = Int((bounds.height * scale).rounded())
        guard pw > 0, ph > 0 else { return false }
        let space = window?.screen?.colorSpace?.cgColorSpace ?? CGColorSpace(name: CGColorSpace.sRGB)!
        if buffers.first.map({ $0.ctx.width != pw || $0.ctx.height != ph || $0.ctx.colorSpace != space }) ?? true {
            buffers = (0..<3).compactMap { _ in Buffer(width: pw, height: ph, space: space) }
            nextBuffer = 0
        }
        var t = catTransform()
        if let f = frameData { hitPath = CatArt.hitPath(f).copy(using: &t) }

        // Pencere sunucusunun hâlâ okuduğu tampona yazma (yırtılma olmasın).
        guard let index = (0..<buffers.count).lazy.map({ (self.nextBuffer + $0) % self.buffers.count })
                .first(where: { !self.buffers[$0].surface.isInUse }) else { return false }
        nextBuffer = (index + 1) % buffers.count
        let buffer = buffers[index]
        let ctx = buffer.ctx
        buffer.surface.lock(options: [], seed: nil)
        ctx.clear(CGRect(x: 0, y: 0, width: pw, height: ph))
        ctx.saveGState()
        ctx.scaleBy(x: scale, y: scale)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
        if let f = frameData {
            ctx.saveGState()
            ctx.concatenate(t)
            CatArt.draw(f, in: ctx, headCache: headCache, liftScale: liftScale)
            ctx.restoreGState()
        }
        if let effects {
            MainActor.assumeIsolated { effects.draw(ctx, origin: origin, scale: catScale) }
        }
        NSGraphicsContext.restoreGraphicsState()
        ctx.restoreGState()
        ctx.flush()
        buffer.surface.unlock(options: [], seed: nil)

        CATransaction.begin()
        CATransaction.setDisableActions(true)
        if canvas.contentsScale != scale { canvas.contentsScale = scale }
        canvas.contents = buffer.surface
        CATransaction.commit()
        return true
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
