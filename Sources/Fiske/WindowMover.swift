import AppKit
import ApplicationServices

/// İmlecin altındaki pencereyi Accessibility API ile taşır. Pencerenin seçili olması gerekmez.
@MainActor
final class WindowMover {
    enum Side { case left, right }

    /// Doldurulan pencerelerin eski boyutları.
    private var beforeFill: [(window: AXUIElement, frame: CGRect)] = []

    /// Fiske ile küçültülen pencereler, en yenisi sonda.
    private var minimized: [AXUIElement] = []

    func snap(_ side: Side) -> Bool {
        guard let window = windowUnderCursor(), !isFullScreen(window),
              let area = screenArea(for: window) else { return false }
        var target = area
        target.size.width = (area.width / 2).rounded(.down)
        if side == .right { target.origin.x = area.maxX - target.width }
        bringToFront(window)
        setFrame(window, target)

        // Bazı uygulamalar yarım ekrana sığmaz; o zaman sağ kenara yasla.
        if side == .right, let actual = frame(window), actual.maxX > area.maxX + 1 {
            setPosition(window, CGPoint(x: max(area.minX, area.maxX - actual.width), y: area.minY))
        }
        return true
    }

    /// macOS'in kendi tam ekranı (yeşil düğme). Tekrar çağrılınca çıkar.
    func toggleFullScreen() -> Bool {
        guard let window = windowUnderCursor() else { return false }
        bringToFront(window)
        let value: CFBoolean = isFullScreen(window) ? kCFBooleanFalse : kCFBooleanTrue
        return AXUIElementSetAttributeValue(window, "AXFullScreen" as CFString, value) == .success
    }

    /// Masaüstünden ayrılmadan ekranı doldurur. Tekrar çağrılınca eski boyuta döner.
    func toggleFill() -> Bool {
        guard let window = windowUnderCursor(), !isFullScreen(window),
              let area = screenArea(for: window), let current = frame(window) else { return false }
        bringToFront(window)
        let saved = beforeFill.first { CFEqual($0.window, window) }
        beforeFill.removeAll { CFEqual($0.window, window) }
        if let saved, abs(current.width - area.width) < 20, abs(current.height - area.height) < 20 {
            setFrame(window, saved.frame)
        } else {
            beforeFill.append((window, current))
            if beforeFill.count > 50 { beforeFill.removeFirst() }   // kapanan pencereler birikmesin
            setFrame(window, area)
        }
        return true
    }

    /// Cmd+M gibi pencereyi Dock'a küçültür.
    func minimize() -> Bool {
        guard let window = windowUnderCursor(), !isFullScreen(window) else { return false }
        guard AXUIElementSetAttributeValue(window, "AXMinimized" as CFString, kCFBooleanTrue) == .success
        else { return false }
        minimized.removeAll { CFEqual($0, window) }
        minimized.append(window)
        return true
    }

