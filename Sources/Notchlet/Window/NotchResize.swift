import Foundation

/// Redimensionnement de l'île à la souris : ⌥ (Option) + glisser sur l'île.
/// Le glissement modifie les mêmes réglages que les curseurs de la rubrique Général,
/// selon l'état de l'île au moment du clic.
struct NotchResize {
    enum Mode: CaseIterable {
        /// Île fermée, sans activité.
        case idle
        /// Île fermée, élargie par la musique, le HUD ou une alerte.
        case active
        case open

        var widthKey: String {
            switch self {
            case .idle: return SettingsKey.notchWidthOffset
            case .active: return SettingsKey.activeWidthOffset
            case .open: return SettingsKey.openWidthOffset
            }
        }

        var heightKey: String {
            switch self {
            case .idle: return SettingsKey.notchHeightOffset
            case .active: return SettingsKey.activeHeightOffset
            case .open: return SettingsKey.openHeightOffset
            }
        }

        /// Limites communes aux curseurs des réglages, symétriques : la taille par défaut est
        /// au milieu du curseur. L'île ouverte doit tenir dans la fenêtre transparente
        /// (680 × 280 points).
        var widthRange: ClosedRange<Double> {
            switch self {
            case .idle: return -30...30
            case .active: return -40...40
            case .open: return -80...80
            }
        }

        var heightRange: ClosedRange<Double> {
            switch self {
            case .idle, .active: return -10...10
            case .open: return -40...40
            }
        }
    }

    let mode: Mode
    /// Position de la souris au clic, en coordonnées d'écran (l'axe y monte).
    let start: CGPoint
    /// L'île est centrée : tirer le bord droit vers la droite l'élargit des deux côtés,
    /// tirer le bord gauche aussi, mais vers la gauche.
    let fromRightSide: Bool
    let startWidth: Double
    let startHeight: Double

    init(mode: Mode, start: CGPoint, centerX: CGFloat, defaults: UserDefaults) {
        self.mode = mode
        self.start = start
        fromRightSide = start.x >= centerX
        startWidth = defaults.double(forKey: mode.widthKey)
        startHeight = defaults.double(forKey: mode.heightKey)
    }

    /// Réglages correspondant à la position actuelle de la souris, arrondis au point.
    func offsets(at point: CGPoint) -> (width: Double, height: Double) {
        let dx = Double(point.x - start.x)
        let width = startWidth + 2 * (fromRightSide ? dx : -dx)
        // Descendre la souris agrandit l'île, qui pend sous le haut de l'écran.
        let height = startHeight - Double(point.y - start.y)
        return (Self.clamp(width.rounded(), mode.widthRange), Self.clamp(height.rounded(), mode.heightRange))
    }

    func apply(at point: CGPoint, to defaults: UserDefaults) {
        let new = offsets(at: point)
        // Écrire une valeur inchangée relancerait quand même le repositionnement de la fenêtre.
        if defaults.double(forKey: mode.widthKey) != new.width { defaults.set(new.width, forKey: mode.widthKey) }
        if defaults.double(forKey: mode.heightKey) != new.height { defaults.set(new.height, forKey: mode.heightKey) }
    }

    private static func clamp(_ value: Double, _ range: ClosedRange<Double>) -> Double {
        min(max(value, range.lowerBound), range.upperBound)
    }
}
