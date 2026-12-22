import CoreGraphics
import Foundation
import IOKit
import TapticsCore
import os

/// Reads finger positions through Apple's private MultitouchSupport framework.
/// Public API only reports touches inside the app's own windows, so there is no supported way to do this system-wide.
/// The framework is looked up while running, so a macOS version without it costs the gestures and not the whole app.
@MainActor
final class TrackpadReader {
    struct Report: Sendable {
        var surfaces: [CGSize]
        var frames: Int
        var strayPositions: Int
    }

    private let framework = MultitouchFramework()
    private var devices: [UnsafeMutableRawPointer] = []
    /// Owns the devices above.
    private var deviceList: CFArray?
    private var wantsToRun = false
    private var hotplugPort: IONotificationPortRef?
    private var hotplugIterator: io_iterator_t = 0
    private var pendingRestart: Task<Void, Never>?

    var isAvailable: Bool { framework != nil }

    func start(_ onGesture: @escaping @Sendable (Gesture) -> Void) {
        touchState.withLock { $0.onGesture = onGesture }
        guard !wantsToRun else { return }
        wantsToRun = true
        connect()
        watchForNewDevices()
    }

    func stop() {
        wantsToRun = false
        disconnect()
    }

    /// Trackpads stop reporting after sleep, and a Bluetooth one is a new device each time it connects.
    func restart() {
        guard wantsToRun else { return }
        disconnect()
        connect()
    }

    func report() -> Report {
        touchState.withLock {
            Report(surfaces: $0.recognizers.values.map(\.surface), frames: $0.frames, strayPositions: $0.strayPositions)
        }
    }

    private func connect() {
        guard let framework, let list = framework.createList()?.takeRetainedValue() else { return }
        deviceList = list
        for index in 0..<CFArrayGetCount(list) {
            guard let value = CFArrayGetValueAtIndex(list, index) else { continue }
            let device = UnsafeMutableRawPointer(mutating: value)
            var width: Int32 = 0, height: Int32 = 0
            // A trackpad is wider than it is deep. A mouse with a touch surface is not, and its gestures mean other things.
            guard framework.surfaceSize(device, &width, &height) == 0, height > 0, width > height else { continue }
            let surface = CGSize(width: Double(width) / 100, height: Double(height) / 100)
            let id = UInt(bitPattern: device)
            touchState.withLock { $0.recognizers[id] = .init(surface: surface) }
            framework.register(device, receiveTouches)
            _ = framework.start(device, 0)
            devices.append(device)
        }
    }

    private func disconnect() {
        for device in devices {
            framework?.unregister(device, receiveTouches)
            _ = framework?.stop(device)
        }
        devices = []
        deviceList = nil
        touchState.withLock { $0.recognizers = [:] }
    }

    private func watchForNewDevices() {
        guard hotplugPort == nil, let port = IONotificationPortCreate(kIOMainPortDefault) else { return }
        hotplugPort = port
        CFRunLoopAddSource(CFRunLoopGetMain(), IONotificationPortGetRunLoopSource(port).takeUnretainedValue(), .commonModes)
        IOServiceAddMatchingNotification(
            port, kIOFirstMatchNotification, IOServiceMatching("AppleMultitouchDevice"),
            { context, iterator in
                TrackpadReader.drain(iterator)
                guard let context else { return }
                let reader = Unmanaged<TrackpadReader>.fromOpaque(context).takeUnretainedValue()
                MainActor.assumeIsolated { reader.restartSoon() }
            }, Unmanaged.passUnretained(self).toOpaque(), &hotplugIterator)
        // The notification only arms once the devices already present have been read.
        Self.drain(hotplugIterator)
    }

    nonisolated private static func drain(_ iterator: io_iterator_t) {
        while case let service = IOIteratorNext(iterator), service != 0 { IOObjectRelease(service) }
    }

    /// The service shows up slightly before the framework lists the device.
    private func restartSoon() {
        pendingRestart?.cancel()
        pendingRestart = Task {
            try? await Task.sleep(for: .seconds(1))
            if !Task.isCancelled { restart() }
        }
    }
}

