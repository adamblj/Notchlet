import SwiftUI

/// Activité brève : un appareil Bluetooth vient de se connecter.
struct BluetoothActivity: Activity {
    let deviceName: String
    let battery: BluetoothBattery
    let minorType: String?
    var duration: TimeInterval = 4

    var id: String { "bluetooth.\(deviceName)" }
    var displayDuration: TimeInterval { duration }
    var closedWing: CGFloat { 50 }

    var closedView: AnyView {
        AnyView(
            HStack {
                BouncingSymbol(name: Self.symbol(name: deviceName, minorType: minorType))
                Spacer()
                if let level = battery.displayed {
                    BatteryRing(level: level)
                }
            }
        )
    }

    var closedFooter: AnyView? {
        AnyView(
            Text(deviceName)
                .islandFooterStyle()
                .padding(.horizontal, 16)
        )
    }

    /// shortcut: le modèle est déduit du nom ; des AirPods renommés sans « AirPods » auront
    /// l'icône générique du casque. À remplacer par les identifiants de produit au besoin.
    static func symbol(name: String, minorType: String?) -> String {
        let lowercased = name.lowercased()
        if lowercased.contains("airpods") {
            if lowercased.contains("max") { return "airpodsmax" }
            return lowercased.contains("pro") ? "airpodspro" : "airpods"
        }
        // Appareils Apple proches, reconnus à leur nom par défaut (« iPhone de… », « MacBook Pro… »).
        if lowercased.contains("iphone") { return "iphone" }
        if lowercased.contains("ipad") { return "ipad" }
        if lowercased.contains("watch") { return "applewatch" }
        if lowercased.contains("macbook") { return "laptopcomputer" }
        if ["imac", "mac mini", "mac studio", "mac pro"].contains(where: lowercased.contains) { return "desktopcomputer" }
        switch minorType {
        case "Headphones", "Headset": return "headphones"
        case "Speaker": return "hifispeaker.fill"
        case "Keyboard": return "keyboard.fill"
        case "Mouse": return "computermouse.fill"
        default: return bluetoothLogo
        }
    }

    /// Pas un SF Symbol : Apple n'en fournit pas pour Bluetooth. Ce nom désigne le logo dessiné
    /// par `BluetoothLogo`.
    static let bluetoothLogo = "notchlet.bluetooth"
}

/// Le logo Bluetooth, dessiné d'un seul trait comme dans la barre des menus.
struct BluetoothLogo: Shape {
    func path(in rect: CGRect) -> Path {
        let point = { (x: CGFloat, y: CGFloat) in CGPoint(x: rect.minX + x * rect.width, y: rect.minY + y * rect.height) }
        var path = Path()
        // `addLines` commence par se placer sur son premier point.
        path.addLines([point(0, 0.27), point(1, 0.73), point(0.5, 1), point(0.5, 0), point(1, 0.27), point(0, 0.73)])
        return path
    }
}

/// Icône en relief qui arrive avec un rebond : elle pivote d'un quart de tour vers l'avant, puis
/// un reflet la traverse. Tout est dessiné ici, à partir des symboles SF : aucune image ni vidéo.
private struct BouncingSymbol: View {
    let name: String
    @State private var isVisible = false
    @State private var shine: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        DeviceIcon(name: name, shine: shine)
            // Avec « Réduire les animations », l'icône apparaît sans pivoter ni briller.
            .rotation3DEffect(.degrees(isVisible || reduceMotion ? 0 : -75), axis: (x: 0, y: 1, z: 0), perspective: 0.5)
            .scaleEffect(isVisible ? 1 : 0.3)
            .opacity(isVisible ? 1 : 0)
            .onAppear {
                withAnimation(.spring(response: 0.45, dampingFraction: 0.55)) { isVisible = true }
                guard !reduceMotion else { return }
                withAnimation(.easeInOut(duration: 0.7).delay(0.3)) { shine = 1 }
            }
    }
}

/// Symbole d'appareil en relief, immobile : dégradé métallique, volume hiérarchique, ombre portée
/// et reflet placé selon `shine`.
struct DeviceIcon: View {
    let name: String
    /// Position du reflet, de 0 (avant l'icône) à 1 (après).
    var shine: CGFloat = 0
    /// Couleur du métal, par exemple l'accent quand le bouton est actif. `nil` : argent.
    var tint: Color?

    /// Métal brossé : clair en haut, plus sombre en bas, comme éclairé par-dessus.
    private static let metal = LinearGradient(colors: [Color(white: 0.85), Color(white: 0.5)], startPoint: .top, endPoint: .bottom)
    private static let bluetoothBlue = LinearGradient(colors: [Color(red: 0.5, green: 0.78, blue: 1), Color(red: 0.04, green: 0.45, blue: 1)],
                                                      startPoint: .top, endPoint: .bottom)

    var body: some View {
        icon
            .overlay { reflection }
            // Le reflet ne déborde pas de la forme de l'icône.
            .mask { icon }
            .shadow(color: .black.opacity(0.7), radius: 1.5, x: 0, y: 1.5)
    }

    /// Bande claire en biais, qui glisse de gauche à droite. Les icônes font moins de 30 points
    /// de large : partie de -30, elle traverse toute l'icône pour finir à +30.
    private var reflection: some View {
        LinearGradient(colors: [.clear, .white, .clear], startPoint: .leading, endPoint: .trailing)
            .frame(width: 10, height: 44)
            .rotationEffect(.degrees(20))
            .offset(x: -30 + 60 * shine)
            .allowsHitTesting(false)
    }

    @ViewBuilder private var icon: some View {
        if name == BluetoothActivity.bluetoothLogo {
            BluetoothLogo()
                .stroke(Self.bluetoothBlue, style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
                .frame(width: 10, height: 16)
        } else {
            // Hiérarchique : les parties secondaires (tiges, coussinets) sont un peu plus sombres,
            // ce qui donne du volume au symbole.
            Image(systemName: name)
                .symbolRenderingMode(.hierarchical)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(tint.map { LinearGradient(colors: [$0, $0.opacity(0.7)], startPoint: .top, endPoint: .bottom) } ?? Self.metal)
        }
    }
}

/// Anneau de batterie : il se remplit jusqu'au niveau de l'appareil, en vert, ou en rouge à 20 % et moins.
private struct BatteryRing: View {
    let level: Int
    @State private var fill: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let color = level <= 20 ? Color.red : Color.green
        ZStack {
            Circle().stroke(color.opacity(0.25), lineWidth: 3)
            Circle()
                .trim(from: 0, to: fill)
                .stroke(color, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .frame(width: 18, height: 18)
        .onAppear {
            let target = CGFloat(min(max(level, 0), 100)) / 100
            // L'anneau se remplit juste après l'arrivée de l'icône.
            withAnimation(reduceMotion ? nil : .easeOut(duration: 0.6).delay(0.2)) { fill = target }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Batterie : \(level) %"))
    }
}
