import CGesture
import Foundation

// MultitouchSupport özel (private) bir framework: çalışma anında yükleniyor.
private typealias ContactCallback = @convention(c) (
    UnsafeMutableRawPointer?, UnsafeMutableRawPointer?, Int32, Double, Int32
) -> Int32
private typealias CreateDefault = @convention(c) () -> UnsafeMutableRawPointer?
private typealias Register = @convention(c) (UnsafeMutableRawPointer, ContactCallback) -> Void
private typealias Start = @convention(c) (UnsafeMutableRawPointer, Int32) -> Int32
private typealias Stop = @convention(c) (UnsafeMutableRawPointer) -> Int32

private var recognizer = gr_state()
private var handler: (gr_event) -> Void = { _ in }

// Trackpad'in kendi iş parçacığında, saniyede ~100 kez çağrılır.
private func onContactFrame(
    _ device: UnsafeMutableRawPointer?, _ touches: UnsafeMutableRawPointer?,
    _ count: Int32, _ timestamp: Double, _ frame: Int32
) -> Int32 {
    let event = gr_feed(&recognizer, touches?.assumingMemoryBound(to: MTTouch.self),
                        touches == nil ? 0 : count, timestamp)
    if event.type != GR_NONE {
        DispatchQueue.main.async { handler(event) }
    }
    return 0
}

/// Trackpad'deki ham parmak verisini okur, tanınan hareketleri ana iş parçacığına iletir.
final class Trackpad {
    private let library = dlopen(
        "/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport", RTLD_NOW)
    private var device: UnsafeMutableRawPointer?

    private func symbol<T>(_ name: String, as type: T.Type) -> T? {
        guard let library, let address = dlsym(library, name) else { return nil }
        return unsafeBitCast(address, to: type)
    }

    /// Trackpad bulunamazsa veya framework değişmişse false döner.
    func start(_ onEvent: @escaping (gr_event) -> Void) -> Bool {
        guard let create = symbol("MTDeviceCreateDefault", as: CreateDefault.self),
              let register = symbol("MTRegisterContactFrameCallback", as: Register.self),
              let start = symbol("MTDeviceStart", as: Start.self),
              let device = create()
        else { return false }
        handler = onEvent
        gr_reset(&recognizer)
        self.device = device
        register(device, onContactFrame)
        return start(device, 0) == 0
    }

    func stop() {
        guard let device, let stop = symbol("MTDeviceStop", as: Stop.self) else { return }
        _ = stop(device)
        self.device = nil
    }
}
