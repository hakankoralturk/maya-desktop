import CoreGraphics
import Foundation

// Maya tepeden görünür. Kedi uzayında uzunluklar "tasarım birimi"dir (boyut 1'de 1 punto).
// Yerel eksenler: +x kedinin baktığı yön, +y sol yanı. Orijin gövdenin ortası.

/// Bir duruş: gövdenin, başın, patilerin ve kuyruğun yerleşimi. Duruşlar birbirine yumuşakça karışır.
struct Pose {
    var length: CGFloat = 28            // omuzdan kalçaya omurga boyu
    var bend: CGFloat = 0               // omurganın toplam bükümü (radyan, + sola kıvrılır)
    var chest: CGFloat = 1              // göğüs genişliği çarpanı
    var hips: CGFloat = 1               // kalça genişliği çarpanı
    var haunch: CGFloat = 0             // otururken yanlara taşan arka bacak kasları (0…1)
    var neck: CGFloat = 12.5            // omuzdan baş merkezine
    var headTurn: CGFloat = 0           // başın göğse göre dönüşü
    var headScale: CGFloat = 1          // yukarı kalkan baş kameraya yaklaşır, büyük görünür
    // Patiler bacak köklerine göre: ön patiler omuz, arka patiler kalça çerçevesinde (x ileri, y sol).
    var pawFL = CGPoint(4.5, 7.3), pawFR = CGPoint(4.5, -7.3)
    var pawHL = CGPoint(-3.0, 8.0), pawHR = CGPoint(-3.0, -8.0)
    var tailAngle: CGFloat = 0.12       // kuyruğun çıkış yönü (tam geriye göre, + sola)
    var tailCurl: CGFloat = 0.8         // kuyruk boyunca toplam kıvrım
    var tailCurlStart: CGFloat = 0      // kıvrımın başladığı yer (0 dipten, 0,5 ortadan)
    var tailLength: CGFloat = 1         // görünen kuyruk boyu (havadayken kısalır)
    var tailWave: CGFloat = 0.08        // salınım genliği
    var tailTop: CGFloat = 0            // > 0,5: kuyruk gövdenin ve başın üstünden geçer (uyurken burnunu örter)
    var earsBack: CGFloat = 0
    var eyes: CGFloat = 1               // göz açıklığı

    static func mix(_ a: Pose, _ b: Pose, _ t: CGFloat) -> Pose {
        func l(_ x: CGFloat, _ y: CGFloat) -> CGFloat { x + (y - x) * t }
        func p(_ x: CGPoint, _ y: CGPoint) -> CGPoint { x + (y - x) * t }
        var r = Pose()
        r.length = l(a.length, b.length); r.bend = l(a.bend, b.bend)
        r.chest = l(a.chest, b.chest); r.hips = l(a.hips, b.hips); r.haunch = l(a.haunch, b.haunch)
        r.neck = l(a.neck, b.neck); r.headTurn = l(a.headTurn, b.headTurn); r.headScale = l(a.headScale, b.headScale)
        r.pawFL = p(a.pawFL, b.pawFL); r.pawFR = p(a.pawFR, b.pawFR)
        r.pawHL = p(a.pawHL, b.pawHL); r.pawHR = p(a.pawHR, b.pawHR)
        r.tailAngle = l(a.tailAngle, b.tailAngle); r.tailCurl = l(a.tailCurl, b.tailCurl)
        r.tailCurlStart = l(a.tailCurlStart, b.tailCurlStart)
        r.tailLength = l(a.tailLength, b.tailLength); r.tailWave = l(a.tailWave, b.tailWave)
        r.tailTop = l(a.tailTop, b.tailTop)
        r.earsBack = l(a.earsBack, b.earsBack); r.eyes = l(a.eyes, b.eyes)
        return r
    }

    /// Aynadaki hâli: hep aynı yana kıvrılmasın, kuyruğu hep aynı tarafta durmasın.
    var mirrored: Pose {
        func f(_ q: CGPoint) -> CGPoint { CGPoint(q.x, -q.y) }
        var p = self
        p.bend = -bend; p.headTurn = -headTurn
        p.pawFL = f(pawFR); p.pawFR = f(pawFL); p.pawHL = f(pawHR); p.pawHR = f(pawHL)
        p.tailAngle = -tailAngle; p.tailCurl = -tailCurl
        return p
    }

    // MARK: Hazır duruşlar

    static let stand = Pose()

