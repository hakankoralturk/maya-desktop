import AppKit

/// İmleç masaüstünde mi, yoksa bir uygulama penceresinin üstünde mi?
/// Pencerelerin yalnızca konum ve katman bilgisine bakılır; ekran kaydı izni gerekmez.
enum DesktopProbe {
    static func cursorOnDesktop(_ cursor: CGPoint) -> Bool {
        guard let screen = NSScreen.screens.first(where: { $0.frame.contains(cursor) }) else { return false }
        // menü çubuğu ve Dock bölgesi masaüstü sayılmaz
        guard screen.visibleFrame.insetBy(dx: 1, dy: 1).contains(cursor) else { return false }
        guard let mainHeight = NSScreen.screens.first?.frame.maxY,
              let info = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
                as? [[String: Any]] else { return true }
        let p = CGPoint(x: cursor.x, y: mainHeight - cursor.y)
        let me = ProcessInfo.processInfo.processIdentifier
        for w in info {
            let layer = w[kCGWindowLayer as String] as? Int ?? 0
            if layer < 0 || layer >= 24 { continue }
            if (w[kCGWindowOwnerPID as String] as? Int32) == me { continue }
            if (w[kCGWindowAlpha as String] as? Double ?? 1) < 0.05 { continue }
            guard let dict = w[kCGWindowBounds as String] as? NSDictionary,
                  let r = CGRect(dictionaryRepresentation: dict) else { continue }
            if r.width < 4 || r.height < 4 { continue }
            // Dock'un tüm ekranı kaplayan görünmez pencereleri
            if (w[kCGWindowOwnerName as String] as? String) == "Dock", r.width >= screen.frame.width - 1 { continue }
            if r.contains(p) { return false }
        }
        return true
    }
}
