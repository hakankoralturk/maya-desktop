import AppKit

/// Maya'nın ihtiyaçları (0…100).
struct Needs: Codable, Equatable {
    var satiety: Double = 80      // tokluk
    var hydration: Double = 80    // su
    var energy: Double = 90
    var happiness: Double = 80

    mutating func clampAll() {
        satiety = clamp(satiety, 0, 100)
        hydration = clamp(hydration, 0, 100)
        energy = clamp(energy, 0, 100)
        happiness = clamp(happiness, 0, 100)
    }
}

struct BowlInfo {
    var center: CGPoint
    var level: Double
}

/// Yün yumağı: yeri, hızı ve o an kullanıcının elinde olup olmadığı.
struct BallInfo {
    var center: CGPoint
    var vel: CGPoint
    var held: Bool
}

/// Kedinin her karede baktığı dünya.
struct World {
    var cursor: CGPoint
    var cursorOnDesktop: Bool
    var follow: Bool
    var food: BowlInfo?
    var water: BowlInfo?
    var ball: BallInfo?
    var bounds: (CGPoint) -> CGRect
    /// Bir ekranın üstünde değilse en yakın ekrandaki nokta.
    var onScreen: (CGPoint) -> CGPoint = { $0 }
}

enum CatEvent {
    case hearts(Int)
    case say(String)
    case zzz
    case landed
    case wantBall(CGPoint)      // oynamak için yumak ister (nerede belirsin)
    case bat(CGPoint)           // yumağa vurdu (yeni hız)
}

/// Maya'nın beyni ve bedeni: davranış, hareket ve animasyon. Tepeden görünüş; kedi her yöne döner.
@MainActor
final class Cat {
    enum Activity: Hashable {
        case stand, sit, loaf, sleep, groom, stretch, wander, follow, goTo
        case goEat, eat, goDrink, drink, petted, carried, land, meow, pounce
        case goSleep, settle, rouse             // köşe arar, dönüp yerini yapar, uyanır
        case play, chaseTail, zoom              // yumak, kuyruk kovalama, deli koşusu
    }
    private enum PlayPhase { case wait, watch, chase, stalk, leap, bat }

    var scale: CGFloat = 1
    var pos: CGPoint
    var needs = Needs()
    var events: (CatEvent) -> Void = { _ in }

    private(set) var activity: Activity = .sit
    private(set) var heading: CGFloat = .pi / 2
    private(set) var speed: CGFloat = 0
    private(set) var time: Double = 0
    private(set) var lift: CGFloat = 0              // yerden yükseklik (tasarım birimi)
    private(set) var landSquash: CGFloat = 0

    private var angVel: CGFloat = 0
    private var turnBend: CGFloat = 0
    private var faceAngle: CGFloat?
    private var liftVel: CGFloat = 0
    private var since: Double = 0
    private var until: Double = 4
    private var target: CGPoint?
    private var holdUntil: Double = 0

    // takip
    private var settled = false
    private var settledSpot = CGPoint.zero
    private var settledAt: Double = 0
    private var offDesktopAt: Double?
    private var cursorStillAt: Double = 0
    private var lastCursor = CGPoint.zero
    private var jiggle: CGFloat = 0
    private var lastFollowEnd: Double = -100

    // istekler
    private var eagerFood = false
    private var eagerWater = false
    private var mealBowl = CGPoint.zero
    private var sleepAfterLoaf = false
    private var restPose: Pose = .sit
    private var nextMeow: Double = 20
    private var nextZ: Double = 0
    private var nextHeart: Double = 0
    private var callLook: CGPoint?
    private var glanceAt: CGPoint?
    private var glanceUntil: Double = 0

    // pusu
    private var pouncePhase = 0
    private var pounceAt: Double = 0
    private var leapFrom = CGPoint.zero
    private var leapTo = CGPoint.zero

    // uyku: kediler uyumayı sever, arada bir köşeye kıvrılır
    private var nextNap: Double = rnd(120, 260)
    private var napLength: Double = 300
    private var circled: CGFloat = 0
    private var settleTurn: CGFloat = 0

    // oyun
    private var nextPlay: Double = rnd(50, 120)
    private var wantsPlay = false
    private var playPhase = PlayPhase.wait
    private var phaseAt: Double = 0
    private var phaseEnd: Double = 0
    private var playUntil: Double = 0
    private var batLeft = true
    private var batted = false
    private var laps = 0

    // bedensel durum
    /// Hangi yana kıvrıldığı (+1 sol, -1 sağ): kuyruk ve uyku hep aynı tarafta durmasın.
    private var side: CGFloat = chance(0.5) ? 1 : -1
    private var running = false
    private(set) var pose: Pose = .sit
    private var gait = Gait()
    private var walk: CGFloat = 0
    private var trot: CGFloat = 0
    private var run: CGFloat = 0
    private var tailPhase: CGFloat = 0
    private var breathPhase: CGFloat = 0
    private var breathDepth: CGFloat = 0.02
    private var face = FaceState()
    private var breath: CGFloat = 1
    private var blinkStart: Double = -1
    private var nextBlink: Double = 2
    private var lookTurn: CGFloat = 0
    private var lookSign: CGFloat = 1
    private var idleTurn: CGFloat = 0
    private var nextIdleTurn: Double = 3
    private var earStart: Double = -10
    private var earSide: CGFloat = 1
    private var nextEar: Double = 5

    // taşıma
    private var scruff = CGPoint.zero
    private var carryTarget = CGPoint.zero
    static let scruffDistance: CGFloat = 13

    init(pos: CGPoint) {
        self.pos = pos
        heading = CGFloat.random(in: 0..<(2 * .pi))
    }

    // MARK: Dışarıya açık durum

    var isSleeping: Bool { activity == .sleep }
    var isEating: Bool { activity == .eat && !chewingPause }
    var isDrinking: Bool { activity == .drink }
    var isCarried: Bool { activity == .carried }
    /// Havadayken kamera yaklaşır gibi büyür.
    var liftScale: CGFloat { 1 + lift * 0.0045 }

