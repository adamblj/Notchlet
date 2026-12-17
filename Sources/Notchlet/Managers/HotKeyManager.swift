import Carbon.HIToolbox

/// Ce qu'ouvre un raccourci : l'île, ou directement l'une de ses pages.
enum ShortcutTarget: UInt32, CaseIterable {
    case island = 1, shelf, clipboard, timer
}

/// Une combinaison de touches au format Carbon, et ce qu'elle ouvre.
struct HotKey: Equatable {
    let target: ShortcutTarget
    let keyCode: UInt32
    let modifiers: UInt32
}

/// Raccourcis clavier globaux qui ouvrent ou ferment l'île et ses pages.
///
/// `RegisterEventHotKey` (Carbon) est la seule API publique pour un raccourci valable dans
/// toutes les apps. Contrairement à la lecture des touches (HUD), elle ne demande aucune
/// permission : macOS ne nous prévient que pour ces combinaisons précises.
@MainActor
final class HotKeyManager {
    var onPress: ((ShortcutTarget) -> Void)?

    private var registered: [EventHotKeyRef] = []
    private var handler: EventHandlerRef?
    private var current: [HotKey] = []

    func apply(_ hotKeys: [HotKey]) {
        guard hotKeys != current else { return }
        current = hotKeys
        registered.forEach { UnregisterEventHotKey($0) }
        registered.removeAll()
        guard !hotKeys.isEmpty else { return }
        installHandlerIfNeeded()
        for key in hotKeys {
            var ref: EventHotKeyRef?
            let id = EventHotKeyID(signature: OSType(0x4E_54_43_48), id: key.target.rawValue) // « NTCH »
            // Une combinaison déjà prise par une autre app échoue : ce raccourci reste simplement inactif.
            if RegisterEventHotKey(key.keyCode, key.modifiers, id, GetApplicationEventTarget(), 0, &ref) == noErr,
               let ref {
                registered.append(ref)
            }
        }
    }

    nonisolated static func keys(for shortcut: IslandShortcut) -> (UInt32, UInt32)? {
        switch shortcut {
        case .none: return nil
        case .controlOptionN: return (UInt32(kVK_ANSI_N), UInt32(controlKey | optionKey))
        case .optionCommandN: return (UInt32(kVK_ANSI_N), UInt32(optionKey | cmdKey))
        case .controlOptionSpace: return (UInt32(kVK_Space), UInt32(controlKey | optionKey))
        }
    }

    /// Raccourcis des pages : ⌃⌥ et l'initiale de la page (E pour étagère, V comme ⌘V).
    nonisolated static func pageKey(for target: ShortcutTarget) -> HotKey? {
        let modifiers = UInt32(controlKey | optionKey)
        switch target {
        case .island: return nil
        case .shelf: return HotKey(target: target, keyCode: UInt32(kVK_ANSI_E), modifiers: modifiers)
        case .clipboard: return HotKey(target: target, keyCode: UInt32(kVK_ANSI_V), modifiers: modifiers)
        case .timer: return HotKey(target: target, keyCode: UInt32(kVK_ANSI_T), modifiers: modifiers)
        }
    }

    private func installHandlerIfNeeded() {
        guard handler == nil else { return }
        var type = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        // Carbon appelle une fonction C : on lui passe le gestionnaire comme pointeur brut.
        InstallEventHandler(GetApplicationEventTarget(), { _, event, userData in
            guard let event, let userData else { return noErr }
            var id = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                              nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
            let manager = Unmanaged<HotKeyManager>.fromOpaque(userData).takeUnretainedValue()
            MainActor.assumeIsolated {
                if let target = ShortcutTarget(rawValue: id.id) { manager.onPress?(target) }
            }
            return noErr
        }, 1, &type, Unmanaged.passUnretained(self).toOpaque(), &handler)
    }
}
