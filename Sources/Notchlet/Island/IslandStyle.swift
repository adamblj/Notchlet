import AppKit
import SwiftUI

/// Apparence de l'île ouverte (quand le curseur est dessus). Fermée, elle reste noire pour se
/// confondre avec l'encoche.
enum IslandStyle: String, CaseIterable, Identifiable {
    /// Noir, teinté par la pochette selon le style de couleur de la musique.
    case black
    /// Fond de la couleur choisie.
    case solid
    /// Fond noir, bord lumineux de la couleur choisie.
    case neon
    /// Fond noir, bord arc-en-ciel qui tourne autour de l'île.
    case rainbow
    /// Verre dépoli : on devine ce qu'il y a derrière l'île.
    case glass

    var id: String { rawValue }

    var label: String {
        switch self {
        case .black: return String(localized: "Noir")
        case .solid: return String(localized: "Couleur")
        case .neon: return String(localized: "Néon")
        case .rainbow: return String(localized: "Multicolore")
        case .glass: return String(localized: "Verre")
        }
    }

    /// Les styles qui utilisent la couleur choisie.
    var usesColor: Bool { self == .solid || self == .neon }

    static let rainbowColors: [Color] = [.red, .orange, .yellow, .green, .cyan, .blue, .purple, .pink, .red]
}

/// Couleur enregistrée en texte "#RRGGBB" : `@AppStorage` ne sait pas stocker une `Color`.
enum IslandColor {
    static let defaultHex = "#FF9F0A"

    static func color(hex: String) -> Color {
        let digits = hex.hasPrefix("#") ? String(hex.dropFirst()) : hex
        guard digits.count == 6, let value = UInt32(digits, radix: 16) else { return color(hex: defaultHex) }
        return Color(.sRGB,
                     red: Double((value >> 16) & 0xFF) / 255,
                     green: Double((value >> 8) & 0xFF) / 255,
                     blue: Double(value & 0xFF) / 255)
    }

    static func hex(_ color: Color) -> String {
        guard let rgb = NSColor(color).usingColorSpace(.sRGB) else { return defaultHex }
        let channel = { (value: CGFloat) in Int((min(max(value, 0), 1) * 255).rounded()) }
        return String(format: "#%02X%02X%02X", channel(rgb.redComponent), channel(rgb.greenComponent), channel(rgb.blueComponent))
    }
}

/// Fond de l'île ouverte selon le style choisi.
struct IslandBackground: View {
    @ObservedObject var media: MediaManager
    let color: Color
    /// Forme de l'île : le Liquid Glass dessine ses reflets le long de ce contour.
    let shape: NotchShape
    /// Part du haut qui reste noire : autour de l'encoche physique, une autre couleur ferait
    /// apparaître sa découpe.
    let blackTop: CGFloat
    @AppStorage(SettingsKey.islandStyle) private var style = IslandStyle.black
    @AppStorage(SettingsKey.glassShade) private var glassShade = 0.25

    var body: some View {
        switch style {
        case .black, .neon, .rainbow:
            // Le haut reste noir : sinon la pochette floutée teinte les coins évasés de l'île, et
            // leurs pixels de bord ressortent en couleur au ras de l'écran.
            MusicBackground(media: media)
                .overlay {
                    LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: blackTop / 2),
                                           .init(color: .clear, location: blackTop)],
                                   startPoint: .top, endPoint: .bottom)
                }
        case .solid:
            LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: blackTop),
                                   .init(color: color, location: 1)],
                           startPoint: .top, endPoint: .bottom)
        case .glass:
            if #available(macOS 26, *) {
                // Le Liquid Glass de macOS 26 : réfraction de ce qu'il y a derrière, reflets sur le bord.
                // Le voile sombre réglable garde le texte lisible sur un fond d'écran clair.
                Color.clear
                    .glassEffect(.regular, in: shape)
                    .overlay { topShade(bottomOpacity: glassShade) }
            } else {
                ZStack {
                    BlurBehindWindow()
                    topShade(bottomOpacity: glassShade)
                }
            }
        }
    }

    /// Noir en haut autour de l'encoche, puis un voile sombre de plus en plus léger.
    private func topShade(bottomOpacity: Double) -> some View {
        LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: blackTop),
                               .init(color: .black.opacity(bottomOpacity), location: 1)],
                       startPoint: .top, endPoint: .bottom)
    }
}