    /// Ne kadar akıcı çizilmesi gerektiği: yer değiştirirken tam hız, yerinde hareketlerde
    /// orta, sakin dururken düşük. Pil ve işlemci dostu olmak için.
    enum Motion { case moving, active, calm, asleep }
    var motion: Motion {
        if speed > 2 * scale || abs(angVel) > 0.15 || lift > 0 || landSquash > 0 || walk > 0.02 { return .moving }
        switch activity {
        case .carried, .pounce, .land, .chaseTail, .settle, .zoom: return .moving
        case .play: return playPhase == .watch || playPhase == .wait ? .active : .moving
        case .follow, .goTo, .goEat, .goDrink, .wander, .goSleep, .rouse,
             .petted, .groom, .eat, .drink, .stretch, .meow: return .active
        case .sleep: return .asleep
        case .stand, .sit, .loaf: return .calm
        }
    }

    /// Sıçrayışın havadaki anı: konumu sıçrayış belirler, yürüyüş değil.
    private var leaping: Bool {
        (activity == .pounce && pouncePhase == 1) || (activity == .play && playPhase == .leap)
    }

    private var chewingPause: Bool {
        guard activity == .eat else { return false }
        return CGFloat(time - since).truncatingRemainder(dividingBy: 5.5) > 4.3
    }

    /// Baş merkezinin kedi uzayındaki yaklaşık yeri.
    private func headLocal() -> CGPoint {
        let bend = pose.bend + turnBend
        let (shoulder, frontA) = Rig.spine(pose.length, bend, 0)
        return shoulder + CGPoint.polar(frontA, pose.neck * 0.42)
            + CGPoint.polar(frontA + pose.headTurn + lookTurn, pose.neck * 0.58)
    }

    func headWorld() -> CGPoint {
        pos + headLocal().rotated(heading) * (scale * liftScale)
    }

    /// Ağzın dünyadaki yeri (su içerken dalgalar buradan yayılır).
    func mouthWorld() -> CGPoint {
        let a = heading + pose.bend / 2 + pose.headTurn + lookTurn
        return headWorld() + CGPoint.polar(a, 8 * pose.headScale * scale)
    }

    var statusText: String {
        switch activity {
        case .sleep: return "Mışıl mışıl uyuyor"
        case .eat: return "Mamasını yiyor"
        case .drink: return "Su içiyor"
        case .goEat: return running ? "Mamaya koşuyor" : "Mamaya gidiyor"
        case .goDrink: return "Suya gidiyor"
        case .goSleep: return "Kıvrılacak köşe arıyor"
        case .settle: return "Yerini yapıyor"
        case .rouse: return "Uyandı, sana bakıyor"
        case .play: return "Yumağıyla oynuyor"
        case .chaseTail: return "Kuyruğunu kovalıyor"
        case .zoom: return "Dört nala koşturuyor"
        case .carried: return "Havada sallanıyor"
        case .petted: return "Mırıl mırıl…"
        case .follow: return settled ? "Fareni izliyor" : "Fareni kovalıyor"
        case .pounce: return "Pusuda!"
        case .groom: return "Tüylerini yalıyor"
        case .stretch: return "Geriniyor"
        case .goTo: return "Sana geliyor"
        default:
            if needs.satiety < 25 { return "Karnı acıkmış" }
            if needs.hydration < 25 { return "Susamış" }
            if needs.energy < 25 { return "Uykusu gelmiş" }
            if activity == .wander { return "Etrafı keşfediyor" }
            if activity == .loaf { return "Keyif yapıyor" }
            return needs.happiness > 65 ? "Keyfi yerinde" : "Biraz ilgi bekliyor"
        }
    }

    // MARK: Komutlar

    func pet() {
        needs.happiness = min(100, needs.happiness + 10)
        switch activity {
        case .sleep:
            // tıklayınca uyanır: önce başını kaldırıp bakar, sonra gerinir
            rouse()
            events(.say("Mrrp?"))
        case .rouse, .play, .zoom, .chaseTail:
            events(.hearts(1))
        case .carried, .pounce, .land:
            return
        default:
            restPose = activity == .loaf ? .loaf : .sit
            start(.petted, for: 3.4)
            nextHeart = time
        }
    }

    func call(to p: CGPoint, _ w: World) {
        if activity == .carried { return }
        if activity == .sleep { needs.energy = max(needs.energy, 40) }
        start(.goTo)
        let away = (pos - p).length > 1 ? (pos - p).normalized : CGPoint(0, -1)
        target = clampToBounds(p + away * 34 * scale, w)
        callLook = p
        events(.say("Miyav?"))
    }

    func toggleSleep() {
        if activity == .sleep { rouse() } else if activity != .carried {
            settleDown(for: rnd(480, 900))
        }
    }

    /// Yumağıyla oynasın. Uyuyorsa önce uyanır; çok yorgunsa istemez.
    func play(_ w: World) {
        switch activity {
        case .carried, .land, .eat, .drink: wantsPlay = true
        case .sleep: wantsPlay = true; rouse()
        case .rouse, .stretch: wantsPlay = true
        default:
            if needs.energy < 8 { events(.say("Çok uykum var…")); return }
            beginPlay(w)
        }
    }

    /// Kullanıcı yumağı attı ya da yumağa dokundu: uyanıksa peşine düşer.
    func ballThrown(_ w: World) {
        switch activity {
        case .play:
            playUntil = max(playUntil, time + 14)
            if playPhase == .watch || playPhase == .stalk { enter(.watch, for: 0.15) }
        case .stand, .sit, .loaf, .groom, .wander, .follow, .meow, .petted, .goTo, .goSleep, .settle, .chaseTail, .zoom:
            if needs.energy >= 8 { beginPlay(w) }
        case .rouse, .stretch:
            wantsPlay = true
        case .sleep:                    // uykusunda yalnızca kulağı oynar
            nextEar = time
        case .goEat, .eat, .goDrink, .drink, .carried, .land, .pounce:
            break
        }
    }

    /// Kaba mama konunca. Karnı tok değilse gelir; tıkabasa tok ise söyler.
    func foodServed(at bowl: CGPoint) {
        glance(at: bowl)
        if needs.satiety >= 97 {
            if activity != .sleep { events(.say("Karnım tok!")) }
            return
        }
        eagerFood = true
        if activity == .sleep && needs.satiety < 60 { rouse() }
    }

