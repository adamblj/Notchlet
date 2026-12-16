import SwiftUI

/// Activité brève : une app allume ou éteint la caméra.
struct CameraActivity: Activity {
    let isOn: Bool

    var id: String { "camera" }
    var closedWing: CGFloat { 44 }

    var closedView: AnyView {
        AnyView(
            HStack {
                // Vert, comme le voyant de la caméra et le point de la barre des menus.
                Image(systemName: isOn ? "video.fill" : "video.slash.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(isOn ? Color.green : Color.white.opacity(0.6))
                Spacer()
                if isOn {
                    Circle().fill(Color.green).frame(width: 7, height: 7)
                }
            }
        )
    }

    var closedFooter: AnyView? {
        AnyView(
            Text(isOn ? "Caméra activée" : "Caméra désactivée")
                .islandFooterStyle()
                .padding(.horizontal, 16)
        )
    }
}
