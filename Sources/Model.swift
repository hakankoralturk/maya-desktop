import AppKit
import ServiceManagement

/// Menü panelinin gösterdiği durum ve ayarlar. Kalıcı olanlar UserDefaults'ta tutulur.
@MainActor
final class MayaModel: ObservableObject {
    private let d = UserDefaults.standard

    @Published var needs = Needs()
    @Published var status = "Keyfi yerinde"
    @Published var sleeping = false
    @Published var foodLevel: Double = 0
    @Published var waterLevel: Double = 0
    @Published var avatar: NSImage?

    @Published var hidden: Bool { didSet { changed() } }
    @Published var size: Double { didSet { d.set(size, forKey: "size"); changed() } }
    @Published var followMouse: Bool { didSet { d.set(followMouse, forKey: "follow") } }
    @Published var showBowls: Bool { didSet { d.set(showBowls, forKey: "bowls"); changed() } }
    @Published var launchAtLogin: Bool {
        didSet {
            guard launchAtLogin != oldValue, !syncingLogin else { return }
            do {
                if launchAtLogin { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            } catch {
                syncingLogin = true
                launchAtLogin = SMAppService.mainApp.status == .enabled
                syncingLogin = false
            }
        }
    }
    private var syncingLogin = false

    /// Görünümü etkileyen bir ayar değişince.
    var onSettingsChanged: (() -> Void)?

    var feed: () -> Void = {}
    var giveWater: () -> Void = {}
    var pet: () -> Void = {}
    var call: () -> Void = {}
    var play: () -> Void = {}
    var toggleSleep: () -> Void = {}
    var quit: () -> Void = {}

    init() {
        d.register(defaults: ["size": 1.0, "follow": true, "bowls": true])
        hidden = false          // uygulamayı açan Maya'yı görmek ister: gizlilik yalnızca açık kaldığı sürece
        size = clamp(d.double(forKey: "size"), 0.6, 1.6)
        followMouse = d.bool(forKey: "follow")
        showBowls = d.bool(forKey: "bowls")
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }

    private func changed() { onSettingsChanged?() }

    // MARK: Kalıcı durum

    struct Saved: Codable {
        var needs: Needs
        var savedAt: Date
        var catX: Double, catY: Double
        var food: Double, water: Double
        var foodX: Double?, foodY: Double?
        var waterX: Double?, waterY: Double?
    }

    func loadSaved() -> Saved? {
        guard let data = d.data(forKey: "state") else { return nil }
        return try? JSONDecoder().decode(Saved.self, from: data)
    }

    func save(_ s: Saved) {
        if let data = try? JSONEncoder().encode(s) { d.set(data, forKey: "state") }
    }
}