    func waterServed(at bowl: CGPoint) {
        glance(at: bowl)
        if needs.hydration >= 97 {
            if activity != .sleep { events(.say("Susamadım!")) }
            return
        }
        eagerWater = true
        if activity == .sleep && needs.hydration < 60 { rouse() }
    }

    private func glance(at p: CGPoint) {
        glanceAt = p
        glanceUntil = time + 2.2
    }

    func beginCarry(at mouse: CGPoint) {
        start(.carried)
        speed = 0
        angVel = 0
        liftVel = 0
        scruff = pos + CGPoint.polar(heading, Cat.scruffDistance * scale)
        carryTarget = mouse
    }

    func carry(to mouse: CGPoint) {
        carryTarget = mouse
    }

    func endCarry(_ w: World) {
        pos = clampToBounds(pos, w)
        liftVel = 0
        start(.land, for: 1.4)
        needs.happiness = max(0, needs.happiness - 1)
    }

    // MARK: Güncelleme

    func update(_ dt: Double, _ w: World) {
        time += dt
        let moved = w.cursor.distance(to: lastCursor)
        if moved > 1.5 { cursorStillAt = time }
        jiggle = jiggle * CGFloat(exp(-dt * 1.6)) + (moved < 300 ? moved : 0)
        lastCursor = w.cursor

        updateNeeds(dt)
        think(w)
        move(dt, w)
        animate(dt, w)
    }

    /// Gizlenince: ne yapıyorsa bırakır (uyuyorsa uyumayı sürdürür).
    func pause() {
        lift = 0
        liftVel = 0
        landSquash = 0
        speed = 0
        angVel = 0
        running = false
        wantsPlay = false
        if activity != .sleep { start(.sit, for: 3) }
    }

    /// Gizliyken davranış durur, yalnızca ihtiyaçlar işler.
    func idle(_ dt: Double) { updateNeeds(dt) }

    private func updateNeeds(_ dt: Double) {
        let h = dt / 3600
        let asleep = activity == .sleep
        needs.satiety -= (asleep ? 5 : 10) * h
        needs.hydration -= (asleep ? 6 : 12) * h
        if asleep { needs.energy += 28 * h } else { needs.energy -= (running ? 90 : (speed > 5 ? 30 : 7)) * h }
        if activity == .follow || activity == .pounce { needs.happiness += 18 * h }
        if activity == .play || activity == .zoom || activity == .chaseTail { needs.happiness += 240 * h }
        needs.happiness -= ((needs.satiety < 25 || needs.hydration < 25) ? 8 : 1.5) * h
        needs.clampAll()
    }

    private func start(_ a: Activity, for d: Double = 0) {
        let wasLow: Set<Activity> = [.loaf, .sleep, .sit, .groom, .eat, .drink, .petted, .meow]
        let moving: Set<Activity> = [.wander, .follow, .goTo, .goEat, .goDrink, .goSleep, .play, .zoom]
        // ayaktan yere geçerken hangi yana kıvrılacağını seçer
        if !wasLow.contains(activity) && wasLow.contains(a) && activity != .settle && activity != .rouse {
            side = chance(0.5) ? 1 : -1
        }
        if wasLow.contains(activity) && moving.contains(a) { holdUntil = time + 0.45 }
        if activity == .follow && a != .follow { lastFollowEnd = time }
        if a != .goTo && !(a == .sit && activity == .goTo) { callLook = nil }
        activity = a
        since = time
        until = d > 0 ? time + d : .infinity
        settled = false
        faceAngle = nil
        if !moving.contains(a) { target = nil }
    }

    // MARK: Uyku

    /// Başını kaldırıp bakar; ardından gerinir.
    private func rouse() {
        start(.rouse, for: 1.5)
        wokeUp()
    }

    /// Kendiliğinden uyanınca gerinerek kalkar.
    private func wake() {
        start(.stretch, for: 2.6)
        wokeUp()
    }

    private func wokeUp() {
        sleepAfterLoaf = false
        nextNap = time + (needs.energy < 25 ? rnd(40, 80) : rnd(240, 540))
        nextPlay = max(nextPlay, time + rnd(20, 60))
    }

    /// Olduğu yerde bir iki tur dönüp kıvrılır.
    private func settleDown(for length: Double) {
        napLength = length
        start(.settle)
        side = chance(0.5) ? 1 : -1
        circled = 0
        settleTurn = CGFloat(rnd(1.2, 2.1)) * 2 * .pi
    }

    /// Uyumak için kenarda ya da köşede, kapların ve imlecin uzağında bir yer.
    private func napSpot(_ w: World) -> CGPoint {
        let b = w.bounds(pos), s = scale
        var best = clampToBounds(pos, w), bestScore = CGFloat.infinity
        for _ in 0..<14 {
            let u = CGFloat.random(in: 0...1)
            // yarısı köşeye yakın, yarısı kenar boyunca
            let e = chance(0.5) ? (u < 0.5 ? u * 0.12 : 1 - (1 - u) * 0.12) : u
            let q: CGPoint
            switch Int.random(in: 0..<4) {
            case 0: q = CGPoint(b.minX, lerp(b.minY, b.maxY, e))
            case 1: q = CGPoint(b.maxX, lerp(b.minY, b.maxY, e))
            case 2: q = CGPoint(lerp(b.minX, b.maxX, e), b.minY)
            default: q = CGPoint(lerp(b.minX, b.maxX, e), b.maxY)
            }
            var score = q.distance(to: pos) + CGFloat.random(in: 0...260) * s
            for bowl in [w.food, w.water] where (bowl?.center.distance(to: q) ?? .infinity) < 70 * s { score += 5000 }
            if w.cursorOnDesktop && w.cursor.distance(to: q) < 120 * s { score += 3000 }
            if score < bestScore { bestScore = score; best = q }
        }
        return best
    }

    private func goNap(_ w: World) {
        napLength = needs.energy < 45 ? rnd(600, 1200) : rnd(150, 420)
        start(.goSleep)
        target = napSpot(w)
    }

    // MARK: Oyun