    /// Oturuş: tepeden bakınca armut biçimi; arka bacaklar yanlara taşar, kuyruk arkada yerde uzanır.
    static let sit: Pose = {
        var p = Pose()
        p.length = 12; p.chest = 0.96; p.hips = 1.2; p.haunch = 1
        p.neck = 8; p.headScale = 1.1
        p.pawFL = CGPoint(8, 3.2); p.pawFR = CGPoint(8, -3.2)
        p.pawHL = CGPoint(10, 11); p.pawHR = CGPoint(10, -11)
        p.tailAngle = deg(25); p.tailCurl = deg(120); p.tailCurlStart = 0.35; p.tailLength = 1.2
        p.tailWave = 0.025
        return p
    }()

    /// Ekmek somunu gibi çöreklenmiş: patiler altında, kuyruk yana yapışık.
    static let loaf: Pose = {
        var p = Pose()
        p.length = 21; p.chest = 1.1; p.hips = 1.1; p.haunch = 0.35
        p.neck = 10; p.headScale = 1.02
        p.pawFL = CGPoint(-1, 3.5); p.pawFR = CGPoint(-1, -3.5)
        p.pawHL = CGPoint(2, 4); p.pawHR = CGPoint(2, -4)
        p.tailAngle = deg(110); p.tailCurl = deg(120); p.tailCurlStart = 0.4; p.tailWave = 0.015
        return p
    }()

    /// Simit gibi kıvrılmış uyku: baş kuyruğa döner, kuyruk burnu örter.
    static let sleep: Pose = {
        var p = Pose()
        p.length = 30; p.bend = deg(155); p.chest = 1.15; p.hips = 1.2; p.haunch = 0.3
        p.neck = 8.5; p.headTurn = deg(88); p.headScale = 0.97
        p.pawFL = CGPoint(1, 2); p.pawFR = CGPoint(1, -2)
        p.pawHL = CGPoint(2, 3); p.pawHR = CGPoint(2, -3)
        p.tailAngle = deg(85); p.tailCurl = deg(255); p.tailCurlStart = 0.1; p.tailLength = 1.25
        p.tailWave = 0.01; p.tailTop = 1
        p.eyes = 0
        return p
    }()

    /// Yalanma: oturur, başını yana çevirip ön patisini yalar.
    static let groom: Pose = {
        var p = sit
        p.headTurn = deg(32); p.headScale = 1.06; p.neck = 9
        p.pawFL = CGPoint(11, 4.5)
        return p
    }()

    /// Gerinme: ön patiler ileri uzanır, gövde uzar, baş alçalır.
    static let stretch: Pose = {
        var p = Pose()
        p.length = 34; p.chest = 0.94; p.neck = 15; p.headScale = 0.93
        p.pawFL = CGPoint(16, 5.0); p.pawFR = CGPoint(16, -5.0)
        p.pawHL = CGPoint(-3, 7.2); p.pawHR = CGPoint(-3, -7.2)
        p.tailAngle = 0; p.tailCurl = 0.2; p.tailLength = 0.8; p.tailWave = 0.03
        p.eyes = 0.3
        return p
    }()

    /// Kaptan yerken: boyun uzanır, baş aşağıda (biraz küçük görünür).
    static let eat: Pose = {
        var p = Pose()
        p.length = 26; p.neck = 15.5; p.headScale = 0.92
        p.pawFL = CGPoint(4, 6.2); p.pawFR = CGPoint(4, -6.2)
        p.pawHL = CGPoint(0, 7.2); p.pawHR = CGPoint(0, -7.2)
        p.hips = 1.05; p.haunch = 0.15
        p.tailAngle = deg(-40); p.tailCurl = deg(-70); p.tailWave = 0.05
        return p
    }()

    /// Enseden tutulup kaldırılmış: gövde aşağı sarktığı için kısa görünür, patiler toplanır.
    static let carried: Pose = {
        var p = Pose()
        p.length = 21; p.chest = 0.95; p.hips = 0.88; p.neck = 11; p.headScale = 1.02
        p.pawFL = CGPoint(1, 4.6); p.pawFR = CGPoint(1, -4.6)
        p.pawHL = CGPoint(1, 4.8); p.pawHR = CGPoint(1, -4.8)
        p.tailAngle = 0; p.tailCurl = 0.25; p.tailLength = 0.55; p.tailWave = 0.06
        return p
    }()