/// Bord lumineux de l'île ouverte : néon ou arc-en-ciel animé. Il apparaît sous la hauteur de
/// l'encoche, pour ne pas tracer une ligne au ras du haut de l'écran.
struct IslandBorder<S: Shape>: View {
    let shape: S
    let color: Color
    /// Hauteur de l'encoche, en points.
    let notchHeight: CGFloat
    /// Faux quand l'île est fermée : l'arc-en-ciel cesse alors de tourner.
    var isActive = true
    /// Place laissée au halo autour de l'île : à appliquer en `.padding(-margin)` chez l'appelant.
    static var margin: CGFloat { 14 }
    @AppStorage(SettingsKey.islandStyle) private var style = IslandStyle.black
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            switch style {
            case .neon:
                glow(color)
            case .rainbow:
                // Un tour en 4 secondes. Avec « Réduire les animations », l'arc-en-ciel reste fixe.
                TimelineView(.animation(minimumInterval: 1 / 30, paused: reduceMotion || !isActive)) { context in
                    let turns = context.date.timeIntervalSinceReferenceDate / 4
                    glow(AngularGradient(colors: IslandStyle.rainbowColors, center: .center,
                                         angle: .degrees(turns.truncatingRemainder(dividingBy: 1) * 360)))
                }
            case .black, .solid, .glass:
                EmptyView()
            }
        }
        .padding(Self.margin)
        .mask {
            VStack(spacing: 0) {
                Color.clear.frame(height: Self.margin + notchHeight * 0.6)
                LinearGradient(colors: [.clear, .white], startPoint: .top, endPoint: .bottom)
                    .frame(height: notchHeight * 0.6)
                Color.white
            }
        }
        .allowsHitTesting(false)
    }

    /// Un trait net, doublé d'un halo flou.
    private func glow<Fill: ShapeStyle>(_ fill: Fill) -> some View {
        ZStack {
            shape.stroke(fill, lineWidth: 5).blur(radius: 6).opacity(0.9)
            shape.stroke(fill, lineWidth: 1.5)
        }
    }
}

/// Flou de ce qui se trouve derrière la fenêtre, comme les menus de macOS.
private struct BlurBehindWindow: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .hudWindow
        view.blendingMode = .behindWindow
        view.state = .active
        return view
    }

    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}

/// Fond d'un bouton de l'île ouverte : Liquid Glass avec le style Verre sous macOS 26, sinon un
/// voile blanc. `isVisible` faux : rien, par exemple pour un bouton de lecture hors survol.
struct IslandButtonBackground<S: Shape>: ViewModifier {
    let shape: S
    var opacity: Double = 0.1
    var isVisible = true
    @AppStorage(SettingsKey.islandStyle) private var style = IslandStyle.black

    func body(content: Content) -> some View {
        if #available(macOS 26, *), style == .glass {
            content.glassEffect(isVisible ? .regular.interactive() : .identity, in: shape)
        } else {
            content.background(shape.fill(Color.white.opacity(isVisible ? opacity : 0)))
        }
    }
}

extension View {
    func islandButtonBackground<S: Shape>(_ shape: S, opacity: Double = 0.1, isVisible: Bool = true) -> some View {
        modifier(IslandButtonBackground(shape: shape, opacity: opacity, isVisible: isVisible))
    }
}

/// Rebord dans le coin en bas à droite de l'île, visible avec Option : il montre qu'Option et
/// un glissement redimensionnent l'île. Liquid Glass sous macOS 26, voile blanc avant.
struct ResizeGrip: View {
    let topRadius: CGFloat
    let bottomRadius: CGFloat

    var body: some View {
        let shape = ResizeGripShape(topRadius: topRadius, bottomRadius: bottomRadius)
        Group {
            if #available(macOS 26, *) {
                Color.clear.glassEffect(.regular.tint(.white.opacity(0.35)), in: shape)
            } else {
                shape.fill(Color.white.opacity(0.55))
            }
        }
        .shadow(color: .black.opacity(0.5), radius: 2)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Trait épais qui longe le coin en bas à droite, un peu en retrait du bord. Même courbe que
/// NotchShape (courbe quadratique, côté droit en retrait de `topRadius`), décalée vers l'intérieur.
struct ResizeGripShape: Shape {
    var topRadius: CGFloat
    var bottomRadius: CGFloat
    var inset: CGFloat = 5
    var lineWidth: CGFloat = 4

    func path(in rect: CGRect) -> Path {
        let right = rect.maxX - topRadius - inset
        let bottom = rect.maxY - inset
        // Un coin presque droit (île fermée) donnerait un trait minuscule : on garde un minimum.
        let radius = max(bottomRadius - inset, 10)
        var corner = Path()
        corner.move(to: CGPoint(x: right, y: bottom - radius))
        corner.addQuadCurve(to: CGPoint(x: right - radius, y: bottom), control: CGPoint(x: right, y: bottom))
        // Les extrémités du coin, raccourcies, laissent une poignée bien dans l'arrondi.
        return corner.trimmedPath(from: 0.08, to: 0.92)
            .strokedPath(StrokeStyle(lineWidth: lineWidth, lineCap: .round))
    }
}