    private func beginPlay(_ w: World) {
        wantsPlay = false
        start(.play)
        playUntil = time + rnd(22, 40)
        if let ball = w.ball {
            faceAngle = (ball.center - pos).angle
            enter(.watch, for: rnd(0.3, 0.7))
        } else {
            enter(.wait, for: 1)
            events(.wantBall(clampToBounds(pos + CGPoint.polar(heading + CGFloat.random(in: -0.5...0.5), 85 * scale), w)))
        }
    }

    private func enter(_ p: PlayPhase, for d: Double = 0) {
        playPhase = p
        phaseAt = time
        phaseEnd = time + d
        target = nil
        if p != .chase { faceAngle = nil }
    }

    private func endPlay() {
        needs.happiness = min(100, needs.happiness + 4)
        nextPlay = time + rnd(150, 330)
        start(chance(0.5) ? .loaf : .sit, for: rnd(4, 9))
    }

    /// Yumakla oyun: bakar, koşup yetişir, patisiyle vurur; bazen pusuya yatıp üstüne atlar.
    private func updatePlay(_ w: World) {
        let s = scale
        guard let ball = w.ball else {
            if playPhase != .wait || time > phaseEnd { endPlay() }
            return
        }
        let to = ball.center - pos
        let d = to.length
        let err = angleDiff(to.angle, heading)
        if time > playUntil && (playPhase == .watch || playPhase == .chase) { endPlay(); return }

        switch playPhase {
        case .wait:
            enter(.watch, for: 0.5)
        case .watch:
            if abs(err) > 0.35 { faceAngle = to.angle }
            guard time > phaseEnd, !ball.held else { return }
            let still = ball.vel.length < 12 * s
            enter(still && d > 65 * s && d < 190 * s && chance(0.45) ? .stalk : .chase, for: rnd(0.8, 1.4))
        case .chase:
            if ball.held { enter(.watch, for: 0.3); return }
            if time - phaseAt > 9 { endPlay(); return }
            if d < 45 * s {                 // bir pati boyu geride durur: yumak başının altında kalmaz
                target = nil
                faceAngle = to.angle
                if abs(err) < 0.45 {
                    batLeft = err > 0
                    batted = false
                    enter(.bat, for: 0.42)
                }
            } else {
                target = clampToBounds(ball.center - to.normalized * 37 * s, w)
                // kenara sıkışan yumağa daha fazla yaklaşamıyorsa olduğu yerden uzanır
                if target!.distance(to: pos) < 4 * s { batLeft = err > 0; batted = false; enter(.bat, for: 0.42) }
            }
        case .stalk:
            faceAngle = to.angle
            if ball.held || d > 230 * s { enter(.chase); return }
            if time > phaseEnd && abs(err) < 0.2 {
                leapFrom = pos
                leapTo = clampToBounds(ball.center - to.normalized * 14 * s, w)
                enter(.leap, for: 0.4)
            }
        case .leap:
            let t = CGFloat((time - phaseAt) / 0.4)
            if t < 1 {
                pos = leapFrom.lerp(leapTo, t)
                lift = sin(.pi * t) * 22
            } else {
                pos = leapTo
                lift = 0
                landSquash = 1
                events(.landed)
                events(.bat(CGPoint.polar(heading + CGFloat.random(in: -0.7...0.7), CGFloat.random(in: 150...230) * s)))
                enter(.watch, for: rnd(0.35, 0.7))
            }
        case .bat:
            if !batted && time - phaseAt > 0.16 {
                batted = true
                // sol pati sağa, sağ pati sola savurur
                let a = to.angle + (batLeft ? -1 : 1) * CGFloat.random(in: 0.05...0.75)
                events(.bat(CGPoint.polar(a, CGFloat.random(in: 170...330) * s)))
            }
            if time > phaseEnd { enter(.watch, for: rnd(0.2, 0.6)) }
        }
    }

    private func beginZoom(_ w: World) {
        start(.zoom)
        laps = Int.random(in: 3...6)
        nextLap(w)
        nextPlay = time + rnd(150, 330)
    }

    private func nextLap(_ w: World) {
        laps -= 1
        let b = w.bounds(pos), s = scale
        var best = pos
        for _ in 0..<8 {
            let q = CGPoint(CGFloat.random(in: b.minX...b.maxX), CGFloat.random(in: b.minY...b.maxY))
            if q.distance(to: pos) > best.distance(to: pos) { best = q }
            if best.distance(to: pos) > 320 * s { break }
        }
        target = best
    }

    private func clampToBounds(_ p: CGPoint, _ w: World) -> CGPoint {
        let b = w.bounds(p)
        return CGPoint(clamp(p.x, b.minX, b.maxX), clamp(p.y, b.minY, b.maxY))
    }

    // MARK: Karar