    /// Pusu: alçalır, arka bacaklar toplanır, kulaklar hafif geride.
    static let crouch: Pose = {
        var p = Pose()
        p.length = 24; p.chest = 1.04; p.hips = 1.12; p.haunch = 0.4
        p.neck = 11.5; p.headScale = 0.95; p.earsBack = 0.3
        p.pawFL = CGPoint(4.5, 6.0); p.pawFR = CGPoint(4.5, -6.0)
        p.pawHL = CGPoint(3, 8.6); p.pawHR = CGPoint(3, -8.6)
        p.tailAngle = 0; p.tailCurl = 0.15; p.tailWave = 0.02
        return p
    }()

    /// Sıçrama: gövde uzar, ön patiler ileri, arka patiler geri.
    static let leap: Pose = {
        var p = Pose()
        p.length = 34; p.chest = 0.95; p.neck = 14
        p.pawFL = CGPoint(13, 4.5); p.pawFR = CGPoint(12, -4.5)
        p.pawHL = CGPoint(-12, 5); p.pawHR = CGPoint(-11, -5)
        p.tailAngle = 0; p.tailCurl = 0.1; p.tailWave = 0
        return p
    }()

    /// Dörtnala koşu: gövde alçak ve uzun, baş ileride, kulaklar yatık, kuyruk arkada savrulur.
    static let run: Pose = {
        var p = Pose()
        p.length = 30; p.chest = 0.95; p.hips = 0.97; p.neck = 14.5; p.headScale = 0.96; p.earsBack = 0.35
        p.pawFL = CGPoint(9, 6.6); p.pawFR = CGPoint(9, -6.6)
        p.pawHL = CGPoint(-5, 6.6); p.pawHR = CGPoint(-5, -6.6)
        p.tailAngle = 0; p.tailCurl = 0.2; p.tailWave = 0.09
        return p
    }()

    /// Uyandırılınca: kıvrıldığı yerden başını kaldırıp bakar.
    static let rouse: Pose = {
        var p = sleep
        p.eyes = 1; p.neck = 11; p.headScale = 1.07; p.headTurn = deg(48); p.bend = deg(135)
        return p
    }()

    /// Kuyruğunu kovalama: gövde iyice bükülür, baş kuyruğa uzanır, kuyruk ondan kaçar.
    static let chaseTail: Pose = {
        var p = Pose()
        p.length = 29; p.bend = deg(105); p.neck = 13.5; p.headTurn = deg(58); p.earsBack = 0.2
        p.tailAngle = deg(-30); p.tailCurl = deg(-75); p.tailWave = 0.1
        return p
    }()

    /// Pati atma: öne eğilir, bir patisini oyuncağa savurur. `reach` 0…1 patinin uzanışı.
    static func bat(_ reach: CGFloat, left: Bool) -> Pose {
        var p = Pose()
        p.length = 24; p.hips = 1.08; p.haunch = 0.3; p.neck = 11; p.headScale = 0.98
        p.pawHL = CGPoint(1, 8.4); p.pawHR = CGPoint(1, -8.4)
        let hit = CGPoint(6 + 14 * reach, 11 - 2 * reach)
        if left { p.pawFL = hit } else { p.pawFR = CGPoint(hit.x, -hit.y) }
        p.tailAngle = 0; p.tailCurl = 0.6; p.tailWave = 0.14
        return p
    }
}

/// Mesafeye bağlı adım döngüsü. Yere basan pati gövdeyle aynı hızda geri gider, yani yerde kaymaz.
/// Yavaşken yan sıralı yürüyüş, hızlanınca çapraz tırıs, daha da hızlanınca dörtnala koşu.
struct Gait {
    var phase: CGFloat = 0
    var trot: CGFloat = 0
    var run: CGFloat = 0
    /// Yerdeki bir patinin gövdeye göre aldığı yol.
    var stride: CGFloat { lerp(lerp(15, 21, trot), 27, run) }
    /// Döngünün yerde geçen payı.
    var duty: CGFloat { lerp(lerp(0.62, 0.5, trot), 0.34, run) }

    mutating func advance(_ distance: CGFloat, trot t: CGFloat, run r: CGFloat) {
        trot = t
        run = r
        phase = (phase + distance * duty / stride).truncatingRemainder(dividingBy: 1)
        if phase < 0 { phase += 1 }
    }

    /// Koşarken omurga yay gibi açılıp kapanır: arka patiler iterken uzar, toplanırken kısalır.
    var spring: CGFloat { run * cos(2 * .pi * (phase - 0.42)) }
    /// Koşarken dört patinin de yerden kesildiği anlar (döngüde iki kez).
    var hop: CGFloat { run * (0.5 + 0.5 * cos(4 * .pi * (phase - 0.42))) }