    /// En son küçültülen pencereyi geri açar; tekrarlandıkça öncekilere geçer.
    func restoreLast() -> Bool {
        // Bu arada Dock'tan açılmış ya da kapatılmış pencereler atlanır.
        while let window = minimized.popLast() {
            if isMinimized(window) { return restore(window) }
        }
        // Cmd+M veya sarı düğmeyle küçültülenlerin sırası bilinmiyor: önce öndeki uygulamaya bak.
        let front = NSWorkspace.shared.frontmostApplication
        let others = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular && $0 != front }
        for app in [front].compactMap({ $0 }) + others {
            let element = AXUIElementCreateApplication(app.processIdentifier)
            AXUIElementSetMessagingTimeout(element, 0.3)
            let windows = attribute(element, "AXWindows") as? [AXUIElement] ?? []
            if let window = windows.first(where: { isMinimized($0) }) { return restore(window) }
        }
        return false
    }

    private func isMinimized(_ window: AXUIElement) -> Bool {
        (attribute(window, "AXMinimized") as? Bool) ?? false
    }

    private func restore(_ window: AXUIElement) -> Bool {
        guard AXUIElementSetAttributeValue(window, "AXMinimized" as CFString, kCFBooleanFalse) == .success
        else { return false }
        bringToFront(window)
        return true
    }

    func focusWindowUnderCursor() {
        if let window = windowUnderCursor() { bringToFront(window) }
    }

    // MARK: - Accessibility yardımcıları

    private func attribute(_ element: AXUIElement, _ name: String) -> CFTypeRef? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success ? value : nil
    }

    private func element(_ parent: AXUIElement, _ name: String) -> AXUIElement? {
        guard let value = attribute(parent, name), CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return (value as! AXUIElement)
    }

    private func windowUnderCursor() -> AXUIElement? {
        // CGEvent konumu Accessibility gibi sol üstten başlar, çevirmek gerekmez.
        guard let point = CGEvent(source: nil)?.location else { return nil }
        return hitTest(point) ?? topWindow(at: point)
    }

    /// Noktadaki düğme, metin vb. öğeyi bulur, oradan penceresine çıkar.
    private func hitTest(_ point: CGPoint) -> AXUIElement? {
        let system = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(system, 1)
        var hit: AXUIElement?
        guard AXUIElementCopyElementAtPosition(system, Float(point.x), Float(point.y), &hit) == .success
        else { return nil }
        var current = hit
        for _ in 0..<40 {
            guard let item = current else { return nil }
            if attribute(item, "AXRole") as? String == "AXWindow" { return item }
            if let window = element(item, "AXWindow"),
               attribute(window, "AXRole") as? String == "AXWindow" { return window }
            current = element(item, "AXParent")
        }
        return nil
    }

    /// Öğe bildirmeyen uygulamalar için: ekrandaki sıralamadan en üstteki pencereyi bulur.
    private func topWindow(at point: CGPoint) -> AXUIElement? {
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        let list = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] ?? []
        for info in list {   // önden arkaya sıralı
            guard info[kCGWindowLayer as String] as? Int == 0,
                  (info[kCGWindowAlpha as String] as? Double ?? 1) > 0,
                  let box = info[kCGWindowBounds as String] as? [String: Any],
                  let bounds = CGRect(dictionaryRepresentation: box as CFDictionary), bounds.contains(point),
                  let pid = info[kCGWindowOwnerPID as String] as? Int else { continue }
            let app = AXUIElementCreateApplication(pid_t(pid))
            AXUIElementSetMessagingTimeout(app, 1)
            let windows = attribute(app, "AXWindows") as? [AXUIElement] ?? []
            return windows.first { window in
                guard let f = frame(window) else { return false }
                return abs(f.minX - bounds.minX) < 3 && abs(f.minY - bounds.minY) < 3
                    && abs(f.width - bounds.width) < 3 && abs(f.height - bounds.height) < 3
            }
        }
        return nil
    }

    /// Arkadaki bir pencere taşınınca öne gelsin ve seçili olsun.
    private func bringToFront(_ window: AXUIElement) {
        AXUIElementPerformAction(window, "AXRaise" as CFString)
        AXUIElementSetAttributeValue(window, "AXMain" as CFString, kCFBooleanTrue)
        var pid: pid_t = 0
        guard AXUIElementGetPid(window, &pid) == .success else { return }
        AXUIElementSetAttributeValue(AXUIElementCreateApplication(pid), "AXFrontmost" as CFString, kCFBooleanTrue)
    }

    private func isFullScreen(_ window: AXUIElement) -> Bool {
        (attribute(window, "AXFullScreen") as? Bool) ?? false
    }

    private func frame(_ window: AXUIElement) -> CGRect? {
        guard let p = attribute(window, "AXPosition"), CFGetTypeID(p) == AXValueGetTypeID(),
              let s = attribute(window, "AXSize"), CFGetTypeID(s) == AXValueGetTypeID() else { return nil }
        var origin = CGPoint.zero
        var size = CGSize.zero
        AXValueGetValue(p as! AXValue, .cgPoint, &origin)
        AXValueGetValue(s as! AXValue, .cgSize, &size)
        return CGRect(origin: origin, size: size)
    }

    private func setPosition(_ window: AXUIElement, _ point: CGPoint) {
        var point = point
        if let value = AXValueCreate(.cgPoint, &point) {
            AXUIElementSetAttributeValue(window, "AXPosition" as CFString, value)
        }
    }

    private func setSize(_ window: AXUIElement, _ size: CGSize) {
        var size = size
        if let value = AXValueCreate(.cgSize, &size) {
            AXUIElementSetAttributeValue(window, "AXSize" as CFString, value)
        }
    }

    // Boyut iki kez veriliyor: ilki eski konumda ekran kenarına takılabilir.
    private func setFrame(_ window: AXUIElement, _ rect: CGRect) {
        setSize(window, rect.size)
        setPosition(window, rect.origin)
        setSize(window, rect.size)
    }

    /// Pencerenin bulunduğu ekranın menü çubuğu ve Dock dışındaki alanı.
    /// Accessibility'de y aşağı doğru artar, AppKit'te yukarı; burada çevriliyor.
    private func screenArea(for window: AXUIElement) -> CGRect? {
        guard let window = frame(window), let primary = NSScreen.screens.first else { return nil }
        func flip(_ r: CGRect) -> CGRect {
            CGRect(x: r.minX, y: primary.frame.maxY - r.maxY, width: r.width, height: r.height)
        }
        func overlap(_ screen: NSScreen) -> CGFloat {
            let common = flip(screen.frame).intersection(window)
            return common.isNull ? 0 : common.width * common.height
        }
        return NSScreen.screens.max { overlap($0) < overlap($1) }.map { flip($0.visibleFrame) }
    }
}