    private func think(_ w: World) {
        switch activity {
        case .carried:
            return
        case .land:
            if time > until && lift <= 0 { start(.stand, for: rnd(0.6, 1.4)) }
            return
        case .pounce:
            updatePounce(w)
            return
        case .petted:
            if time >= nextHeart { events(.hearts(1)); nextHeart = time + 0.6 }
            if time > until { start(restPose.length < 18 ? .sit : .loaf, for: rnd(3, 6)) }
            return
        case .rouse:
            if time > until { start(.stretch, for: 2.4) }
            return
        case .stretch:
            if time > until {
                if wantsPlay { beginPlay(w) } else { start(.stand, for: rnd(0.8, 1.5)) }
            }
            return
        case .goSleep:
            if hungry(w) { break }
            if time - since > 40 { settleDown(for: napLength) }     // yol uzadıysa olduğu yerde
            return
        case .settle:
            if hungry(w) { break }
            if circled >= settleTurn { start(.sleep) }
            return
        case .sleep:
            if time >= nextZ { events(.zzz); nextZ = time + 3.2 }
            // yorgunsa daha uzun uyur ama en çok yarım saat
            if time - since > napLength && (needs.energy > 45 || time - since > 1800) { wake() }
            return
        case .play:
            if hungry(w) { break }
            updatePlay(w)
            return
        case .zoom:
            if hungry(w) { break }
            if target == nil { nextPlay = time + rnd(150, 330); start(chance(0.6) ? .loaf : .sit, for: rnd(5, 9)) }
            return
        case .chaseTail:
            if time > until { start(.sit, for: rnd(3, 6)) }
            return
        case .eat:
            if (w.food?.level ?? 0) <= 0.001 || needs.satiety >= 99.5 || time > until { finishMeal(ate: true) }
            return
        case .drink:
            if (w.water?.level ?? 0) <= 0.001 || needs.hydration >= 99.5 || time > until { finishMeal(ate: false) }
            return
        case .goEat:
            guard let food = w.food, food.level > 0.001 else { start(.stand, for: 1); return }
            if food.center.distance(to: mealBowl) > 1 { goMeal(food.center, drink: false, other: w.water?.center, w) }
            return
        case .goDrink:
            guard let water = w.water, water.level > 0.001 else { start(.stand, for: 1); return }
            if water.center.distance(to: mealBowl) > 1 { goMeal(water.center, drink: true, other: w.food?.center, w) }
            return
        default:
            break
        }

        let calm: Set<Activity> = [.stand, .sit, .loaf, .groom, .wander, .follow, .goTo, .meow,
                                   .goSleep, .settle, .play, .zoom]
        if calm.contains(activity) {
            if needs.hydration < (eagerWater ? 97 : 40), let water = w.water, water.level > 0.02 {
                goMeal(water.center, drink: true, other: w.food?.center, w); return
            }
            if needs.satiety < (eagerFood ? 97 : 40), let food = w.food, food.level > 0.02 {
                goMeal(food.center, drink: false, other: w.water?.center, w); return
            }
            eagerFood = false
            eagerWater = false
            if needs.energy < 10 && activity != .goTo {
                nextNap = min(nextNap, time + 60)
                if time > nextNap { goNap(w); return }
            }
            if wantsPlay && needs.energy >= 8 && activity != .goTo { beginPlay(w); return }
            let starving = needs.satiety < 25 && (w.food?.level ?? 0) <= 0.02
            let parched = needs.hydration < 25 && (w.water?.level ?? 0) <= 0.02
            if (starving || parched) && time > nextMeow && activity != .follow && activity != .goTo {
                start(.meow, for: 2.4)
                events(.say(parched && !starving ? "Miyav… susadım" : "Miyav… acıktım"))
                nextMeow = time + rnd(45, 90)
                return
            }
        }

        // masaüstünde fareyi takip
        let cursorActive = w.follow && w.cursorOnDesktop
        if activity == .follow {
            if cursorActive {
                offDesktopAt = nil
            } else {
                if offDesktopAt == nil { offDesktopAt = time }
                if time - offDesktopAt! > 1.0 { start(.sit, for: rnd(3, 7)); return }
            }
            // imleç uzun süre kıpırdamazsa sıkılır, kendi hayatına döner
            if settled && time - cursorStillAt > 22 { start(.sit); chooseNext(w); return }
            updateFollow(w)
            return
        }
        let canFollow: Set<Activity> = [.stand, .sit, .loaf, .groom, .wander, .meow]
        if cursorActive && canFollow.contains(activity) && needs.energy > 8 && !sleepAfterLoaf
            && time - lastFollowEnd > 0.6 && time - cursorStillAt < 1.5 {
            offDesktopAt = nil
            start(.follow)
            return
        }

        if time > until && activity != .wander && activity != .goTo { chooseNext(w) }
    }

    /// Mama ya da su yeni kondu ve canı çekiyor: oyunu, köşe aramayı bırakır.
    private func hungry(_ w: World) -> Bool {
        (eagerFood && needs.satiety < 97 && (w.food?.level ?? 0) > 0.02)
            || (eagerWater && needs.hydration < 97 && (w.water?.level ?? 0) > 0.02)
    }

    private func chooseNext(_ w: World) {
        let e = needs.energy
        if time > nextNap { goNap(w); return }
        if time > nextPlay && e > 30 {
            let r = Double.random(in: 0..<1)
            if r < 0.76 { beginPlay(w) }
            else if r < 0.88 { beginZoom(w) }
            else {
                nextPlay = time + rnd(150, 330)
                start(.chaseTail, for: rnd(2.4, 3.8))
                side = chance(0.5) ? 1 : -1
            }
            return
        }
        if sleepAfterLoaf && activity == .loaf {
            sleepAfterLoaf = false
            goNap(w)
            return
        }
        if e < 28 && chance(0.5) && activity != .loaf {
            start(.loaf, for: rnd(4, 8)); sleepAfterLoaf = true; return
        }
        let r = Double.random(in: 0..<1)
        switch activity {
        case .sit:
            if r < 0.28 { start(.groom, for: rnd(4, 7)) }
            else if r < 0.65 { wander(w) }
            else if r < 0.82 { start(.loaf, for: rnd(8, 18)); sleepAfterLoaf = e < 60 && chance(0.5) }
            else { start(.stand, for: rnd(2, 4)) }
        case .loaf:
            if r < 0.4 { start(.stretch, for: 2.6) } else if r < 0.75 { start(.sit, for: rnd(4, 9)) } else { wander(w) }
        case .groom:
            if r < 0.5 { start(.sit, for: rnd(3, 8)) } else { wander(w) }
        case .stand, .meow, .stretch:
            if r < 0.55 { wander(w) } else if r < 0.85 { start(.sit, for: rnd(5, 12)) } else { start(.loaf, for: rnd(8, 16)) }
        default:
            start(.sit, for: rnd(4, 8))
        }
    }

    private func wander(_ w: World) {
        let s = scale
        let b = w.bounds(pos)
        var t = pos
        for _ in 0..<12 {
            // çoğunlukla baktığı yöne doğru, arada geriye döner
            let ang = heading + CGFloat.random(in: -1.6...1.6) + (chance(0.2) ? .pi : 0)
            let d = CGFloat.random(in: 90...340) * s
            t = pos + CGPoint.polar(ang, d)
            if b.contains(t) { break }
        }
        start(.wander)
        target = clampToBounds(t, w)
    }

