import Foundation

public final class DarwinNotificationBridge {
    private final class ObserverBox {
        let name: String
        let callback: () -> Void

        init(name: String, callback: @escaping () -> Void) {
            self.name = name
            self.callback = callback
        }
    }

    private var boxes: [ObserverBox] = []
    private let lock = NSLock()

    public init() {}

    deinit {
        removeAllObservers()
    }

    public static func post(_ name: String) {
        let center = CFNotificationCenterGetDarwinNotifyCenter()
        CFNotificationCenterPostNotification(
            center,
            CFNotificationName(name as CFString),
            nil,
            nil,
            true
        )
    }

    public func observe(_ name: String, handler: @escaping () -> Void) {
        let box = ObserverBox(name: name, callback: handler)
        let observerPointer = Unmanaged.passUnretained(box).toOpaque()

        lock.lock()
        boxes.append(box)
        lock.unlock()

        let center = CFNotificationCenterGetDarwinNotifyCenter()
        CFNotificationCenterAddObserver(
            center,
            observerPointer,
            { _, observer, _, _, _ in
                guard let observer else { return }
                let box = Unmanaged<ObserverBox>.fromOpaque(observer).takeUnretainedValue()
                DispatchQueue.main.async {
                    box.callback()
                }
            },
            name as CFString,
            nil,
            .deliverImmediately
        )
    }

    public func removeAllObservers() {
        lock.lock()
        let currentBoxes = boxes
        boxes.removeAll()
        lock.unlock()

        let center = CFNotificationCenterGetDarwinNotifyCenter()
        for box in currentBoxes {
            let observerPointer = Unmanaged.passUnretained(box).toOpaque()
            CFNotificationCenterRemoveObserver(
                center,
                observerPointer,
                CFNotificationName(box.name as CFString),
                nil
            )
        }
    }
}