private struct TouchState: Sendable {
    struct Device: Sendable {
        let surface: CGSize
        var recognizer: GestureRecognizer

        init(surface: CGSize) {
            self.surface = surface
            recognizer = GestureRecognizer(surface: surface)
        }
    }

    var recognizers: [UInt: Device] = [:]
    var onGesture: (@Sendable (Gesture) -> Void)?
    var frames = 0
    var strayPositions = 0
}

/// Shared between the main thread and the framework's own thread. The C callback cannot carry any context.
private let touchState = OSAllocatedUnfairLock(initialState: TouchState())

private let receiveTouches: MultitouchFramework.Callback = { device, contacts, count, time, _ in
    let id = UInt(bitPattern: device)
    let touching = MultitouchFramework.touchingContacts(contacts, count: Int(count))
    let (gesture, notify) = touchState.withLock { state -> (Gesture?, (@Sendable (Gesture) -> Void)?) in
        state.frames += 1
        state.strayPositions += touching.count { !(-0.1...1.1).contains($0.position.x) || !(-0.1...1.1).contains($0.position.y) }
        let gesture = state.recognizers[id]?.recognizer.feed(TouchFrame(contacts: touching, time: time))
        return (gesture, state.onGesture)
    }
    if let gesture { notify?(gesture) }
    return 0
}

private struct MultitouchFramework {
    typealias Device = UnsafeMutableRawPointer
    typealias Callback = @convention(c) (Device?, UnsafeRawPointer?, Int32, Double, Int32) -> Int32

    let createList: @convention(c) () -> Unmanaged<CFArray>?
    let surfaceSize: @convention(c) (Device, UnsafeMutablePointer<Int32>, UnsafeMutablePointer<Int32>) -> Int32
    let register: @convention(c) (Device, Callback) -> Void
    let unregister: @convention(c) (Device, Callback) -> Void
    let start: @convention(c) (Device, Int32) -> Int32
    let stop: @convention(c) (Device) -> Int32

    init?() {
        let path = "/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport"
        guard let library = dlopen(path, RTLD_LAZY),
            let createList = dlsym(library, "MTDeviceCreateList"),
            let surfaceSize = dlsym(library, "MTDeviceGetSensorSurfaceDimensions"),
            let register = dlsym(library, "MTRegisterContactFrameCallback"),
            let unregister = dlsym(library, "MTUnregisterContactFrameCallback"),
            let start = dlsym(library, "MTDeviceStart"),
            let stop = dlsym(library, "MTDeviceStop")
        else { return nil }
        self.createList = unsafeBitCast(createList, to: type(of: self.createList))
        self.surfaceSize = unsafeBitCast(surfaceSize, to: type(of: self.surfaceSize))
        self.register = unsafeBitCast(register, to: type(of: self.register))
        self.unregister = unsafeBitCast(unregister, to: type(of: self.unregister))
        self.start = unsafeBitCast(start, to: type(of: self.start))
        self.stop = unsafeBitCast(stop, to: type(of: self.stop))
    }

    /// Reads the few fields the app needs out of the framework's 96-byte contact records.
    static func touchingContacts(_ records: UnsafeRawPointer?, count: Int) -> [TouchFrame.Contact] {
        guard let records, count > 0 else { return [] }
        return (0..<count).compactMap { index in
            let record = records + index * 96
            // 3 is a finger landing and 4 a finger resting. The other states hover above the surface or are leaving it.
            guard (3...4).contains(record.load(fromByteOffset: 20, as: Int32.self)) else { return nil }
            return TouchFrame.Contact(
                id: record.load(fromByteOffset: 16, as: Int32.self),
                position: CGPoint(
                    x: CGFloat(record.load(fromByteOffset: 32, as: Float.self)),
                    y: CGFloat(record.load(fromByteOffset: 36, as: Float.self))))
        }
    }
}
