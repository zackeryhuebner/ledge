import AppKit
import CoreAudio
import CoreMediaIO
import IOKit.ps

/// Battery, camera and mic use, audio device changes and unlock.
final class StatusService: ObservableObject {
    static let shared = StatusService()
    @Published private(set) var percent: Int?
    @Published private(set) var charging = false
    @Published private(set) var pluggedIn = false
    @Published private(set) var cameraInUse = false
    @Published private(set) var micInUse = false

    private var micDevice: AudioObjectID?
    private var lowWarned = false
    private lazy var micListener: AudioObjectPropertyListenerBlock = { [weak self] _, _ in self?.updateMic() }
    private var cameraDevices: Set<CMIOObjectID> = []
    private lazy var cameraListener: CMIOObjectPropertyListenerBlock = { [weak self] _, _ in
        self?.updateCamera()
    }

    func start() {
        readBattery(announce: false)
        let context = Unmanaged.passUnretained(self).toOpaque()
        if let source = IOPSNotificationCreateRunLoopSource(
            { ctx in
                Unmanaged<StatusService>.fromOpaque(ctx!).takeUnretainedValue().readBattery(announce: true)
            }, context)?.takeRetainedValue()
        {
            CFRunLoopAddSource(CFRunLoopGetMain(), source, .defaultMode)
        }

        var out = Audio.address(kAudioHardwarePropertyDefaultOutputDevice)
        AudioObjectAddPropertyListenerBlock(Audio.system, &out, .main) { [weak self] _, _ in
            self?.outputChanged()
        }
        var inp = Audio.address(kAudioHardwarePropertyDefaultInputDevice)
        AudioObjectAddPropertyListenerBlock(Audio.system, &inp, .main) { [weak self] _, _ in self?.watchMic()
        }
        watchMic()

        var cams = Self.cmio(CMIOObjectPropertySelector(kCMIOHardwarePropertyDevices))
        CMIOObjectAddPropertyListenerBlock(CMIOObjectID(kCMIOObjectSystemObject), &cams, .main) {
            [weak self] _, _ in self?.watchCameras()
        }
        watchCameras()

        DistributedNotificationCenter.default().addObserver(
            forName: .init("com.apple.screenIsUnlocked"), object: nil, queue: .main
        ) { _ in
            guard Prefs.shared.d.unlockActivity else { return }
            ActivityCenter.shared.show(
                Activity(id: "unlock", icon: "lock.open.fill", kind: .text("Unlocked"), duration: 1.8))
        }
    }

    // MARK: Battery

    private func readBattery(announce: Bool) {
        guard let blob = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
            let list = IOPSCopyPowerSourcesList(blob)?.takeRetainedValue() as? [CFTypeRef]
        else { return }
        for source in list {
            guard
                let d = IOPSGetPowerSourceDescription(blob, source)?.takeUnretainedValue() as? [String: Any],
                d[kIOPSTypeKey] as? String == kIOPSInternalBatteryType
            else { continue }
            let level = d[kIOPSCurrentCapacityKey] as? Int ?? 0
            let plugged = d[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue
            let isCharging = d[kIOPSIsChargingKey] as? Bool ?? false
            let plugChanged = plugged != pluggedIn
            if percent != level { percent = level }
            if charging != isCharging { charging = isCharging }
            if plugChanged { pluggedIn = plugged }
            guard announce, Prefs.shared.d.batteryActivity else { return }
            if plugChanged {
                ActivityCenter.shared.show(
                    Activity(
                        id: "battery", icon: plugged ? "bolt.fill" : Self.batteryIcon(level),
                        kind: .text("\(level)%"), tint: plugged ? .green : .white, duration: 2.6))
            }
            if plugged || level > 20 {
                lowWarned = false
            } else if !lowWarned {
                lowWarned = true
                ActivityCenter.shared.show(
                    Activity(
                        id: "battery", icon: "battery.25percent", kind: .text("Low \(level)%"), tint: .red,
                        duration: 4))
            }
            return
        }
    }

    static func batteryIcon(_ p: Int) -> String {
        p > 87
            ? "battery.100percent"
            : p > 62
                ? "battery.75percent"
                : p > 37 ? "battery.50percent" : p > 10 ? "battery.25percent" : "battery.0percent"
    }

    // MARK: Audio devices

    private func outputChanged() {
        HUDService.shared.attachVolumeListener()
        guard Prefs.shared.d.audioDeviceActivity, let id = Audio.output, Audio.isBluetooth(id) else { return }
        let name = Audio.name(id), lower = name.lowercased()
        let icon =
            lower.contains("airpods max")
            ? "airpods.max"
            : lower.contains("airpods pro")
                ? "airpods.pro" : lower.contains("airpods") ? "airpods" : "headphones"
        ActivityCenter.shared.show(Activity(id: "audio", icon: icon, kind: .text("Connected"), duration: 2.6))
    }

    private func watchMic() {
        var a = Audio.address(kAudioDevicePropertyDeviceIsRunningSomewhere)
        if let old = micDevice { AudioObjectRemovePropertyListenerBlock(old, &a, .main, micListener) }
        micDevice = Audio.input
        if let id = micDevice { AudioObjectAddPropertyListenerBlock(id, &a, .main, micListener) }
        updateMic()
    }

    private func updateMic() {
        let on = micDevice.map(Audio.isRunning) ?? false
        if on != micInUse { micInUse = on }
    }

    // MARK: Cameras

    private static func cmio(_ s: CMIOObjectPropertySelector) -> CMIOObjectPropertyAddress {
        CMIOObjectPropertyAddress(
            mSelector: s, mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal),
            mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain))
    }

    private func watchCameras() {
        var a = Self.cmio(CMIOObjectPropertySelector(kCMIOHardwarePropertyDevices)), size: UInt32 = 0,
            used: UInt32 = 0
        let system = CMIOObjectID(kCMIOObjectSystemObject)
        CMIOObjectGetPropertyDataSize(system, &a, 0, nil, &size)
        var ids = [CMIOObjectID](repeating: 0, count: Int(size) / MemoryLayout<CMIOObjectID>.size)
        if !ids.isEmpty { CMIOObjectGetPropertyData(system, &a, 0, nil, size, &used, &ids) }
        var running = Self.cmio(CMIOObjectPropertySelector(kCMIODevicePropertyDeviceIsRunningSomewhere))
        for id in ids where !cameraDevices.contains(id) {
            CMIOObjectAddPropertyListenerBlock(id, &running, .main, cameraListener)
        }
        cameraDevices = Set(ids)
        updateCamera()
    }

    func updateCamera() {
        var a = Self.cmio(CMIOObjectPropertySelector(kCMIODevicePropertyDeviceIsRunningSomewhere))
        let on = cameraDevices.contains { id in
            var value: UInt32 = 0, used: UInt32 = 0
            return CMIOObjectGetPropertyData(id, &a, 0, nil, 4, &used, &value) == noErr && value != 0
        }
        // The app's own mirror does not count as "in use".
        let shown = on && !CameraService.shared.running
        if shown != cameraInUse { cameraInUse = shown }
    }
}
