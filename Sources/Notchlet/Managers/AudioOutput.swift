import AudioToolbox
import CoreAudio

/// Volume et nom de la sortie audio par défaut, via Core Audio (API publique, sans permission).
/// Pas d'état à publier ici : chaque valeur est relue à chaque appui, au cas où la sortie
/// aurait changé (AirPods branchés, par exemple).
enum AudioOutput {
    private static func address(_ selector: AudioObjectPropertySelector,
                                scope: AudioObjectPropertyScope = kAudioObjectPropertyScopeOutput) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: scope, mElement: kAudioObjectPropertyElementMain)
    }

    private static var device: AudioObjectID? {
        var id = AudioObjectID(kAudioObjectUnknown)
        var size = UInt32(MemoryLayout<AudioObjectID>.size)
        var property = address(kAudioHardwarePropertyDefaultOutputDevice, scope: kAudioObjectPropertyScopeGlobal)
        let status = AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &property, 0, nil, &size, &id)
        return status == noErr && id != kAudioObjectUnknown ? id : nil
    }

    private static func isSettable(_ selector: AudioObjectPropertySelector) -> Bool {
        guard let device else { return false }
        var property = address(selector)
        var settable: DarwinBoolean = false
        return AudioObjectIsPropertySettable(device, &property, &settable) == noErr && settable.boolValue
    }

    /// Faux pour les sorties sans volume logiciel (certains écrans HDMI).
    static var canChangeVolume: Bool { isSettable(kAudioHardwareServiceDeviceProperty_VirtualMainVolume) }
    static var canMute: Bool { isSettable(kAudioDevicePropertyMute) }

    /// Volume de 0 à 1.
    static var volume: Float? {
        guard let device else { return nil }
        var value: Float32 = 0
        var size = UInt32(MemoryLayout<Float32>.size)
        var property = address(kAudioHardwareServiceDeviceProperty_VirtualMainVolume)
        return AudioObjectGetPropertyData(device, &property, 0, nil, &size, &value) == noErr ? value : nil
    }

    static func setVolume(_ value: Float) {
        guard let device else { return }
        var value = Float32(value)
        var property = address(kAudioHardwareServiceDeviceProperty_VirtualMainVolume)
        AudioObjectSetPropertyData(device, &property, 0, nil, UInt32(MemoryLayout<Float32>.size), &value)
    }

    static var isMuted: Bool {
        guard let device else { return false }
        var value: UInt32 = 0
        var size = UInt32(MemoryLayout<UInt32>.size)
        var property = address(kAudioDevicePropertyMute)
        return AudioObjectGetPropertyData(device, &property, 0, nil, &size, &value) == noErr && value != 0
    }

    static func setMuted(_ muted: Bool) {
        guard let device, canMute else { return }
        var value: UInt32 = muted ? 1 : 0
        var property = address(kAudioDevicePropertyMute)
        AudioObjectSetPropertyData(device, &property, 0, nil, UInt32(MemoryLayout<UInt32>.size), &value)
    }

    static var deviceName: String? { device.flatMap(name(of:)) }

    struct Device: Identifiable, Equatable {
        let id: AudioObjectID
        let name: String
    }

    /// Sorties audio proposées, comme dans le menu Son de macOS (les appareils cachés sont exclus).
    static var outputDevices: [Device] {
        let system = AudioObjectID(kAudioObjectSystemObject)
        var property = address(kAudioHardwarePropertyDevices, scope: kAudioObjectPropertyScopeGlobal)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(system, &property, 0, nil, &size) == noErr else { return [] }
        var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(system, &property, 0, nil, &size, &ids) == noErr else { return [] }
        return ids.compactMap { id in
            // Un appareil de sortie a au moins un flux dans la portée « sortie ».
            var streams = address(kAudioDevicePropertyStreams)
            var streamsSize: UInt32 = 0
            guard AudioObjectGetPropertyDataSize(id, &streams, 0, nil, &streamsSize) == noErr, streamsSize > 0
            else { return nil }
            var hidden: UInt32 = 0
            var hiddenSize = UInt32(MemoryLayout<UInt32>.size)
            var hiddenProperty = address(kAudioDevicePropertyIsHidden, scope: kAudioObjectPropertyScopeGlobal)
            if AudioObjectGetPropertyData(id, &hiddenProperty, 0, nil, &hiddenSize, &hidden) == noErr, hidden != 0 {
                return nil
            }
            return name(of: id).map { Device(id: id, name: $0) }
        }
    }

    static var currentDeviceID: AudioObjectID? { device }

    /// Change la sortie par défaut, comme le menu Son de macOS. Sans permission.
    static func setOutputDevice(_ id: AudioObjectID) {
        var value = id
        var property = address(kAudioHardwarePropertyDefaultOutputDevice, scope: kAudioObjectPropertyScopeGlobal)
        AudioObjectSetPropertyData(AudioObjectID(kAudioObjectSystemObject), &property, 0, nil,
                                   UInt32(MemoryLayout<AudioObjectID>.size), &value)
    }

    private static func name(of id: AudioObjectID) -> String? {
        var name: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        var property = address(kAudioObjectPropertyName, scope: kAudioObjectPropertyScopeGlobal)
        guard AudioObjectGetPropertyData(id, &property, 0, nil, &size, &name) == noErr else { return nil }
        return name?.takeRetainedValue() as String?
    }

    /// Identifiants des apps qui envoient du son en ce moment (macOS 14.2 ou plus récent, sans
    /// permission). `nil` sur un macOS plus ancien, qui ne donne pas cette information.
    static var bundleIDsPlayingSound: Set<String>? {
        guard #available(macOS 14.2, *) else { return nil }
        let system = AudioObjectID(kAudioObjectSystemObject)
        var property = address(kAudioHardwarePropertyProcessObjectList, scope: kAudioObjectPropertyScopeGlobal)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(system, &property, 0, nil, &size) == noErr else { return nil }
        var processes = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(system, &property, 0, nil, &size, &processes) == noErr else { return nil }

        var playing: Set<String> = []
        for process in processes {
            var running: UInt32 = 0
            var runningSize = UInt32(MemoryLayout<UInt32>.size)
            var runningProperty = address(kAudioProcessPropertyIsRunningOutput, scope: kAudioObjectPropertyScopeGlobal)
            guard AudioObjectGetPropertyData(process, &runningProperty, 0, nil, &runningSize, &running) == noErr,
                  running != 0 else { continue }
            var bundleID: Unmanaged<CFString>?
            var bundleSize = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
            var bundleProperty = address(kAudioProcessPropertyBundleID, scope: kAudioObjectPropertyScopeGlobal)
            if AudioObjectGetPropertyData(process, &bundleProperty, 0, nil, &bundleSize, &bundleID) == noErr,
               let id = bundleID?.takeRetainedValue() as String? {
                playing.insert(id)
            }
        }
        return playing
    }

    /// Identifiant stable de la sortie, nécessaire pour capturer le son du système.
    static var deviceUID: String? {
        guard let device else { return nil }
        var uid: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        var property = address(kAudioDevicePropertyDeviceUID, scope: kAudioObjectPropertyScopeGlobal)
        guard AudioObjectGetPropertyData(device, &property, 0, nil, &size, &uid) == noErr else { return nil }
        return uid?.takeRetainedValue() as String?
    }
}
