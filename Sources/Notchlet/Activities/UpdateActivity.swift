import SwiftUI

/// Activité brève : une nouvelle version de Notchlet est disponible. Elle n'apparaît qu'une
/// fois par version ; le lien de téléchargement est dans Réglages > À propos.
struct UpdateActivity: Activity {
    let version: String

    var id: String { "update.\(version)" }
    var displayDuration: TimeInterval { 5 }
    var closedWing: CGFloat { 56 }
    var closedView: AnyView {
        AnyView(HStack {
            Image(systemName: "arrow.down.circle.fill")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(NotchletStyle.accent)
            Spacer()
            Text("v" + version)
                .font(.system(size: 12, weight: .semibold))
                .monospacedDigit()
                .fixedSize()
        })
    }
    var closedFooter: AnyView? {
        AnyView(
            Text("Nouvelle version de Notchlet")
                .islandFooterStyle()
        )
    }
}