    /// Bacak sırası: ön sol, ön sağ, arka sol, arka sağ. Dönüş: (ileri kayma, havada olma 0…1).
    func paw(_ leg: Int) -> (dx: CGFloat, lift: CGFloat) {
        let walkOffsets: [CGFloat] = [0.25, 0.75, 0, 0.5]   // yan sıralı yürüyüş
        let trotOffsets: [CGFloat] = [0, 0.5, 0.5, 0]       // çapraz tırıs
        let runOffsets: [CGFloat] = [0.5, 0.42, 0, -0.07]   // dörtnal: önce arka çift, sonra ön çift
        let off = lerp(lerp(walkOffsets[leg], trotOffsets[leg], trot), runOffsets[leg], run)
        let duty = self.duty
        var ph = (phase + off).truncatingRemainder(dividingBy: 1)
        if ph < 0 { ph += 1 }
        if ph < duty {
            return (stride * (0.5 - ph / duty), 0)
        }
        let t = (ph - duty) / (1 - duty)
        return (stride * (-0.5 + smoothstep(t)), sin(.pi * t))
    }
}

enum EyeStyle { case normal, happy, sleep }

/// Yüzün anlık durumu.
struct FaceState {
    var blink: CGFloat = 0
    var style: EyeStyle = .normal
    var pupil: CGFloat = 0.4            // 0 ince yarık, 1 kocaman
    var earTwitchL: CGFloat = 0
    var earTwitchR: CGFloat = 0
}

// MARK: - Çizime hazır kare

struct CatFrame {
    var length: CGFloat
    var bend: CGFloat
    var chest: CGFloat
    var hips: CGFloat
    var haunch: CGFloat
    var breath: CGFloat                 // göğüs genişliği çarpanı
    var head: CGPoint                   // baş merkezi
    var headAngle: CGFloat
    var headScale: CGFloat
    var joints: [CGPoint]               // bacak kökleri (gövdenin altında): ön sol, ön sağ, arka sol, arka sağ
    var paws: [CGPoint]
    var pawAngles: [CGFloat]
    var pawLift: [CGFloat]
    var tail: [CGPoint]
    var tailTop: Bool
    var earsBack: CGFloat
    var eyeOpen: CGFloat
    var face: FaceState
    var light: CGPoint                  // ışığın geldiği yön (yerel, birim vektör)
    var lift: CGFloat                   // yerden yükseklik
    /// Havadayken kameraya yaklaşır gibi büyür.
    var liftScale: CGFloat { 1 + lift * 0.0045 }
}

extension CatFrame {
    /// İki kare arasındaki en büyük görsel fark (kedi uzayında, yaklaşık punto).
    /// Fark gözle seçilemeyecek kadar küçükse ekrandaki kare olduğu gibi kalabilir.
    func visualDifference(_ o: CatFrame) -> CGFloat {
        guard tailTop == o.tailTop, face.style == o.face.style, tail.count == o.tail.count else { return .infinity }
        var d: CGFloat = 0
        func pt(_ a: CGPoint, _ b: CGPoint) { d = max(d, abs(a.x - b.x), abs(a.y - b.y)) }
        func sc(_ a: CGFloat, _ b: CGFloat, _ k: CGFloat) { d = max(d, abs(a - b) * k) }
        sc(length, o.length, 0.5); sc(bend, o.bend, 16); sc(chest, o.chest, 10); sc(hips, o.hips, 10)
        sc(haunch, o.haunch, 8); sc(breath, o.breath, 10)
        pt(head, o.head); sc(headAngle, o.headAngle, 10); sc(headScale, o.headScale, 10)
        for i in paws.indices { pt(paws[i], o.paws[i]); sc(pawLift[i], o.pawLift[i], 1) }
        for i in tail.indices { pt(tail[i], o.tail[i]) }
        sc(earsBack, o.earsBack, 4); sc(eyeOpen, o.eyeOpen, 2)
        sc(face.pupil, o.face.pupil, 1); sc(face.earTwitchL, o.face.earTwitchL, 3)
        sc(face.earTwitchR, o.face.earTwitchR, 3)
        pt(light * 10, o.light * 10)
        sc(lift, o.lift, 0.6)
        return d
    }
}

