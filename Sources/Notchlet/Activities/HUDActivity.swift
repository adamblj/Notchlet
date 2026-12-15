import SwiftUI

enum HUDBarStyle: String, CaseIterable, Identifiable {
    case white, accent, glow

    var id: String { rawValue }

    var label: String {
        switch self {
        case .white: return String(localized: "Blanc")
        case .accent: return String(localized: "Couleur d'accent")
        case .glow: return String(localized: "Lumineux")
        }
    }
}

enum HUDAnimationSpeed: String, CaseIterable, Identifiable {
    case instant, fast, smooth

    var id: String { rawValue }

    var label: String {
        switch self {
        case .instant: return String(localized: "Instantanée")
        case .fast: return String(localized: "Rapide")
        case .smooth: return String(localized: "Douce")
        }
    }

    var symbol: String {
        switch self {
        case .instant: return "bolt.fill"
        case .fast: return "hare.fill"
        case .smooth: return "tortoise.fill"
        }
    }

    /// `nil` : SwiftUI applique le changement sans animation.
    var animation: Animation? {
        switch self {
        case .instant: return nil
        case .fast: return .easeOut(duration: 0.1)
        case .smooth: return .spring(response: 0.35, dampingFraction: 0.8)
        }
    }
}

/// Activité brève : le volume ou la luminosité vient de changer.
struct HUDActivity: Activity {
    enum Kind { case volume, brightness }

    let kind: Kind
    let level: Float
    var isMuted = false
    var deviceName: String?
    var duration: TimeInterval = 1.5
    var showsPercentage = false

    var id: String { kind == .volume ? "hud.volume" : "hud.brightness" }
    var displayDuration: TimeInterval { duration }
    var closedWing: CGFloat { showsPercentage ? 96 : 64 }

    var closedView: AnyView {
        let shownLevel = isMuted ? 0 : level
        return AnyView(
            HStack(spacing: 6) {
                // Comme sur iPhone, les ondes du haut-parleur s'allument selon le volume.
                Image(systemName: symbol, variableValue: kind == .volume && symbol != "speaker.slash.fill"
                      ? Double(shownLevel) : nil)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 26, alignment: .leading)
                Spacer()
                HUDBar(kind: kind, level: shownLevel)
                    .frame(width: showsPercentage ? 30 : 44)
                if showsPercentage {
                    Text("\(Int((shownLevel * 100).rounded()))%")
                        .font(.system(size: 11, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                        // Le pourcentage garde sa largeur plutôt que de passer à la ligne.
                        .fixedSize()
                }
            }
        )
    }

    var closedFooter: AnyView? {
        deviceName.map { name in
            AnyView(
                Text(name)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.white.opacity(0.7))
                    .lineLimit(1)
                    .padding(.horizontal, 16)
            )
        }
    }

    var symbol: String {
        switch kind {
        case .volume:
            if isMuted || level == 0 { return "speaker.slash.fill" }
            return "speaker.wave.3.fill"
        case .brightness:
            return level < 0.5 ? "sun.min.fill" : "sun.max.fill"
        }
    }

    /// Niveau après un appui : 16 crans, comme macOS, en se recalant sur le cran le plus proche.
    static func steppedLevel(_ level: Float, up: Bool) -> Float {
        let step = (level * 16).rounded() + (up ? 1 : -1)
        return min(max(step, 0), 16) / 16
    }
}

private struct HUDBar: View {
    let level: Float
    // Chaque HUD a ses propres réglages : les clés dépendent du genre d'activité.
    @AppStorage private var style: HUDBarStyle
    @AppStorage private var speed: HUDAnimationSpeed

    init(kind: HUDActivity.Kind, level: Float) {
        self.level = level
        _style = AppStorage(wrappedValue: .white,
                            kind == .volume ? SettingsKey.volumeBarStyle : SettingsKey.brightnessBarStyle)
        _speed = AppStorage(wrappedValue: .fast,
                            kind == .volume ? SettingsKey.volumeAnimationSpeed : SettingsKey.brightnessAnimationSpeed)
    }

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.2))
                Capsule()
                    .fill(style == .accent ? NotchletStyle.accent : Color.white)
                    .frame(width: proxy.size.width * CGFloat(level))
                    .shadow(color: style == .glow ? .white : .clear, radius: 4)
            }
        }
        .frame(height: 5)
        .animation(speed.animation, value: level)
    }
}
