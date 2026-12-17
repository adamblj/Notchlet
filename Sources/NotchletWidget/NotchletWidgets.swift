import SwiftUI
import WidgetKit

/// Les widgets de Notchlet. Une extension ne peut avoir qu'un point d'entrée (`@main`) :
/// ce « bundle » les regroupe, et la galerie de widgets les propose chacun à part.
@main
struct NotchletWidgets: WidgetBundle {
    var body: some Widget {
        NowPlayingWidget()
        TimerWidget()
        ShelfWidget()
    }
}

/// Dossier où Notchlet écrit ce que les widgets affichent. Dans le bac à sable, le dossier personnel
/// pointe vers le conteneur du widget : on prend le vrai, celui autorisé dans Config/Widget.entitlements.
let widgetFolder: URL = {
    let home = getpwuid(getuid()).map { String(cString: $0.pointee.pw_dir) } ?? NSHomeDirectory()
    return URL(fileURLWithPath: home).appendingPathComponent("Library/Application Support/Notchlet/Widget")
}()

/// Ambre de l'accent par défaut de Notchlet.
let accent = Color(red: 1, green: 0.62, blue: 0.04)

/// Message des widgets sans rien à montrer.
struct WidgetPlaceholder: View {
    let symbol: String
    let title: LocalizedStringKey
    let hint: LocalizedStringKey

    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: symbol).font(.title2).foregroundStyle(accent)
            Text(title).font(.headline)
            Text(hint).font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
    }
}
