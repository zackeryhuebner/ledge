import AppKit
import CoreAudio

/// Shows volume and brightness in the notch. With Accessibility access it also
/// handles the media keys itself, which keeps the macOS popups from appearing.
final class HUDService: ObservableObject {
    static let shared = HUDService()
    @Published private(set) var trusted = AXIsProcessTrusted()
    @Published private(set) var intercepting = false

    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private var trustTimer: Timer?
    private var device: AudioObjectID?
    private var quietUntil = Date.distantPast
    private var listener: AudioObjectPropertyListenerBlock?

    private typealias GetB = @convention(c) (UInt32, UnsafeMutablePointer<Float>) -> Int32
    private typealias SetB = @convention(c) (UInt32, Float) -> Int32
    private let getB: GetB?, setB: SetB?

    private init() {
        let h = dlopen(
            "/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_NOW)
        getB = dlsym(h, "DisplayServicesGetBrightness").map { unsafeBitCast($0, to: GetB.self) }
        setB = dlsym(h, "DisplayServicesSetBrightness").map { unsafeBitCast($0, to: SetB.self) }
    }

    func start() {
        listener = { [weak self] _, _ in self?.volumeChanged() }
        attachVolumeListener()
        refresh()
    }

    /// Turns key handling on or off to match the preference and permission.
    func refresh() {
        trusted = AXIsProcessTrusted()
        if Prefs.shared.d.hud && trusted { installTap() } else { removeTap() }
    }

    func requestAccess() {
        _ = AXIsProcessTrustedWithOptions(
            [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary)
        trustTimer?.invalidate()
        var tries = 0
        trustTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] t in
            tries += 1
            if AXIsProcessTrusted() || tries > 180 {
                t.invalidate()
                self?.refresh()
            }
        }
    }

    // MARK: Volume

    func attachVolumeListener() {
        guard let listener else { return }
        var v = Audio.volumeAddress, m = Audio.muteAddress
        if let old = device {
            AudioObjectRemovePropertyListenerBlock(old, &v, .main, listener)
            AudioObjectRemovePropertyListenerBlock(old, &m, .main, listener)
        }
        device = Audio.output
        quietUntil = Date().addingTimeInterval(1)
        guard let device else { return }
        AudioObjectAddPropertyListenerBlock(device, &v, .main, listener)
        AudioObjectAddPropertyListenerBlock(device, &m, .main, listener)
    }

    private func volumeChanged() {
        guard Date() > quietUntil else { return }
        showVolume()
    }

    private func showVolume() {
        guard Prefs.shared.d.hud, let v = Audio.volume else { return }
        let level = Audio.muted ? 0 : Double(v)
        let icon =
            level == 0
            ? "speaker.slash.fill"
            : level < 0.34
                ? "speaker.wave.1.fill" : level < 0.67 ? "speaker.wave.2.fill" : "speaker.wave.3.fill"
        ActivityCenter.shared.show(Activity(id: "volume", icon: icon, kind: .level(level)))
    }

    // MARK: Media keys

    private enum Key: Int { case soundUp = 0, soundDown = 1, brightnessUp = 2, brightnessDown = 3, mute = 7 }

    private func installTap() {
        guard tap == nil else { return }
        // Only system-defined events (media keys): ordinary typing never reaches the app.
        let mask = CGEventMask(1 << 14)
        guard
            let port = CGEvent.tapCreate(
                tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
                eventsOfInterest: mask,
                callback: { _, type, event, _ in
                    HUDService.shared.handle(type, event) ? nil : Unmanaged.passUnretained(event)
                }, userInfo: nil)
        else { return }
        tap = port
        source = CFMachPortCreateRunLoopSource(nil, port, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: port, enable: true)
        intercepting = true
    }

    private func removeTap() {
        if let tap {
            CGEvent.tapEnable(tap: tap, enable: false)
            CFMachPortInvalidate(tap)
        }
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        tap = nil
        source = nil
        intercepting = false
    }

    /// Returns true when the app dealt with the key and macOS should not.
    private func handle(_ type: CGEventType, _ event: CGEvent) -> Bool {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return false
        }
        guard type.rawValue == 14, let e = NSEvent(cgEvent: event), e.subtype.rawValue == 8,
            let key = Key(rawValue: (e.data1 & 0xFFFF_0000) >> 16)
        else { return false }
        let down = (e.data1 & 0xFF00) >> 8 == 0x0A
        let fine = e.modifierFlags.contains([.shift, .option])
        // Option alone opens System Settings; leave that to macOS.
        if e.modifierFlags.contains(.option) && !fine { return false }
        let step: Float = fine ? 1 / 64 : 1 / 16
        switch key {
        case .soundUp, .soundDown: return changeVolume(by: key == .soundUp ? step : -step, down: down)
        case .mute:
            guard Audio.output.map({ Audio.get($0, Audio.muteAddress, UInt32(0)) != nil }) == true else {
                return false
            }
            if down {
                guard Audio.setMuted(!Audio.muted) else { return false }
                showVolume()
            }
            return true
        case .brightnessUp, .brightnessDown:
            return changeBrightness(by: key == .brightnessUp ? step : -step, down: down)
        }
    }

    private func changeVolume(by delta: Float, down: Bool) -> Bool {
        // Some outputs (many HDMI monitors) have no software volume.
        guard let now = Audio.volume else { return false }
        guard down else { return true }
        let next = min(1, max(0, now + delta))
        guard Audio.setVolume(next) else { return false }
        if delta > 0 && Audio.muted { _ = Audio.setMuted(false) }
        showVolume()
        return true
    }

    private func changeBrightness(by delta: Float, down: Bool) -> Bool {
        guard let getB, let setB, let display = Self.builtInDisplay else { return false }
        var now: Float = 0
        guard getB(display, &now) == 0 else { return false }
        guard down else { return true }
        let next = min(1, max(0, now + delta))
        guard setB(display, next) == 0 else { return false }
        ActivityCenter.shared.show(
            Activity(
                id: "brightness", icon: next < 0.5 ? "sun.min.fill" : "sun.max.fill",
                kind: .level(Double(next)), tint: .yellow))
        return true
    }

    private static var builtInDisplay: CGDirectDisplayID? {
        var ids = [CGDirectDisplayID](repeating: 0, count: 16), n: UInt32 = 0
        CGGetActiveDisplayList(16, &ids, &n)
        return ids.prefix(Int(n)).first { CGDisplayIsBuiltin($0) != 0 }
    }
}
