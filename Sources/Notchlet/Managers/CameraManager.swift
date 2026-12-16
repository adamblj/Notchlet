import AppKit
import CoreMediaIO

/// Caméras du Mac, via Core Media I/O (API publique, sans permission : on demande seulement si
/// une caméra tourne, sans jamais voir l'image).
enum CameraStatus {
    /// Vrai si une app utilise une caméra (intégrée, externe ou Continuité).
    nonisolated static var isInUse: Bool {
        let system = CMIOObjectID(kCMIOObjectSystemObject)
        var address = CMIOObjectPropertyAddress(
            mSelector: CMIOObjectPropertySelector(kCMIOHardwarePropertyDevices),
            mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal),
            mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain)
        )
        var size: UInt32 = 0
        guard CMIOObjectGetPropertyDataSize(system, &address, 0, nil, &size) == noErr, size > 0 else { return false }
        var devices = [CMIOObjectID](repeating: 0, count: Int(size) / MemoryLayout<CMIOObjectID>.size)
        var used: UInt32 = 0
        guard CMIOObjectGetPropertyData(system, &address, 0, nil, size, &used, &devices) == noErr else { return false }

        address.mSelector = CMIOObjectPropertySelector(kCMIODevicePropertyDeviceIsRunningSomewhere)
        return devices.contains { device in
            var running: UInt32 = 0
            var dataUsed: UInt32 = 0
            return CMIOObjectGetPropertyData(device, &address, 0, nil, UInt32(MemoryLayout<UInt32>.size),
                                             &dataUsed, &running) == noErr && running != 0
        }
    }
}

/// Signale quand une app allume ou éteint la caméra.
@MainActor
final class CameraManager: NSObject {
    /// Appelé à chaque changement : `true` quand la caméra s'allume.
    var onChange: (@MainActor (Bool) -> Void)?

    private var timer: Timer?
    /// `nil` tant qu'aucun relevé n'a été fait : le premier décrit l'état au lancement.
    private var isInUse: Bool?

    func start() {
        NotificationCenter.default.addObserver(
            self, selector: #selector(applySettings), name: UserDefaults.didChangeNotification, object: nil
        )
        applySettings()
    }

    @objc private func applySettings() {
        let enabled = UserDefaults.standard.bool(forKey: SettingsKey.cameraAlertsEnabled)
        guard enabled != (timer != nil) else { return }
        if enabled {
            // macOS ne prévient pas quand une caméra s'allume : un relevé toutes les 2 secondes
            // suffit, et ne coûte presque rien.
            let timer = Timer(timeInterval: 2, target: self, selector: #selector(read), userInfo: nil, repeats: true)
            RunLoop.main.add(timer, forMode: .common)
            self.timer = timer
            read()
        } else {
            timer?.invalidate()
            timer = nil
            isInUse = nil
        }
    }

    /// Hors du thread principal : la première lecture charge les pilotes des caméras.
    @objc private func read() {
        Task {
            let inUse = await Task.detached(priority: .utility) { CameraStatus.isInUse }.value
            guard timer != nil else { return }
            apply(inUse)
        }
    }

    func apply(_ inUse: Bool) {
        let previous = isInUse
        isInUse = inUse
        if let previous, previous != inUse { onChange?(inUse) }
    }
}
