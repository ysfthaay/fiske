import AppKit
import ScreenCaptureKit

/// Ekranı karartıp seçilen alanı açık gösteren katman.
private final class SelectionView: NSView {
    var selection = CGRect.zero { didSet { needsDisplay = true } }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.black.withAlphaComponent(0.3).setFill()
        bounds.fill()
        guard selection.width > 0, selection.height > 0 else { return }
        NSColor.clear.setFill()
        selection.fill(using: .copy)
        NSColor.white.setStroke()
        let border = NSBezierPath(rect: selection.insetBy(dx: -0.5, dy: -0.5))
        border.lineWidth = 1
        border.stroke()
    }
}

/// 3 parmağı bekletip kaydırarak alan seçimi. Bir köşe imlecin olduğu yerde sabit kalır,
/// karşı köşe parmakların kaymasını izler.
@MainActor
final class AreaScreenshot {
    /// Trackpad'in tamamını geçmek ekranın kaç katına denk gelsin.
    private let gain: CGFloat = 1.8
    private let minimumSide: CGFloat = 10

    private var window: NSWindow?
    private var view: SelectionView?
    private var screen: NSScreen?
    private var anchor = CGPoint.zero   // ekranın sol alt köşesine göre

    func begin() {
        cancel()
        if !CGPreflightScreenCaptureAccess() {
            CGRequestScreenCaptureAccess()
            return
        }
        let mouse = NSEvent.mouseLocation
        guard let screen = NSScreen.screens.first(where: { NSMouseInRect(mouse, $0.frame, false) })
                ?? NSScreen.main else { return }
        self.screen = screen
        anchor = CGPoint(x: mouse.x - screen.frame.minX, y: mouse.y - screen.frame.minY)

        let window = NSWindow(contentRect: screen.frame, styleMask: .borderless,
                              backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.isOpaque = false
        window.backgroundColor = .clear
        window.ignoresMouseEvents = true
        window.level = .screenSaver
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        let view = SelectionView(frame: CGRect(origin: .zero, size: screen.frame.size))
        window.contentView = view
        window.setFrame(screen.frame, display: true)
        window.orderFrontRegardless()
        self.window = window
        self.view = view
    }

    func move(dx: CGFloat, dy: CGFloat) {
        guard let view else { return }
        let size = view.bounds.size
        let corner = CGPoint(x: min(max(anchor.x + dx * gain * size.width, 0), size.width),
                             y: min(max(anchor.y + dy * gain * size.height, 0), size.height))
        view.selection = CGRect(x: min(anchor.x, corner.x), y: min(anchor.y, corner.y),
                                width: abs(corner.x - anchor.x), height: abs(corner.y - anchor.y)).integral
    }

    func cancel() {
        window?.orderOut(nil)
        window = nil
        view = nil
    }

    /// Seçimi kapatır ve görüntüyü alır. Çok küçük seçim vazgeçmek sayılır.
    func end(completion: @escaping @MainActor (String) -> Void) {
        guard let view, let screen else { return }
        let selection = view.selection
        cancel()
        guard selection.width >= minimumSide, selection.height >= minimumSide else {
            completion("Seçimden vazgeçildi")
            return
        }
        // ScreenCaptureKit'te y ekranın üstünden başlar.
        let source = CGRect(x: selection.minX, y: screen.frame.height - selection.maxY,
                            width: selection.width, height: selection.height)
        Task { @MainActor in
            do {
                let image = try await self.capture(source, on: screen)
                try self.deliver(image)
                completion("Ekran görüntüsü panoda")
            } catch {
                completion("Görüntü alınamadı: \(error.localizedDescription)")
            }
        }
    }

    private func capture(_ rect: CGRect, on screen: NSScreen) async throws -> CGImage {
        let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
        let key = NSDeviceDescriptionKey("NSScreenNumber")
        let id = (screen.deviceDescription[key] as? NSNumber)?.uint32Value
        guard let display = content.displays.first(where: { $0.displayID == id }) else {
            throw CocoaError(.featureUnsupported)
        }
        // Karartma katmanı görüntüye girmesin diye kendi pencerelerimiz hariç.
        let own = content.applications.filter { $0.processID == ProcessInfo.processInfo.processIdentifier }
        let filter = SCContentFilter(display: display, excludingApplications: own, exceptingWindows: [])
        let config = SCStreamConfiguration()
        config.sourceRect = rect
        config.width = Int(rect.width * screen.backingScaleFactor)
        config.height = Int(rect.height * screen.backingScaleFactor)
        config.showsCursor = false
        return try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
    }

    /// Panoya kopyalar ve Resimler/Fiske klasörüne PNG olarak kaydeder.
    private func deliver(_ image: CGImage) throws {
        guard let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else {
            throw CocoaError(.fileWriteUnknown)
        }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setData(png, forType: .png)

        let folder = Self.folder
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let format = DateFormatter()
        format.locale = Locale(identifier: "en_US_POSIX")
        format.dateFormat = "yyyy-MM-dd HH.mm.ss.SSS"
        try png.write(to: folder.appendingPathComponent("Ekran \(format.string(from: Date())).png"))
    }

    static var folder: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Pictures/Fiske")
    }
}
