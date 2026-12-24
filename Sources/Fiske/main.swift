import AppKit

MainActor.assumeIsolated {
    let app = NSApplication.shared
    app.setActivationPolicy(.accessory)   // Dock'ta görünmez, yalnızca menü çubuğunda
    app.delegate = AppDelegate.shared
    app.run()
}