enum Rig {
    /// Sabit eğrilikli omurga üzerinde bir nokta. u = 0 omuz, u = 1 kalça; orta nokta orijinde.
    /// Dönüş: konum ve o noktadaki ileri yön açısı.
    static func spine(_ L: CGFloat, _ bend: CGFloat, _ u: CGFloat) -> (p: CGPoint, angle: CGFloat) {
        let th = bend * (0.5 - u)
        if abs(bend) < 1e-4 { return (CGPoint(L * (0.5 - u), 0), th) }
        return (CGPoint(L * sin(th) / bend, L * (1 - cos(th)) / bend), th)
    }

    /// Ekranda ışığın geldiği yön (sol üst).
    static let screenLight = CGPoint(-0.55, 0.835).normalized

    /// Kuyruğun salınım hızı (radyan/sn): sakin kuyruk yavaş, heyecanlı kuyruk hızlı sallanır. Hız değiştiği
    /// için geçen süreyle çarpılmaz, her karede biriktirilir; yoksa en küçük değişiklikte kuyruk zıplar.
    static func tailRate(_ wave: CGFloat) -> CGFloat { 1.2 + 14 * wave }

    /// `tailPhase`: kuyruk salınımının birikmiş açısı (bkz. `tailRate`).
    static func build(_ pose: Pose, gait: Gait, walk: CGFloat, tailPhase: CGFloat, face: FaceState,
                      heading: CGFloat, lift: CGFloat, breath: CGFloat) -> CatFrame {
        let L = pose.length + 4.5 * gait.spring * walk
        let flex = 0.07 * sin(2 * .pi * gait.phase) * walk          // yürürken omurga hafifçe kıvrılır
        let bend = pose.bend + flex
        let (shoulder, frontA) = spine(L, bend, 0)
        let (hip, backA) = spine(L, bend, 1)
        let nF = CGPoint.polar(frontA + .pi / 2), nB = CGPoint.polar(backA + .pi / 2)

        let joints = [shoulder + nF * 5.2, shoulder - nF * 5.2, hip + nB * 5.8, hip - nB * 5.8]
        let rest = [pose.pawFL, pose.pawFR, pose.pawHL, pose.pawHR]
        // patiler yaylanmayan omurgaya göre basar; gövde üstlerinde uzayıp kısalır
        let footF = spine(pose.length, bend, 0).p, footB = spine(pose.length, bend, 1).p
        var paws: [CGPoint] = [], angles: [CGFloat] = [], lifts: [CGFloat] = []
        for i in 0..<4 {
            let front = i < 2
            let base = front ? footF : footB
            let a = front ? frontA : backA
            let g = gait.paw(i)
            paws.append(base + rest[i].rotated(a) + CGPoint.polar(a, g.dx * walk))
            angles.append(a)
            lifts.append(g.lift * walk)
        }

        let neckBase = shoulder + CGPoint.polar(frontA, pose.neck * 0.42)
        let headAngle = frontA + pose.headTurn
        let head = neckBase + CGPoint.polar(headAngle, pose.neck * 0.58)

        // Kuyruk: sağrıdan çıkar, boyunca kıvrılır ve dalgalanır.
        let n = 11
        let seg = 36 * pose.tailLength / CGFloat(n - 1)
        let (rump, _) = spine(L, bend, 1.1)
        var dir = backA + .pi + pose.tailAngle
        var tail = [rump]
        // kıvrım `tailCurlStart`tan sonra yayılır
        let c0 = clamp(pose.tailCurlStart, 0, 0.9)
        let weights = (1..<n).map { i in clamp((CGFloat(i) / CGFloat(n - 1) - c0) / (1 - c0), 0, 1) + 0.0001 }
        let wsum = weights.reduce(0, +)
        for i in 1..<n {
            let k = CGFloat(i) / CGFloat(n - 1)
            let wave = pose.tailWave * sin(tailPhase - k * 3.2) * (0.4 + k)
            dir += pose.tailCurl * weights[i - 1] / wsum + wave * 0.5
            tail.append(tail[i - 1] + CGPoint.polar(dir, seg))
        }

        let open = clamp(1 - face.blink, 0, 1)
        return CatFrame(length: L, bend: bend, chest: pose.chest, hips: pose.hips, haunch: pose.haunch,
                        breath: breath, head: head, headAngle: headAngle, headScale: pose.headScale,
                        joints: joints, paws: paws, pawAngles: angles, pawLift: lifts,
                        tail: tail, tailTop: pose.tailTop > 0.5, earsBack: pose.earsBack,
                        eyeOpen: pose.eyes * open, face: face, light: screenLight.rotated(-heading), lift: lift + 3.5 * gait.hop * walk)
    }
}