    /// Kaba gidilecek yer: başı kabın üstüne gelecek şekilde, geldiği yönden. Öteki kabın üstüne basmaz.
    private func mealSpot(_ bowl: CGPoint, other: CGPoint?, _ w: World) -> CGPoint {
        let reach = (Pose.eat.length / 2 + Pose.eat.neck + 2.5) * scale
        let approach = (pos - bowl).length > 1 ? (pos - bowl).angle : -.pi / 2
        var best = bowl + CGPoint.polar(approach, reach)
        var bestScore = CGFloat.infinity
        for k in 0..<16 {
            let a = approach + CGFloat(k) * (2 * .pi / 16)
            let spot = bowl + CGPoint.polar(a, reach)
            var score = abs(angleDiff(a, approach))
            if !w.bounds(spot).contains(spot) { score += 10 }
            if let o = other, o.distance(to: spot) < 34 * scale || o.distance(to: bowl.lerp(spot, 0.5)) < 26 * scale {
                score += 5
            }
            if score < bestScore { bestScore = score; best = spot }
        }
        return clampToBounds(best, w)
    }

    private func goMeal(_ bowl: CGPoint, drink: Bool, other: CGPoint?, _ w: World) {
        mealBowl = bowl
        if activity != (drink ? .goDrink : .goEat) { start(drink ? .goDrink : .goEat) }
        target = mealSpot(bowl, other: other, w)
    }

    private func finishMeal(ate: Bool) {
        if ate { eagerFood = false } else { eagerWater = false }
        needs.happiness = min(100, needs.happiness + 4)
        if chance(0.6) { start(.groom, for: rnd(4, 7)) } else { start(.sit, for: rnd(4, 8)) }
    }

    private func updateFollow(_ w: World) {
        let s = scale
        let away = (pos - w.cursor).length > 1 ? (pos - w.cursor).normalized : CGPoint.polar(heading + .pi)
        let spot = clampToBounds(w.cursor + away * 32 * s, w)
        if settled {
            if spot.distance(to: settledSpot) > 40 * s && w.cursor.distance(to: pos) > 48 * s {
                settled = false
                target = spot
            } else {
                target = nil
                let want = (w.cursor - pos).angle
                if abs(angleDiff(want, heading)) > 1.0 { faceAngle = want }
                let near = headWorld().distance(to: w.cursor) < 160 * s
                if jiggle > 260 * s && near && needs.energy > 20 && time - settledAt > 1.0 {
                    startPounce()
                }
            }
        } else if w.cursor.distance(to: pos) < 42 * s {
            target = nil                    // zaten yanında: geri çekilmeden oturur
            arrived(w)
        } else {
            target = spot
        }
    }

    // MARK: Pusu ve sıçrama

    private func startPounce() {
        start(.pounce)
        pouncePhase = 0
        pounceAt = time + rnd(0.9, 1.5)
        jiggle = 0
    }

    private func updatePounce(_ w: World) {
        let s = scale
        switch pouncePhase {
        case 0:
            let want = (w.cursor - pos).angle
            faceAngle = want
            if time >= pounceAt && abs(angleDiff(want, heading)) < 0.2 {
                pouncePhase = 1
                leapFrom = pos
                var to = w.cursor - CGPoint.polar(heading, 16 * s)
                let d = to - leapFrom
                if d.length > 210 * s { to = leapFrom + d.normalized * 210 * s }
                if d.length < 30 * s { to = leapFrom + CGPoint.polar(heading, 30 * s) }
                leapTo = clampToBounds(to, w)
                pounceAt = time
                faceAngle = nil
            }
        case 1:
            let t = CGFloat((time - pounceAt) / 0.42)
            if t >= 1 {
                pos = leapTo
                lift = 0
                landSquash = 1
                pouncePhase = 2
                pounceAt = time
                events(.landed)
            } else {
                pos = leapFrom.lerp(leapTo, t)
                lift = sin(.pi * t) * 26
            }
        default:
            if time - pounceAt > 0.6 {
                start(.follow)
                needs.happiness = min(100, needs.happiness + 3)
            }
        }
    }

    // MARK: Hareket

    private func maxSpeed(_ d: CGFloat) -> CGFloat {
        let s = scale
        if running { return (activity == .zoom ? 290 : 250) * s }
        switch activity {
        case .follow: return (d > 90 * s ? 95 : 52) * s
        case .goEat, .goDrink, .goTo, .play, .zoom: return 100 * s
        default: return 44 * s
        }
    }

    /// Uzaktaki hedefe koşar, yaklaşınca yavaşlar. Başlama ve bırakma mesafesi farklı: ikisi arasında gidip gelmez.
    private func updateRunning(_ d: CGFloat) {
        let limits: (start: CGFloat, stop: CGFloat)
        switch activity {
        case .follow, .goTo: limits = (200, 75)
        case .goEat: limits = (150, 70)
        case .play: limits = (95, 50)
        case .zoom: limits = (0, 0)
        default: running = false; return
        }
        running = d > (running ? limits.stop : limits.start) * scale && needs.energy > 5
    }

