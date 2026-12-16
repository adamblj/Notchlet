import SwiftUI

/// Activité brève : le Mac vient d'être branché, ou sa batterie est faible.
struct BatteryAlertActivity: Activity {
    let alert: BatteryAlert
    var duration: TimeInterval = 3
    var showsPercentage = true

    var displayDuration: TimeInterval { duration }

    var id: String {
        switch alert {
        case .charging: return "battery.charging"
        case .low: return "battery.low"
        }
    }

    // "100%" est plus large qu'une pochette.
    var closedWing: CGFloat { 50 }

    var closedView: AnyView {
        switch alert {
        case .charging(let level):
            return content(isCharging: true, color: BatteryIcon.green, level: level)
        case .low(let level):
            return content(isCharging: false, color: BatteryIcon.red, level: level)
        }
    }

    private func content(isCharging: Bool, color: Color, level: Int) -> AnyView {
        AnyView(
            HStack {
                // Le pourcentage s'affiche à droite, en couleur : la batterie reste sans chiffre.
                BatteryIcon(level: level, isCharging: isCharging, showsPercentage: false, height: 13, relief: true)
                Spacer()
                if showsPercentage {
                    Text("\(level)%")
                        .font(.system(size: 12, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(color)
                }
            }
        )
    }
}
