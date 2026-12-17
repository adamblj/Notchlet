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

/// Réglages choisis dans la rubrique Widgets de Notchlet. Copie du type écrit par Notchlet (DeskWidgetFiles).
struct WidgetStyle: Codable {
    var accent: String
    var artworkBackground: Bool

    /// Relu à chaque dessin : quelques octets, et Notchlet redessine tous les widgets quand il change.
    static var current: WidgetStyle {
        (try? Data(contentsOf: widgetFolder.appendingPathComponent("style.json")))
            .flatMap { try? JSONDecoder().decode(WidgetStyle.self, from: $0) }
            ?? WidgetStyle(accent: "#FAA633", artworkBackground: true)
    }
}

/// Couleur d'accent de Notchlet ("#RRGGBB"), ambre si elle est illisible.
var accent: Color {
    let hex = WidgetStyle.current.accent.trimmingCharacters(in: CharacterSet(charactersIn: "#"))
    guard hex.count == 6, let value = UInt32(hex, radix: 16) else { return Color(red: 0.98, green: 0.65, blue: 0.2) }
    return Color(.sRGB, red: Double((value >> 16) & 0xFF) / 255, green: Double((value >> 8) & 0xFF) / 255,
                 blue: Double(value & 0xFF) / 255)
}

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