    private func move(_ dt: Double, _ w: World) {
        let s = scale
        let fdt = CGFloat(dt)

        // bırakılınca yere iner
        if activity != .carried && !leaping && (lift > 0 || liftVel != 0) {
            liftVel -= 900 * fdt
            lift += liftVel * fdt
            if lift <= 0 {
                lift = 0
                liftVel = 0
                landSquash = 1
                events(.landed)
            }
        }
        landSquash = max(0, landSquash - fdt * 4)

        if activity == .carried {
            // ense imlece yapışık; gövde sürüklenme yönünün arkasında kalır
            let prev = scruff
            scruff = damp(scruff, carryTarget, 22, dt)
            let v = (scruff - prev) * (1 / max(fdt, 0.001))
            let want: CGFloat = v.length > 70 * s ? clamp(angleDiff(v.angle, heading) * 6, -7, 7) : 0
            angVel = damp(angVel, want, 8, dt)
            heading += angVel * fdt
            pos = scruff - CGPoint.polar(heading, Cat.scruffDistance * s)
            lift = damp(lift, 32, 7, dt)
            speed = 0
            running = false
            turnBend = damp(turnBend, clamp(angVel * 0.3, -0.8, 0.8), 6, dt)
            return
        }
        if activity == .pounce || leaping {
            speed = 0
            running = false
            if leaping || pouncePhase != 0 { angVel = damp(angVel, 0, 10, dt); turnBend = damp(turnBend, 0, 8, dt); return }
        }

        var wantSpeed: CGFloat = 0
        var wantTurn: CGFloat = 0
        var arrivedNow = false
        // hedefin olduğu ekran çıkarıldıysa en yakın yere yürür
        if let t = target, w.onScreen(t) != t { target = clampToBounds(t, w) }
        if let t = target, time >= holdUntil, activity != .pounce {
            let to = t - pos
            let d = to.length
            updateRunning(d)
            // deli koşusunda köşeleri keser, durmadan döner
            if d > (activity == .zoom && laps > 0 ? 45 : 3) * s {
                let err = angleDiff(to.angle, heading)
                let agile: CGFloat = running ? 4.8 : 3.2
                wantTurn = clamp(err * 4.5, -agile, agile)
                let align = max(0, cos(err))
                // oyunda son ana kadar hızlı gelir, tam yanında durur
                let brake = activity == .play ? sqrt(900 * s * d) + 15 * s : d * 2.4 + 10 * s
                wantSpeed = min(maxSpeed(d), activity == .zoom && laps > 0 ? .infinity : brake)
                    * max(running ? 0.3 : 0, align * align)
            } else {
                arrivedNow = true
            }
        } else if activity == .settle {
            running = false
            wantTurn = side * 3.4               // yatmadan önce kendi çevresinde döner
            wantSpeed = 22 * s
            circled += abs(angVel) * fdt
        } else if activity == .chaseTail {
            running = false
            wantTurn = side * 7.5
            wantSpeed = 26 * s
        } else if let fa = faceAngle {
            running = false
            let err = angleDiff(fa, heading)
            if abs(err) > 0.05 { wantTurn = clamp(err * 4, -2.6, 2.6) } else if activity != .pounce { faceAngle = nil }
        } else {
            running = false
        }
        angVel = damp(angVel, wantTurn, 9, dt)
        heading += angVel * fdt
        let accel: CGFloat = (wantSpeed > speed ? (running ? 560 : 300) : 520) * s * fdt
        speed += clamp(wantSpeed - speed, -accel, accel)
        // farklı boydaki ekranlar arasında geçerken aradaki boşluğa çıkmaz, kenar boyunca yürür
        if speed > 0 { pos = w.onScreen(pos + CGPoint.polar(heading, speed * fdt)) }
        turnBend = damp(turnBend, clamp(angVel * 0.42, -0.95, 0.95), 7, dt)
        if arrivedNow { arrived(w) }
    }

    private func arrived(_ w: World) {
        target = nil
        switch activity {
        case .wander:
            if chance(0.5) { start(.stand, for: rnd(1.5, 3.5)) } else { start(.sit, for: rnd(5, 10)) }
        case .goTo:
            let look = callLook
            start(.sit, for: rnd(6, 10))
            if let look { faceAngle = (look - pos).angle; callLook = look }
        case .goEat:
            start(.eat, for: 24)
            faceAngle = (mealBowl - pos).angle
        case .goDrink:
            start(.drink, for: 16)
            faceAngle = (mealBowl - pos).angle
        case .goSleep:
            settleDown(for: napLength)
        case .zoom:
            if laps > 0 { nextLap(w) }
        case .follow:
            settled = true
            settledSpot = pos
            settledAt = time
            faceAngle = (w.cursor - pos).angle
        default:
            break
        }
    }

    // MARK: Animasyon

