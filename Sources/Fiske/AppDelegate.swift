import AppKit
import ApplicationServices
import CGesture
import ServiceManagement

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    static let shared = AppDelegate()

    private let trackpad = Trackpad()
    private let windows = WindowMover()
    private let screenshot = AreaScreenshot()
    private let edges = EdgeControls()

    private var statusItem: NSStatusItem?
    private let lastItem = NSMenuItem(title: "Henüz hareket yok", action: nil, keyEquivalent: "")
    private let enabledItem = NSMenuItem(title: "Hareketler açık", action: #selector(toggleEnabled), keyEquivalent: "")
    private let fillItem = NSMenuItem(title: "Tap: tam ekran yerine ekranı doldur", action: #selector(toggleFill), keyEquivalent: "")
    private let edgeItem = NSMenuItem(title: "Kenarlar: ses, parlaklık, video", action: #selector(toggleEdges), keyEquivalent: "")
    private let loginItem = NSMenuItem(title: "Mac açılınca başlat", action: #selector(toggleLogin), keyEquivalent: "")
    private let swipeMenu = NSMenu()
    private let holdMenu = NSMenu()
    private var enabled = true

    // Menüdeki seçenekler; ortadaki (1) başlangıç değeri.
    private let swipeOptions: [(String, Float)] = [("Düşük", 0.18), ("Normal", 0.12), ("Yüksek", 0.08)]
    private let holdOptions: [(String, Float)] = [("Kısa (0,18 sn)", 0.18), ("Normal (0,25 sn)", 0.25), ("Uzun (0,40 sn)", 0.40)]
    private var fillInsteadOfFullScreen: Bool {
        get { UserDefaults.standard.bool(forKey: "fill") }
        set { UserDefaults.standard.set(newValue, forKey: "fill") }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        UserDefaults.standard.register(defaults: ["swipe": 1, "hold": 1, "fill": true, "edges": true])
        buildMenu()
        applySettings()
        // Pencere taşımak ve tuş göndermek için Erişilebilirlik izni ister.
        _ = AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
        startTrackpad()

        // Uyku sonrasında trackpad veri göndermeyi bırakabiliyor; yeniden bağlan.
        NSWorkspace.shared.notificationCenter.addObserver(
            self, selector: #selector(didWake), name: NSWorkspace.didWakeNotification, object: nil)
    }

    private func startTrackpad() {
        let ok = trackpad.start { event in
            MainActor.assumeIsolated { AppDelegate.shared.handle(event) }
        }
        if !ok { lastItem.title = "Trackpad okunamadı" }
    }

    @objc private func didWake() {
        screenshot.cancel()
        edges.end()
        trackpad.stop()
        startTrackpad()
    }

    // MARK: - Hareket → eylem. Eşlemeyi değiştirmek için burayı düzenle.

    private func handle(_ event: gr_event) {
        guard enabled else { return }
        switch event.type {
        case GR_SWIPE3_LEFT:  report("3 parmak sola", windows.snap(.left))
        case GR_SWIPE3_RIGHT: report("3 parmak sağa", windows.snap(.right))
        case GR_SWIPE3_UP:
            report("3 parmak yukarı", windows.restoreLast(), otherwise: "küçültülmüş pencere yok")
        case GR_SWIPE3_DOWN:  report("3 parmak aşağı", windows.minimize())
        case GR_TAP3:
            report("3 parmak tap", fillInsteadOfFullScreen ? windows.toggleFill() : windows.toggleFullScreen())
        case GR_SHOT_BEGIN:
            screenshot.begin()
            screenshot.move(dx: CGFloat(event.dx), dy: CGFloat(event.dy))
        case GR_SHOT_MOVE:
            screenshot.move(dx: CGFloat(event.dx), dy: CGFloat(event.dy))
        case GR_SHOT_END:
            screenshot.end { AppDelegate.shared.lastItem.title = $0 }
        case GR_SHOT_CANCEL:
            screenshot.cancel()
        case GR_EDGE_TOUCH:
            if UserDefaults.standard.bool(forKey: "edges") { edges.touch() }
        case GR_EDGE_HOLD:
            edges.hold()
        case GR_EDGE_BEGIN:
            guard UserDefaults.standard.bool(forKey: "edges") else { return }
            let name = event.edge == GR_EDGE_LEFT ? "Ses" : event.edge == GR_EDGE_RIGHT ? "Parlaklık" : "Video"
            let problem = AXIsProcessTrusted() ? edges.begin(event.edge, windows: windows) : "Erişilebilirlik izni yok"
            lastItem.title = "Son: \(name)" + (problem.map { " (\($0))" } ?? "")
        case GR_EDGE_STEP:
            edges.hold()
            edges.step(event.edge, Int(event.steps))
        case GR_EDGE_END:
            edges.end()
        default: break
        }
    }

    private func report(_ name: String, _ success: Bool,
                        otherwise: String = "imlecin altında taşınabilir pencere yok") {
        let reason = AXIsProcessTrusted() ? otherwise : "Erişilebilirlik izni yok"
        lastItem.title = "Son: \(name)" + (success ? "" : " (\(reason))")
    }

    // MARK: - Menü

    private func buildMenu() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.image = NSImage(systemSymbolName: "hand.draw", accessibilityDescription: "Fiske")
        let menu = NSMenu()
        menu.autoenablesItems = false
        lastItem.isEnabled = false
        enabledItem.state = .on
        fillItem.state = fillInsteadOfFullScreen ? .on : .off
        let folderItem = NSMenuItem(title: "Ekran görüntülerini göster", action: #selector(openFolder), keyEquivalent: "")
        let swipeItem = submenu("Kaydırma hassasiyeti", swipeMenu, swipeOptions, #selector(chooseSwipe(_:)))
        let holdItem = submenu("Ekran görüntüsü için bekletme", holdMenu, holdOptions, #selector(chooseHold(_:)))
        for entry in [enabledItem, edgeItem, fillItem, folderItem, loginItem] { entry.target = self }
        menu.addItem(lastItem)
        menu.addItem(.separator())
        menu.addItem(enabledItem)
        menu.addItem(edgeItem)
        menu.addItem(fillItem)
        menu.addItem(swipeItem)
        menu.addItem(holdItem)
        menu.addItem(.separator())
        menu.addItem(folderItem)
        menu.addItem(loginItem)
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: "Çık", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
        item.menu = menu
        statusItem = item
    }

    private func submenu(_ title: String, _ menu: NSMenu, _ options: [(String, Float)], _ action: Selector) -> NSMenuItem {
        for (index, option) in options.enumerated() {
            let entry = NSMenuItem(title: option.0, action: action, keyEquivalent: "")
            entry.tag = index
            entry.target = self
            menu.addItem(entry)
        }
        let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        item.submenu = menu
        return item
    }

    private func applySettings() {
        let swipe = min(max(UserDefaults.standard.integer(forKey: "swipe"), 0), swipeOptions.count - 1)
        let hold = min(max(UserDefaults.standard.integer(forKey: "hold"), 0), holdOptions.count - 1)
        gr_set_swipe_distance(swipeOptions[swipe].1)
        gr_set_hold_time(holdOptions[hold].1)
        for entry in swipeMenu.items { entry.state = entry.tag == swipe ? .on : .off }
        for entry in holdMenu.items { entry.state = entry.tag == hold ? .on : .off }
        edgeItem.state = UserDefaults.standard.bool(forKey: "edges") ? .on : .off
        loginItem.state = SMAppService.mainApp.status == .enabled ? .on : .off
    }

    @objc private func chooseSwipe(_ sender: NSMenuItem) {
        UserDefaults.standard.set(sender.tag, forKey: "swipe")
        applySettings()
    }

    @objc private func chooseHold(_ sender: NSMenuItem) {
        UserDefaults.standard.set(sender.tag, forKey: "hold")
        applySettings()
    }

    @objc private func toggleEdges() {
        UserDefaults.standard.set(!UserDefaults.standard.bool(forKey: "edges"), forKey: "edges")
        edges.end()
        applySettings()
    }

    @objc private func toggleLogin() {
        let service = SMAppService.mainApp
        do {
            if service.status == .enabled { try service.unregister() } else { try service.register() }
        } catch {
            lastItem.title = "Otomatik başlatma ayarlanamadı: \(error.localizedDescription)"
        }
        // macOS onay istiyorsa ilgili ayar sayfasını aç.
        if service.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
        applySettings()
    }

    @objc private func toggleEnabled() {
        enabled.toggle()
        enabledItem.state = enabled ? .on : .off
        if !enabled {
            screenshot.cancel()
            edges.end()
        }
    }

    @objc private func toggleFill() {
        fillInsteadOfFullScreen.toggle()
        fillItem.state = fillInsteadOfFullScreen ? .on : .off
    }

    @objc private func openFolder() {
        try? FileManager.default.createDirectory(at: AreaScreenshot.folder, withIntermediateDirectories: true)
        NSWorkspace.shared.open(AreaScreenshot.folder)
    }
}
