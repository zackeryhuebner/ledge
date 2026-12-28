import CoreAudio
import AudioToolbox

/// Thin wrapper over the CoreAudio properties the app needs.
enum Audio {
    static func address(
        _ selector: AudioObjectPropertySelector,
        _ scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeGlobal
    ) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(
            mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }
    static func get<T: BitwiseCopyable>(_ id: AudioObjectID, _ addr: AudioObjectPropertyAddress, _ initial: T)
        -> T?
    {
        var addr = addr, value = initial, size = UInt32(MemoryLayout<T>.size)
        guard AudioObjectHasProperty(id, &addr) else { return nil }
        return AudioObjectGetPropertyData(id, &addr, 0, nil, &size, &value) == noErr ? value : nil
    }
    static func set<T: BitwiseCopyable>(_ id: AudioObjectID, _ addr: AudioObjectPropertyAddress, _ value: T)
        -> Bool
    {
        var addr = addr, value = value, settable = DarwinBoolean(false)
        guard AudioObjectHasProperty(id, &addr), AudioObjectIsPropertySettable(id, &addr, &settable) == noErr,
            settable.boolValue
        else { return false }
        return AudioObjectSetPropertyData(id, &addr, 0, nil, UInt32(MemoryLayout<T>.size), &value) == noErr
    }

    static let system = AudioObjectID(kAudioObjectSystemObject)
    static let volumeAddress = address(
        kAudioHardwareServiceDeviceProperty_VirtualMainVolume, kAudioDevicePropertyScopeOutput)
    static let muteAddress = address(kAudioDevicePropertyMute, kAudioDevicePropertyScopeOutput)

    static var output: AudioObjectID? {
        Audio.get(system, address(kAudioHardwarePropertyDefaultOutputDevice), AudioObjectID(0)).flatMap {
            $0 == 0 ? nil : $0
        }
    }
    static var input: AudioObjectID? {
        Audio.get(system, address(kAudioHardwarePropertyDefaultInputDevice), AudioObjectID(0)).flatMap {
            $0 == 0 ? nil : $0
        }
    }

    static var volume: Float? { output.flatMap { get($0, volumeAddress, Float(0)) } }
    static func setVolume(_ v: Float) -> Bool { output.map { set($0, volumeAddress, v) } ?? false }
    static var muted: Bool { output.flatMap { get($0, muteAddress, UInt32(0)) } == 1 }
    static func setMuted(_ m: Bool) -> Bool {
        output.map { set($0, muteAddress, UInt32(m ? 1 : 0)) } ?? false
    }

    static func name(_ id: AudioObjectID) -> String {
        var addr = address(kAudioObjectPropertyName), size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        var ref: Unmanaged<CFString>?
        guard AudioObjectGetPropertyData(id, &addr, 0, nil, &size, &ref) == noErr, let ref else {
            return "Audio device"
        }
        return ref.takeRetainedValue() as String
    }
    static func isBluetooth(_ id: AudioObjectID) -> Bool {
        let t = get(id, address(kAudioDevicePropertyTransportType), UInt32(0))
        return t == kAudioDeviceTransportTypeBluetooth || t == kAudioDeviceTransportTypeBluetoothLE
    }
    static func isRunning(_ id: AudioObjectID) -> Bool {
        get(id, address(kAudioDevicePropertyDeviceIsRunningSomewhere), UInt32(0)) == 1
    }
}