    private func animate(_ dt: Double, _ w: World) {
        let s = scale
        let t = CGFloat(time)
        var tp: Pose
        var rate: CGFloat = 5
        var pupil: CGFloat = 0.4
        var look: CGPoint?
        face.style = .normal

        /// Duruşu kıvrıldığı yana göre aynalar.
        func sided(_ p: Pose) -> Pose { side > 0 ? p : p.mirrored }
        let tailUp: (inout Pose) -> Void = { p in
            // tepeden bakınca dik kuyruk kısa görünür, ucu kanca gibi kıvrılır
            p.tailAngle = 0
            p.tailCurl = deg(70)
            p.tailLength = 0.62
            p.tailWave = 0.1
        }

        switch activity {
        case .stand, .wander, .land, .goSleep:
            tp = .stand
            if activity == .land { rate = 9 }
        case .goEat, .goDrink, .goTo:
            tp = .stand
            tailUp(&tp)
            pupil = 0.6
            if activity == .goTo { look = callLook }
        case .follow:
            if settled {
                tp = sided(time - cursorStillAt > 12 ? .loaf : .sit)
                tp.tailWave = 0.035             // sakin sakin izler
            } else {
                tp = .stand
                tailUp(&tp)
            }
            pupil = 0.75
            look = w.cursor
        case .sit:
            tp = sided(.sit)
            if time - since < 4, let c = callLook { look = c }
        case .meow:
            tp = sided(.sit)
            let k = CGFloat(min(1, (time - since) / 0.9))
            tp.headScale = 1.1 + 0.07 * sin(k * .pi)
        case .loaf:
            tp = sided(.loaf)
        case .settle:
            tp = .stand
            tp.neck = 10
            tp.headTurn = side * 0.55
            tp.headScale = 0.96
            tp.tailCurl = -side * 1.4
        case .sleep:
            tp = sided(.sleep)
            face.style = .sleep
            rate = 2.4
        case .rouse:
            tp = sided(.rouse)
            pupil = 0.7
            rate = 6
            // uykulu uykulu gözünü açar
            let k = time - since
            if k < 0.35 { tp.eyes = 0.35 } else if k > 0.7 && k < 0.95 { tp.eyes = 0.3 }
        case .chaseTail:
            tp = side > 0 ? .chaseTail : Pose.chaseTail.mirrored
            pupil = 1
            rate = 7
        case .zoom:
            tp = .stand
            pupil = 1
        case .play:
            pupil = 1
            look = w.ball?.center
            switch playPhase {
            case .wait, .watch:
                tp = .crouch
                tp.earsBack = 0
                tp.tailCurl = 0.7
                tp.tailWave = 0.12
            case .chase:
                tp = .stand
                tailUp(&tp)
            case .stalk:
                tp = .crouch
                if time - phaseAt > 0.3 { tp.bend = 0.1 * sin(t * 20); tp.tailWave = 0.3 }
                rate = 7
            case .leap:
                tp = .leap
                rate = 14
            case .bat:
                let k = CGFloat(clamp((time - phaseAt) / 0.42, 0, 1))
                tp = .bat(sin(.pi * min(1, k * 1.25)), left: batLeft)
                rate = 26
            }
        case .groom:
            tp = sided(.groom)
            tp.headTurn += 0.1 * sin(t * 3.6)
            let lick = CGPoint(1.2 * sin(t * 3.6 + 1), 0.6 * sin(t * 3.6))
            if side > 0 { tp.pawFL += lick } else { tp.pawFR += lick }
            tp.eyes = 0.45
            rate = 4
        case .stretch:
            tp = .stretch
            rate = 3
        case .eat:
            tp = .eat
            if chewingPause {
                tp.neck = 12
                tp.headScale = 1.0
            }
            tp.neck += 0.7 * sin(t * 11)
            tp.headTurn += 0.05 * sin(t * 5.5)
        case .drink:
            tp = .eat
            tp.neck += 0.3 * sin(t * 2 * .pi * 3)
        case .petted:
            tp = sided(restPose)
            tp.headTurn = 0.14 * sin(t * 1.7)
            tp.earsBack = 0.25
            tp.tailWave = 0.04
            face.style = .happy
            rate = 4
        case .carried:
            tp = .carried
            tp.pawFL.x += 1.2 * sin(t * 2.3)
            tp.pawFR.x += 1.2 * sin(t * 2.3 + 0.6)
            tp.pawHL.x += 1.0 * sin(t * 2.0 + 1)
            tp.pawHR.x += 1.0 * sin(t * 2.0 + 1.6)
            rate = 8
            pupil = 0.85
        case .pounce:
            switch pouncePhase {
            case 0:
                tp = .crouch
                if time - since > 0.45 {
                    tp.bend = 0.1 * sin(t * 20)          // popo kıpırdatma
                    tp.tailWave = 0.35
                }
                look = w.cursor
                rate = 7
            case 1:
                tp = .leap
                rate = 14
            default:
                tp = .stand
                rate = 8
            }
            pupil = 1
        }

        // Yakındaki imlece ya da az önce doldurulan kaba bakar.
        let quiet: Set<Activity> = [.sleep, .eat, .drink, .groom, .carried, .stretch, .petted, .settle, .chaseTail, .rouse, .zoom]
        if look == nil, time < glanceUntil, let g = glanceAt, !quiet.contains(activity) { look = g }
        if look == nil && !quiet.contains(activity) && headWorld().distance(to: w.cursor) < 150 * s {
            look = w.cursor
            pupil = max(pupil, 0.6)
        }
        let idle: Set<Activity> = [.sit, .stand, .loaf]
        if idle.contains(activity) && time > nextIdleTurn {
            idleTurn = chance(0.35) ? 0 : CGFloat.random(in: -0.9...0.9)
            nextIdleTurn = time + rnd(1.8, 5)
        }
        var turnTarget: CGFloat = 0
        if let L = look {
            let front = heading + (pose.bend + turnBend) / 2
            let neck = pos + Rig.spine(pose.length, pose.bend + turnBend, 0).p.rotated(heading) * s
            var want = angleDiff((L - neck).angle, front)
            // tam arkasındaki şeye bakarken başı bir sağa bir sola savrulmasın
            if abs(want) > 2.2 { want = lookSign * abs(want) } else if abs(want) > 0.2 { lookSign = want > 0 ? 1 : -1 }
            // hedef boynunun dibindeyse yön anlamsızdır: düz bakar
            if (L - neck).length > 9 * s { turnTarget = clamp(want - tp.headTurn, -1.15, 1.15) }
        } else if idle.contains(activity) {
            turnTarget = idleTurn
        }

        run = damp(run, running ? clamp((speed - 110 * s) / (90 * s), 0, 1) : 0, 8, dt)
        if run > 0.01 {
            tp = Pose.mix(tp, .run, run)
            rate = max(rate, 9)
        }
        pose = Pose.mix(pose, tp, approach(rate, dt))
        tailPhase = (tailPhase + Rig.tailRate(pose.tailWave) * CGFloat(dt)).truncatingRemainder(dividingBy: 2 * .pi)
        lookTurn = damp(lookTurn, quiet.contains(activity) ? 0 : turnTarget, 5, dt)
        face.pupil = damp(face.pupil, pupil, 4, dt)

        let stepping = max(speed, abs(angVel) * 9 * s)
        walk = damp(walk, clamp(stepping / (28 * s), 0, 1), 10, dt)
        trot = damp(trot, clamp((speed - 80 * s) / (50 * s), 0, 1), 4, dt)
        gait.advance(stepping * CGFloat(dt) / s, trot: trot, run: run)

        // uyurken derin ve yavaş solur
        let asleep = activity == .sleep
        breathDepth = damp(breathDepth, asleep ? 0.035 : 0.02, 0.5, dt)
        breathPhase = (breathPhase + CGFloat(dt) * 2 * .pi / (asleep ? 4.4 : 3.2)).truncatingRemainder(dividingBy: 2 * .pi)
        breath = 1 + breathDepth * sin(breathPhase)

        if time >= nextBlink {
            blinkStart = time
            nextBlink = time + (chance(0.18) ? 0.32 : rnd(2.2, 6.0))
        }
        let bk = (time - blinkStart) / 0.17
        face.blink = bk >= 0 && bk < 1 ? CGFloat(sin(bk * .pi)) : 0

        if time > nextEar {
            earStart = time
            earSide = chance(0.5) ? -1 : 1
            nextEar = time + rnd(3.5, 11)
        }
        let ek = (time - earStart) / 0.3
        let tw: CGFloat = ek >= 0 && ek < 1 ? CGFloat(sin(ek * .pi)) * 0.7 : 0
        face.earTwitchL = earSide > 0 ? tw : 0
        face.earTwitchR = earSide < 0 ? tw : 0
    }

    // MARK: Çizim karesi

    func frame() -> CatFrame {
        var p = pose
        p.bend += turnBend
        p.headTurn += lookTurn
        return Rig.build(p, gait: gait, walk: walk, tailPhase: tailPhase, face: face, heading: heading,
                         lift: lift, breath: breath)
    }
}
