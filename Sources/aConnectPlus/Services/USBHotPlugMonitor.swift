import Foundation
import IOKit
import IOKit.usb

/// Monitors macOS USB attach/detach events using IOKit and notifies via callback (debounced).
final class USBHotPlugMonitor {
    private var notificationPort: IONotificationPortRef?
    private var addedIterator: io_iterator_t = 0
    private var removedIterator: io_iterator_t = 0
    private let onUSBChange: () -> Void
    private var debounceWorkItem: DispatchWorkItem?
    private let callbackQueue = DispatchQueue.main

    init(onUSBChange: @escaping () -> Void) {
        self.onUSBChange = onUSBChange
    }

    deinit {
        stop()
    }

    func start() {
        stop()

        let port = IONotificationPortCreate(kIOMainPortDefault)
        guard let port else { return }
        notificationPort = port

        let runLoopSource = IONotificationPortGetRunLoopSource(port).takeUnretainedValue()
        CFRunLoopAddSource(CFRunLoopGetMain(), runLoopSource, .defaultMode)

        let selfPtr = Unmanaged.passUnretained(self).toOpaque()

        let addedCallback: IOServiceMatchingCallback = { refcon, iterator in
            guard let refcon else { return }
            let monitor = Unmanaged<USBHotPlugMonitor>.fromOpaque(refcon).takeUnretainedValue()
            monitor.drainIterator(iterator, shouldNotify: true)
        }

        let removedCallback: IOServiceMatchingCallback = { refcon, iterator in
            guard let refcon else { return }
            let monitor = Unmanaged<USBHotPlugMonitor>.fromOpaque(refcon).takeUnretainedValue()
            monitor.drainIterator(iterator, shouldNotify: true)
        }

        if let matchAdded = IOServiceMatching(kIOUSBDeviceClassName) {
            let kr = IOServiceAddMatchingNotification(
                port,
                kIOFirstMatchNotification,
                matchAdded,
                addedCallback,
                selfPtr,
                &addedIterator
            )
            if kr == KERN_SUCCESS {
                // Drain initial devices without triggering spurious notification
                drainIterator(addedIterator, shouldNotify: false)
            }
        }

        if let matchRemoved = IOServiceMatching(kIOUSBDeviceClassName) {
            let kr = IOServiceAddMatchingNotification(
                port,
                kIOTerminatedNotification,
                matchRemoved,
                removedCallback,
                selfPtr,
                &removedIterator
            )
            if kr == KERN_SUCCESS {
                drainIterator(removedIterator, shouldNotify: false)
            }
        }
    }

    func stop() {
        debounceWorkItem?.cancel()
        debounceWorkItem = nil

        if addedIterator != 0 {
            IOObjectRelease(addedIterator)
            addedIterator = 0
        }
        if removedIterator != 0 {
            IOObjectRelease(removedIterator)
            removedIterator = 0
        }
        if let port = notificationPort {
            IONotificationPortDestroy(port)
            notificationPort = nil
        }
    }

    private func drainIterator(_ iterator: io_iterator_t, shouldNotify: Bool) {
        var foundAny = false
        while true {
            let service = IOIteratorNext(iterator)
            if service == 0 { break }
            foundAny = true
            IOObjectRelease(service)
        }
        if shouldNotify && foundAny {
            scheduleNotification()
        }
    }

    private func scheduleNotification() {
        debounceWorkItem?.cancel()
        let work = DispatchWorkItem { [weak self] in
            self?.onUSBChange()
        }
        debounceWorkItem = work
        // Slight delay so Android finishes enumerating MTP USB descriptors
        callbackQueue.asyncAfter(deadline: .now() + 0.9, execute: work)
    }
}
