import AppKit

let args = CommandLine.arguments
func arg(_ flag: String) -> String? {
    guard let i = args.firstIndex(of: flag), i + 1 < args.count else { return nil }
    return args[i + 1]
}

MainActor.assumeIsolated {
    // Geliştirme için: çizimleri ekrana bir şey açmadan PNG'ye döker.
    if let p = arg("--render-poses") { Preview.renderPoses(p); exit(0) }
    if let p = arg("--render-closeup") { Preview.renderCloseup(p); exit(0) }
    if let p = arg("--render-walk") { Preview.renderWalk(p, trot: 0); exit(0) }
    if let p = arg("--render-trot") { Preview.renderWalk(p, trot: 1); exit(0) }
    if let p = arg("--render-run") { Preview.renderRun(p); exit(0) }
    if let p = arg("--render-icon") { Preview.renderIcon(p); exit(0) }
    if let p = arg("--render-scene") { Preview.renderScene(p); exit(0) }

    let app = NSApplication.shared
    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    app.run()
}
