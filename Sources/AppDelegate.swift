import AppKit
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let model = MayaModel()
    private let effects = Effects()
    private var statusItem: NSStatusItem!
    private let popover = NSPopover()
    private var cat: Cat!
    private var catPanel: OverlayPanel!
    private var catView: CatView!
    private var food: Bowl!
    private var water: Bowl!
    private var ball: Ball!
    private var link: CADisplayLink?
    private var linkStarted: CFTimeInterval = 0
    private var watchdog: Timer?
    private var panelWindow: NSPanel?

    private var lastTick: CFTimeInterval = 0
    private var clock: Double = 0
    private var cursorOnDesktop = false
    private var lastProbe: Double = -10
    private var probeCursor = CGPoint(-1, -1)
    private var nextPublish: Double = 0
    private var nextSave: Double = 20
    private var pressAt: CGPoint?
    private var dragging = false
    private var iconState: (alert: Bool, sleeping: Bool)?
    private var avatarSleeping: Bool?
    private var sleptAt: Date?
    private var frameRate: Float = 60
    private static let perf = ProcessInfo.processInfo.environment["MAYA_PERF"] != nil
    private var perfStart: CFTimeInterval = 0, perfFrames = 0, perfDrawn = 0, perfRender: CFTimeInterval = 0

    /// Kedinin penceresi: kedi ortada; her yöne dönebilmesi, sıçraması ve balonu için pay bırakılır.
    static let catSize = CGSize(width: 240, height: 240)
    /// Bütün pencereler masaüstü katmanında: simgelerin üstünde, uygulama pencerelerinin altında.
    /// Kaplar ve yumak bir kat aşağıda: tıklamak onları öne getirse de kedi (yerken başı) hep üstte kalır.
    static let bowlLevel = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
    static let catLevel = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 2)

    private var s: CGFloat { CGFloat(model.size) }

    // MARK: Başlangıç

    func applicationDidFinishLaunching(_ notification: Notification) {
        let main = NSScreen.screens.first?.visibleFrame ?? CGRect(x: 0, y: 0, width: 1440, height: 900)
        cat = Cat(pos: CGPoint(main.midX, main.minY + main.height * 0.3))
        cat.scale = s

        catPanel = OverlayPanel(size: AppDelegate.catSize)
        catView = CatView(frame: CGRect(origin: .zero, size: AppDelegate.catSize))
        catView.autoresizingMask = [.width, .height]
        catView.effects = effects
        catPanel.contentView = catView

        food = Bowl(kind: .food, center: .zero, level: 0.6, scale: s)
        water = Bowl(kind: .water, center: .zero, level: 0.8, scale: s)
        for b in [food!, water!] {
            b.onMoved = { [unowned self, unowned b] in
                b.center = self.clampBowl(b.center)     // ekranın dışına ya da Dock'un altına bırakılmasın
                b.layout()
                self.saveState()
            }
            b.onClick = { [unowned self, unowned b] in b.kind == .food ? self.feed() : self.giveWater() }
        }

        ball = Ball(scale: s)
        ball.onThrow = { [unowned self] in self.cat.ballThrown(self.world()) }

        let firstRun = model.loadSaved() == nil
        restore()
        wireInteraction()
        setupStatusItem()
        wireModel()
        applySettings()

        for p in [catPanel!, food.panel, water.panel, ball.panel] {
            p.onMenu = { [unowned self] in self.showMenuAtCursor() }
        }

        startLink()
        let timer = Timer(timeInterval: 1.5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.reviveIfStuck() }
        }
        timer.tolerance = 0.5
        RunLoop.main.add(timer, forMode: .common)
        watchdog = timer

        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification,
                                               object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.screensChanged() }
        }
        let ws = NSWorkspace.shared.notificationCenter
        ws.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.sleptAt = Date()
                self?.saveState()
            }
        }
        ws.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, let t = self.sleptAt else { return }
                self.applyAbsence(hours: Date().timeIntervalSince(t) / 3600)
                self.sleptAt = nil
            }
        }

        cat.events = { [unowned self] e in self.handle(e) }

        // ilk açılışta masaüstü pencerelerle kaplı olabilir: panel kendini tanıtır
        if firstRun {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in self?.openPanel() }
        }

        // simge görünmüyorsa menünün yerini Maya söyler (kullanıcı bir kez açana kadar)
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) { [weak self] in
            guard let self, self.iconHidden, !self.cat.isSleeping,
                  !UserDefaults.standard.bool(forKey: "knowsMenu") else { return }
            self.effects.say("Bana sağ tıkla!")
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        saveState()
    }

    private func wireInteraction() {
        catView.onPress = { [unowned self] m in
            pressAt = m
            dragging = false
        }
        catView.onDrag = { [unowned self] m in
            guard let p = pressAt else { return }
            if !dragging && m.distance(to: p) > 4 {
                dragging = true
                cat.beginCarry(at: m)
                NSCursor.closedHand.push()
            }
            if dragging { cat.carry(to: m) }
        }
        catView.onRelease = { [unowned self] _ in
            if dragging {
                cat.endCarry(world())
                NSCursor.pop()
                saveState()
            } else if pressAt != nil {
                cat.pet()
            }
            dragging = false
            pressAt = nil
        }
    }

    private func wireModel() {
        model.feed = { [unowned self] in feed() }
        model.giveWater = { [unowned self] in giveWater() }
        model.pet = { [unowned self] in cat.pet(); publish() }
        model.call = { [unowned self] in callCat() }
        model.play = { [unowned self] in playWithCat() }
        model.toggleSleep = { [unowned self] in cat.toggleSleep(); publish() }
        model.quit = { [unowned self] in
            saveState()
            NSApp.terminate(nil)
        }
        model.onSettingsChanged = { [unowned self] in applySettings() }
    }

    // MARK: Menü çubuğu

    private func setupStatusItem() {
        // Yeni simgeler en sola eklenir; orada çentiğin altında kalabilir ya da Hidden Bar gibi
        // uygulamalarca gizlenebilir. İlk açılışta sağa yakın bir yer istenir (sağ kenardan uzaklık).
        // Kullanıcı simgeyi ⌘ ile sürüklerse macOS yeni yerini aynı anahtara yazar, ona dokunulmaz.
        let place = "NSStatusItem Preferred Position Maya"
        if UserDefaults.standard.object(forKey: place) == nil { UserDefaults.standard.set(340, forKey: place) }
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.autosaveName = "Maya"
        if let b = statusItem.button {
            b.image = StatusIcon.image(alert: false, sleeping: false)
            b.target = self
            b.action = #selector(statusClicked(_:))
            b.sendAction(on: [.leftMouseUp, .rightMouseUp])
            b.toolTip = "Maya"
        }
        let host = NSHostingController(rootView: MayaPanel(model: model))
        host.sizingOptions = .preferredContentSize
        popover.contentViewController = host
        popover.behavior = .transient
        popover.animates = true
    }

    @objc private func statusClicked(_ sender: NSStatusBarButton) {
        let ev = NSApp.currentEvent
        if ev?.type == .rightMouseUp || ev?.modifierFlags.contains(.control) == true {
            showMenu()
            return
        }
        if popover.isShown {
            popover.performClose(nil)
        } else {
            publish(force: true)
            NSApp.activate(ignoringOtherApps: true)
            popover.show(relativeTo: sender.bounds, of: sender, preferredEdge: .minY)
        }
    }

    /// Simge çentiğin altında kalmış ya da sığmamış olsa da menüye ulaşılabilsin.
    private func showMenuAtCursor() {
        UserDefaults.standard.set(true, forKey: "knowsMenu")
        buildMenu().popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
    }

    private func showMenu() {
        statusItem.menu = buildMenu()
        statusItem.button?.performClick(nil)
        statusItem.menu = nil
    }

    /// Simge ekran dışına itilmiş ya da (çentikli ekranda menü çubuğu dolunca) çentiğin altında kalmış.
    private var iconHidden: Bool {
        guard let f = statusItem.button?.window?.frame, let s = NSScreen.screens.first else { return false }
        if f.midX < s.frame.minX { return true }
        guard let left = s.auxiliaryTopLeftArea, let right = s.auxiliaryTopRightArea else { return false }
        return f.midX > left.maxX && f.midX < right.minX
    }

    /// Paneli menü çubuğundan bağımsız, taşınabilir küçük bir pencerede açar.
    private func openPanel() {
        publish(force: true)
        let w: NSPanel
        if let panelWindow { w = panelWindow } else {
            let host = NSHostingController(rootView: MayaPanel(model: model))
            host.sizingOptions = .preferredContentSize
            w = NSPanel(contentViewController: host)
            w.styleMask = [.titled, .closable]
            w.title = "Maya"
            w.level = .floating
            w.hidesOnDeactivate = false
            w.isReleasedWhenClosed = false
            panelWindow = w
        }
        if !w.isVisible, let v = screen(near: cat.pos)?.visibleFrame {
            // Kedinin yanında, ekrandan taşmadan. Boyu, içerik ilk kez çizilmeden önce hesaplanır;
            // yoksa sonradan aşağı uzayıp ekrandan taşar.
            if let content = w.contentViewController?.view { w.setContentSize(content.fittingSize) }
            let size = w.frame.size
            let x = cat.pos.x + 60 * s + size.width < v.maxX ? cat.pos.x + 60 * s : cat.pos.x - 60 * s - size.width
            w.setFrameOrigin(CGPoint(clamp(x, v.minX + 8, max(v.minX + 8, v.maxX - size.width - 8)),
                                     clamp(cat.pos.y - size.height / 2, v.minY + 8, max(v.minY + 8, v.maxY - size.height - 8))))
        }
        NSApp.activate(ignoringOtherApps: true)
        w.makeKeyAndOrderFront(nil)
    }

    /// Uygulama açıkken yeniden açılırsa (Finder, Spotlight) panel gelir.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        openPanel()
        return false
    }

    private func buildMenu() -> NSMenu {
        let menu = NSMenu()
        func add(_ title: String, _ sel: Selector, _ symbol: String) {
            let item = NSMenuItem(title: title, action: sel, keyEquivalent: "")
            item.target = self
            item.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)
            menu.addItem(item)
        }
        add("Paneli Aç", #selector(menuPanel), "slider.horizontal.3")
        menu.addItem(.separator())
        add("Mama Ver", #selector(menuFeed), "fork.knife")
        add("Su Ver", #selector(menuWater), "drop.fill")
        add("Sev", #selector(menuPet), "heart.fill")
        add("Oyna", #selector(menuPlay), "tennisball.fill")
        add("Çağır", #selector(menuCall), "hand.wave.fill")
        menu.addItem(.separator())
        add(cat.isSleeping ? "Uyandır" : "Uyut", #selector(menuSleep), cat.isSleeping ? "sun.max.fill" : "moon.zzz.fill")
        add(model.hidden ? "Göster" : "Gizle", #selector(menuHide), model.hidden ? "eye.fill" : "eye.slash.fill")
        menu.addItem(.separator())
        add("Çık", #selector(menuQuit), "xmark.circle")
        return menu
    }

    @objc private func menuPanel() { openPanel() }
    @objc private func menuFeed() { feed() }
    @objc private func menuWater() { giveWater() }
    @objc private func menuPet() { cat.pet() }
    @objc private func menuPlay() { playWithCat() }
    @objc private func menuCall() { callCat() }
    @objc private func menuSleep() { cat.toggleSleep() }
    @objc private func menuHide() { model.hidden.toggle() }
    @objc private func menuQuit() { model.quit() }

    // MARK: Eylemler

    private func feed() {
        if !model.showBowls { model.showBowls = true }
        if model.hidden { model.hidden = false }
        food.fill()
        cat.foodServed(at: food.center)
        publish(force: true)
    }

    private func giveWater() {
        if !model.showBowls { model.showBowls = true }
        if model.hidden { model.hidden = false }
        water.fill()
        cat.waterServed(at: water.center)
        publish(force: true)
    }

    private func callCat() {
        if model.hidden { model.hidden = false }
        cat.call(to: NSEvent.mouseLocation, world())
    }

    private func playWithCat() {
        if model.hidden { model.hidden = false }
        cat.play(world())
        publish(force: true)
    }

    private func handle(_ e: CatEvent) {
        let s = self.s
        switch e {
        case .hearts(let n):
            effects.hearts(at: cat.headWorld() + CGPoint(0, 10 * s), scale: s, count: n)
        case .say(let text):
            effects.say(text)
        case .zzz:
            effects.z(at: cat.headWorld() + CGPoint(4 * s, 8 * s), scale: s, facing: 1)
        case .landed:
            effects.dust(at: cat.pos, scale: s)
        case .wantBall(let p):
            ball.show(at: p)
        case .bat(let v):
            ball.hit(v)
        }
    }

    // MARK: Ayarlar

    private func applySettings() {
        let s = self.s
        forceRender = true
        cat.scale = s
        for b in [food!, water!] {
            b.scale = s
            b.center = clampBowl(b.center)
            b.layout()
        }
        ball.scale = s
        ball.layout()
        if catPanel.level != AppDelegate.catLevel { catPanel.level = AppDelegate.catLevel }
        for p in [food.panel, water.panel, ball.panel] where p.level != AppDelegate.bowlLevel { p.level = AppDelegate.bowlLevel }
        if model.hidden {
            catPanel.orderOut(nil)
            food.panel.orderOut(nil)
            water.panel.orderOut(nil)
            ball.hide()
            ball.panel.orderOut(nil)
            cat.pause()
            effects.clear()
        } else {
            if model.showBowls {
                food.panel.orderFrontRegardless()
                water.panel.orderFrontRegardless()
            } else {
                food.panel.orderOut(nil)
                water.panel.orderOut(nil)
            }
            catPanel.orderFrontRegardless()
        }
        renderCat()
        publish(force: true)
    }

    // MARK: Dünya

    private func world() -> World {
        World(cursor: NSEvent.mouseLocation,
              cursorOnDesktop: cursorOnDesktop,
              follow: model.followMouse && !model.hidden,
              food: model.showBowls ? food.info : nil,
              water: model.showBowls ? water.info : nil,
              ball: ball.info,
              bounds: { [unowned self] p in self.walkBounds(p) },
              onScreen: { [unowned self] p in self.nearestOnScreen(p) })
    }

    private func nearestOnScreen(_ p: CGPoint) -> CGPoint {
        guard let f = screen(near: p)?.frame, !f.contains(p) else { return p }
        return CGPoint(clamp(p.x, f.minX, f.maxX - 1), clamp(p.y, f.minY, f.maxY - 1))
    }

    private func screen(near p: CGPoint) -> NSScreen? {
        if let sc = NSScreen.screens.first(where: { $0.frame.contains(p) }) { return sc }
        return NSScreen.screens.min { a, b in
            dist(p, a.frame) < dist(p, b.frame)
        }
    }

    private func dist(_ p: CGPoint, _ r: CGRect) -> CGFloat {
        let dx = max(r.minX - p.x, 0, p.x - r.maxX)
        let dy = max(r.minY - p.y, 0, p.y - r.maxY)
        return hypot(dx, dy)
    }

    /// Kedinin dolaşabileceği alan: ekranın görünür kısmı, kenarlardan biraz içeride
    /// (üstte konuşma balonuna yer kalır).
    private func walkBounds(_ p: CGPoint) -> CGRect {
        let s = self.s
        guard let v = screen(near: p)?.visibleFrame else { return CGRect(x: 0, y: 0, width: 800, height: 600) }
        return CGRect(x: v.minX + 36 * s, y: v.minY + 34 * s,
                      width: max(10, v.width - 72 * s), height: max(10, v.height - 34 * s - 60 * s))
    }

    private func clampBowl(_ p: CGPoint) -> CGPoint {
        guard let v = screen(near: p)?.visibleFrame else { return p }
        let m = 24 * s
        return CGPoint(clamp(p.x, v.minX + m, v.maxX - m), clamp(p.y, v.minY + m, v.maxY - m))
    }

    private func screensChanged() {
        forceRender = true
        let w = world()
        let b = w.bounds(cat.pos)
        cat.pos = CGPoint(clamp(cat.pos.x, b.minX, b.maxX), clamp(cat.pos.y, b.minY, b.maxY))
        for bowl in [food!, water!] {
            bowl.center = clampBowl(bowl.center)
            bowl.layout()
        }
        startLink()             // zamanlayıcı ekrana bağlıdır: ekranlar değişince yenisi kurulur
    }

    // MARK: Kare döngüsü

    private func startLink() {
        link?.invalidate()
        link = nil
        linkStarted = CACurrentMediaTime()
        guard let screen = NSScreen.screens.first else { return }
        let new = screen.displayLink(target: self, selector: #selector(tick(_:)))
        new.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 60, preferred: 60)
        frameRate = 60
        new.add(to: .main, forMode: .common)
        link = new
    }

    /// Ekran uykudayken kurulan ya da ekranı kaybolan zamanlayıcı, ekran açılınca kendiliğinden
    /// dönmeyebilir ve kedi donup kalır. Ekran açıkken kare gelmiyorsa yenisi kurulur.
    private func reviveIfStuck() {
        guard CGDisplayIsAsleep(CGMainDisplayID()) == 0,
              CACurrentMediaTime() - max(lastTick, linkStarted) > 1.5 else { return }
        startLink()
    }

    @objc private func tick(_ link: CADisplayLink) {
        let now = CACurrentMediaTime()
        let gap = lastTick == 0 ? 1.0 / 60 : now - lastTick
        let dt = clamp(gap, 0, 0.25)                    // gizliyken 5 fps: 0,2 sn
        lastTick = now
        // ekran kapalıyken kare gelmez; o arada acıkıp susar, dinlenir (Mac uyuduysa didWake ekler)
        if gap > 5 { applyAbsence(hours: gap / 3600) }
        clock += dt

        let cursor = NSEvent.mouseLocation
        // Pencere listesini okumak pahalı: fare kıpırdarken sık, dururken seyrek bak
        // (yalnızca imlecin altındaki pencerenin kendisi değişmiş olabilir).
        if !model.followMouse || model.hidden {
            cursorOnDesktop = false
        } else if (cursor != probeCursor && clock - lastProbe >= 0.15) || clock - lastProbe >= 1 {
            cursorOnDesktop = DesktopProbe.cursorOnDesktop(cursor)
            lastProbe = clock
            probeCursor = cursor
        }

        // Seyrek karelerde (gizliyken, uykuda) fizik kararlı kalsın diye küçük adımlarla ilerle.
        let w = world()
        var rest = dt
        repeat {
            let step = min(rest, 1.0 / 30)
            if model.hidden { cat.idle(step) } else { cat.update(step, w) }
            rest -= step
        } while rest > 1e-6

        if cat.isEating && food.level > 0 {
            let amount = min(food.level, dt * 5.0 / 60)
            food.level -= amount
            cat.needs.satiety = min(100, cat.needs.satiety + amount * 60)
        }
        if cat.isDrinking && water.level > 0 {
            let amount = min(water.level, dt * 6.0 / 70)
            water.level -= amount
            cat.needs.hydration = min(100, cat.needs.hydration + amount * 70)
        }

        if !model.hidden {
            if model.showBowls {
                food.update(dt, mouthWorld: cat.isEating ? cat.mouthWorld() : nil)
                water.update(dt, mouthWorld: cat.isDrinking ? cat.mouthWorld() : nil)
            }
            // yumak, kedinin patisinin yetişebileceği alanda kalır
            ball.update(dt, bounds: walkBounds(ball.info?.center ?? cat.pos).insetBy(dx: -14 * s, dy: -14 * s),
                        obstacles: model.showBowls ? [food.center, water.center] : [],
                        inUse: cat.activity == .play)
            effects.update(dt)
            let t0 = CACurrentMediaTime()
            renderCat()
            perfRender += CACurrentMediaTime() - t0
            updateHitTesting(cursor)
        }
        if AppDelegate.perf {
            perfFrames += 1
            if now - perfStart >= 2 {
                let span = now - perfStart
                FileHandle.standardError.write(String(format: "tick %.1f/s  çizim %.1f/s  %.2f ms  hedef %.0f  %@\n",
                    Double(perfFrames) / span, Double(perfDrawn) / span, perfRender / Double(max(perfDrawn, 1)) * 1000,
                    frameRate, "\(cat.activity)").data(using: .utf8)!)
                perfStart = now; perfFrames = 0; perfDrawn = 0; perfRender = 0
            }
        }

        adaptFrameRate(link)
        if clock >= nextPublish {
            publish()
            nextPublish = clock + 0.5
        }
        if clock >= nextSave {
            saveState()
            nextSave = clock + 20
        }
    }

    /// Kedi hareketsizken daha seyrek çiz: pil ve işlemci dostu. Gizliyken yalnızca ihtiyaçlar işler.
    private func adaptFrameRate(_ link: CADisplayLink) {
        let fps: Float
        if model.hidden { fps = 5 }
        else if dragging { fps = 60 }
        else {
            switch cat.motion {
            case .moving: fps = 60
            case .active: fps = 30
            case .calm: fps = 30           // değişmeyen kareler zaten çizilmiyor
            case .asleep: fps = 15
            }
        }
        let busy = !model.hidden && (effects.needsSmoothMotion || food.isAnimating || water.isAnimating)
        let rolling = !model.hidden && ball.isAnimating
        let target = rolling ? 60 : (busy ? max(fps, 30) : fps)
        if target != frameRate {
            frameRate = target
            link.preferredFrameRateRange = CAFrameRateRange(minimum: target / 2, maximum: target, preferred: target)
        }
    }

    /// Ekrana en son çizilen durum: yeni kare gözle görülür şekilde farklı değilse çizim atlanır.
    private struct Drawn {
        var frame: CatFrame
        var pos: CGPoint
        var heading: CGFloat, liftScale: CGFloat, landSquash: CGFloat, scale: CGFloat
    }
    private var drawn: Drawn?
    private var hadEffects = false
    /// Bir sonraki karenin mutlaka çizilmesi gerektiğinde (boyut, ekran değişimi).
    private var forceRender = true

    private func renderCat() {
        let s = self.s
        let frame = cat.frame()
        let state = Drawn(frame: frame, pos: cat.pos, heading: cat.heading, liftScale: frame.liftScale,
                          landSquash: cat.landSquash, scale: s)
        let effectsLive = !effects.isEmpty
        if let d = drawn, !forceRender, !effectsLive, !hadEffects, d.scale == state.scale {
            // kedinin boyu ~60 punto: açıdaki fark uçlarda ~30 × açı kadar kayma yapar
            var diff = frame.visualDifference(d.frame) * s
            diff = max(diff, abs(cat.pos.x - d.pos.x), abs(cat.pos.y - d.pos.y))
            diff = max(diff, abs(angleDiff(state.heading, d.heading)) * 30 * s,
                       abs(state.liftScale - d.liftScale) * 30 * s, abs(state.landSquash - d.landSquash) * 4 * s)
            // ~0,4 piksel (sakin dururken ~0,6): fark görünmez, eski kare kalsın
            let calm = cat.motion == .calm || cat.motion == .asleep
            if diff < (calm ? 0.3 : 0.2) { return }
        }
        drawn = state
        hadEffects = effectsLive
        forceRender = false

        let size = CGSize(width: AppDelegate.catSize.width * s, height: AppDelegate.catSize.height * s)
        let desired = cat.pos - CGPoint(size.width / 2, size.height / 2)
        let bs = catPanel.backingScaleFactor
        let snapped = CGPoint((desired.x * bs).rounded(.down) / bs, (desired.y * bs).rounded(.down) / bs)
        if catPanel.frame.origin != snapped || catPanel.frame.size != size {
            catPanel.setFrame(CGRect(origin: snapped, size: size), display: false)
        }
        catView.center = cat.pos - snapped
        catView.frameData = frame
        catView.catScale = s
        catView.heading = state.heading
        catView.liftScale = state.liftScale
        catView.landSquash = state.landSquash
        catView.origin = snapped
        effects.bubbleAnchor = cat.headWorld() + CGPoint(0, 16 * s)
        effects.bubbleSide = cos(cat.heading) >= 0 ? 1 : -1
        if catView.render() { perfDrawn += 1 } else { forceRender = true }   // sonraki karede yeniden dene
    }

    /// Pencereler yalnızca kedinin/kabın tam üstünde tıklamayı yakalar; gerisi alttaki uygulamaya geçer.
    private func updateHitTesting(_ cursor: CGPoint) {
        if dragging {
            if catPanel.ignoresMouseEvents { catPanel.ignoresMouseEvents = false }
            return
        }
        let local = cursor - catPanel.frame.origin
        let hit = catPanel.frame.contains(cursor) && catView.hitTest(local: local)
        if catPanel.ignoresMouseEvents == hit { catPanel.ignoresMouseEvents = !hit }
        for b in [food!, water!] {
            let h = model.showBowls && (b.hitTest(cursor) || b.view.isDragging)
            if b.panel.ignoresMouseEvents == h { b.panel.ignoresMouseEvents = !h }
        }
        let onBall = ball.hitTest(cursor) || ball.view.isDragging
        if ball.panel.ignoresMouseEvents == onBall { ball.panel.ignoresMouseEvents = !onBall }
    }

    // MARK: Panel ve simge

    private func publish(force: Bool = false) {
        let shown = popover.isShown || panelWindow?.isVisible == true || force
        if shown {
            if abs(model.needs.satiety - cat.needs.satiety) > 0.3 || abs(model.needs.hydration - cat.needs.hydration) > 0.3
                || abs(model.needs.energy - cat.needs.energy) > 0.3 || abs(model.needs.happiness - cat.needs.happiness) > 0.3 {
                model.needs = cat.needs
            }
            let status = cat.statusText
            if model.status != status { model.status = status }
            if abs(model.foodLevel - food.level) > 0.01 { model.foodLevel = food.level }
            if abs(model.waterLevel - water.level) > 0.01 { model.waterLevel = water.level }
            if avatarSleeping != cat.isSleeping || model.avatar == nil {
                avatarSleeping = cat.isSleeping
                model.avatar = Portrait.image(size: 120, sleeping: cat.isSleeping)
            }
        }
        if model.sleeping != cat.isSleeping { model.sleeping = cat.isSleeping }
        let alert = cat.needs.satiety < 25 || cat.needs.hydration < 25
        if iconState?.alert != alert || iconState?.sleeping != cat.isSleeping {
            iconState = (alert, cat.isSleeping)
            statusItem?.button?.image = StatusIcon.image(alert: alert, sleeping: cat.isSleeping)
        }
    }

    // MARK: Kayıt

    private func saveState() {
        model.save(MayaModel.Saved(needs: cat.needs, savedAt: Date(),
                                   catX: cat.pos.x, catY: cat.pos.y,
                                   food: food.level, water: water.level,
                                   foodX: food.center.x, foodY: food.center.y,
                                   waterX: water.center.x, waterY: water.center.y))
    }

    private func restore() {
        let main = NSScreen.screens.first?.visibleFrame ?? CGRect(x: 0, y: 0, width: 1440, height: 900)
        let s = self.s
        food.center = CGPoint(main.minX + 110 * s, main.minY + 60 * s)
        water.center = CGPoint(main.minX + 162 * s, main.minY + 60 * s)
        guard let st = model.loadSaved() else { return }
        cat.needs = st.needs
        food.level = clamp(st.food, 0, 1)
        water.level = clamp(st.water, 0, 1)
        let onScreen: (CGPoint) -> Bool = { p in NSScreen.screens.contains { $0.frame.contains(p) } }
        let cp = CGPoint(st.catX, st.catY)
        if onScreen(cp) { cat.pos = cp }
        if let x = st.foodX, let y = st.foodY, onScreen(CGPoint(x, y)) { food.center = CGPoint(x, y) }
        if let x = st.waterX, let y = st.waterY, onScreen(CGPoint(x, y)) { water.center = CGPoint(x, y) }
        applyAbsence(hours: Date().timeIntervalSince(st.savedAt) / 3600)
    }

    /// Uygulama kapalıyken ya da Mac uykudayken geçen süre. Maya fazla perişan olmasın diye taban var.
    private func applyAbsence(hours raw: Double) {
        let h = clamp(raw, 0, 72)
        guard h > 0.01 else { return }
        var n = cat.needs
        n.satiety = max(n.satiety - 7 * h, min(n.satiety, 20))
        n.hydration = max(n.hydration - 8 * h, min(n.hydration, 20))
        n.energy = min(100, n.energy + 30 * h)
        n.happiness = max(n.happiness - 2 * h, min(n.happiness, 40))
        cat.needs = n
    }
}
