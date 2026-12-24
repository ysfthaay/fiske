import AppKit
import CGesture
import IOKit.pwr_mgt

/// İmlecin tutulduğu nokta. Yalnızca ana iş parçacığında okunur ve yazılır.
private var cursorPin: CGPoint?

/// İmleç tutulurken hareket olaylarını yutar ve imleci yerine koyar.
private func dropMouseMove(
    _ proxy: CGEventTapProxy, _ type: CGEventType, _ event: CGEvent, _ info: UnsafeMutableRawPointer?
) -> Unmanaged<CGEvent>? {
    guard type == .mouseMoved, let point = cursorPin else { return Unmanaged.passUnretained(event) }
    CGWarpMouseCursorPosition(point)
    return nil
}

/// Trackpad kenarları: sağ parlaklık, sol ses, üst video sarma.
@MainActor
final class EdgeControls {
    private var pinned: CGPoint?
    private var active = false
    private var tap: CFMachPort?

    /// Parmak kenara değdi: imleci olduğu yerde tut.
    func touch() {
        end()
        // Fareyle sürüklerken kenara değmek ayar değiştirmesin.
        guard NSEvent.pressedMouseButtons == 0, let point = CGEvent(source: nil)?.location else { return }
        pinned = point
        cursorPin = point
        setTap(enabled: true)
    }

    /// Tıklama başlarsa imleci bırakır, yoksa kaymışsa yerine koyar.
    func hold() {
        guard let point = pinned else { return }
        guard NSEvent.pressedMouseButtons == 0 else { return end() }
        if let now = CGEvent(source: nil)?.location, hypot(now.x - point.x, now.y - point.y) > 0.5 {
            CGWarpMouseCursorPosition(point)
        }
    }

    /// Hareket başlayamıyorsa nedenini döner, başladıysa nil.
    func begin(_ edge: gr_edge, windows: WindowMover) -> String? {
        guard pinned != nil else { return "tıklama basılı" }
        if edge == GR_EDGE_TOP {
            guard Self.isVideoPlaying() else {
                end()
                return "oynayan video yok"
            }
            windows.focusWindowUnderCursor()   // ok tuşları videonun penceresine gitsin
        }
        active = true
        return nil
    }

    func step(_ edge: gr_edge, _ steps: Int) {
        guard active else { return }
        for _ in 0..<abs(steps) {
            switch edge {
            case GR_EDGE_RIGHT: pressMediaKey(steps > 0 ? 2 : 3)   // NX_KEYTYPE_BRIGHTNESS_UP / DOWN
            case GR_EDGE_LEFT:  pressMediaKey(steps > 0 ? 0 : 1)   // NX_KEYTYPE_SOUND_UP / DOWN
            case GR_EDGE_TOP:   pressArrow(right: steps > 0)
            default: break
            }
        }
    }

    /// İmleci serbest bırakır. Birden çok kez çağrılması sorun değil.
    func end() {
        guard let point = pinned else { return }
        if active { CGWarpMouseCursorPosition(point) }
        active = false
        pinned = nil
        cursorPin = nil
        setTap(enabled: false)
        // Warp sonrasında macOS fareyi 0,25 sn bekletir; bu çağrı beklemeyi kaldırır.
        CGAssociateMouseAndMouseCursorPosition(1)
    }

    /// İmleç hareketlerini uygulamalara ulaşmadan yakalayan olay süzgeci.
    private func setTap(enabled: Bool) {
        if tap == nil, enabled {
            tap = CGEvent.tapCreate(
                tap: .cghidEventTap, place: .headInsertEventTap, options: .defaultTap,
                eventsOfInterest: CGEventMask(1) << CGEventType.mouseMoved.rawValue,
                callback: dropMouseMove, userInfo: nil)
            if let tap, let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0) {
                CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
            }
        }
        if let tap { CGEvent.tapEnable(tap: tap, enable: enabled) }
    }

    /// Klavyedeki parlaklık / ses tuşunun aynısı; macOS'in kendi göstergesi de çıkar.
    private func pressMediaKey(_ key: Int) {
        for state in [0xA, 0xB] {   // basıldı, bırakıldı
            NSEvent.otherEvent(
                with: .systemDefined, location: .zero,
                modifierFlags: NSEvent.ModifierFlags(rawValue: UInt(state << 8)),
                timestamp: 0, windowNumber: 0, context: nil, subtype: 8,
                data1: (key << 16) | (state << 8), data2: -1
            )?.cgEvent?.post(tap: .cghidEventTap)
        }
    }

    private func pressArrow(right: Bool) {
        let source = CGEventSource(stateID: .hidSystemState)
        for down in [true, false] {
            CGEvent(keyboardEventSource: source, virtualKey: right ? 124 : 123, keyDown: down)?
                .post(tap: .cghidEventTap)
        }
    }

    /// Video oynatan uygulamalar ekranın uyumasını engeller; bunu arıyoruz.
    private static func isVideoPlaying() -> Bool {
        var result: Unmanaged<CFDictionary>?
        guard IOPMCopyAssertionsByProcess(&result) == kIOReturnSuccess,
              let all = result?.takeRetainedValue() as? [NSNumber: [[String: Any]]] else { return false }
        let types = ["PreventUserIdleDisplaySleep", "NoDisplaySleepAssertion"]
        return all.values.joined().contains { assertion in
            types.contains(assertion["AssertType"] as? String ?? "")
                && (assertion["AssertLevel"] as? Int ?? 0) != 0
        }
    }
}
