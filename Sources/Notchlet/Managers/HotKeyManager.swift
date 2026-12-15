import Carbon.HIToolbox

/// Raccourci clavier global qui ouvre ou ferme l'île.
///
/// `RegisterEventHotKey` (Carbon) est la seule API publique pour un raccourci valable dans
/// toutes les apps. Contrairement à la lecture des touches (HUD), elle ne demande aucune
/// permission : macOS ne nous prévient que pour cette combinaison précise.
@MainActor
final class HotKeyManager {
    var onPress: (() -> Void)?

    private var hotKey: EventHotKeyRef?
    private var handler: EventHandlerRef?
    private var current = IslandShortcut.none

    func apply(_ shortcut: IslandShortcut) {
        guard shortcut != current else { return }
        current = shortcut
        if let hotKey { UnregisterEventHotKey(hotKey) }
        hotKey = nil
        guard let (keyCode, modifiers) = Self.keys(for: shortcut) else { return }
        installHandlerIfNeeded()
        let id = EventHotKeyID(signature: OSType(0x4E_54_43_48), id: 1) // « NTCH »
        // Une combinaison déjà prise par une autre app échoue : le raccourci reste simplement inactif.
        RegisterEventHotKey(keyCode, modifiers, id, GetApplicationEventTarget(), 0, &hotKey)
    }

    nonisolated static func keys(for shortcut: IslandShortcut) -> (UInt32, UInt32)? {
        switch shortcut {
        case .none: return nil
        case .controlOptionN: return (UInt32(kVK_ANSI_N), UInt32(controlKey | optionKey))
        case .optionCommandN: return (UInt32(kVK_ANSI_N), UInt32(optionKey | cmdKey))
        case .controlOptionSpace: return (UInt32(kVK_Space), UInt32(controlKey | optionKey))
        }
    }

    private func installHandlerIfNeeded() {
        guard handler == nil else { return }
        var type = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        // Carbon appelle une fonction C : on lui passe le gestionnaire comme pointeur brut.
        InstallEventHandler(GetApplicationEventTarget(), { _, _, userData in
            guard let userData else { return noErr }
            let manager = Unmanaged<HotKeyManager>.fromOpaque(userData).takeUnretainedValue()
            MainActor.assumeIsolated { manager.onPress?() }
            return noErr
        }, 1, &type, Unmanaged.passUnretained(self).toOpaque(), &handler)
    }
}
