import SwiftUI

/// Apparence de la musique dans l'île. `String` permet de l'enregistrer avec `@AppStorage`.
enum MusicColorStyle: String, CaseIterable, Identifiable {
    case artwork, colored, gradient, monochrome

    var id: String { rawValue }

    var label: String {
        switch self {
        case .artwork: return String(localized: "Pochette")
        case .colored: return String(localized: "Coloré")
        case .gradient: return String(localized: "Dégradé")
        case .monochrome: return String(localized: "Monochrome")
        }
    }

    func accent(from color: NSColor?) -> Color {
        guard self != .monochrome else { return .white }
        return color.map(Color.init(nsColor:)) ?? .green
    }
}

/// Bouton placé à gauche des commandes de lecture.
enum MusicSideButton: String, CaseIterable, Identifiable {
    case shuffle, repeatTrack, favorite

    var id: String { rawValue }

    var label: String {
        switch self {
        case .shuffle: return String(localized: "Aléatoire")
        case .repeatTrack: return String(localized: "Répétition")
        case .favorite: return String(localized: "Favoris")
        }
    }

    var symbol: String {
        switch self {
        case .shuffle: return "shuffle"
        case .repeatTrack: return "repeat"
        case .favorite: return "heart"
        }
    }
}

/// Pochette du morceau, ou icône de l'app quand elle n'est pas disponible.
struct ArtworkImage: View {
    @ObservedObject var media: MediaManager
    let size: CGFloat
    let cornerRadius: CGFloat
    @AppStorage(SettingsKey.musicColorStyle) private var style = MusicColorStyle.artwork
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        // Chaque nouvelle pochette est une nouvelle vue : SwiftUI anime l'ancienne qui part
        // et la nouvelle qui arrive.
        ZStack {
            content
                .id(media.artwork.map(ObjectIdentifier.init))
                .transition(transition)
        }
        .frame(width: size, height: size)
        .clipped()
        .animation(.spring(response: 0.45, dampingFraction: 0.82), value: media.artwork.map(ObjectIdentifier.init))
    }

    @ViewBuilder private var content: some View {
        if let artwork = media.artwork {
            // Remplit le carré : une miniature de vidéo, plus large, est recadrée au centre.
            Image(nsImage: artwork)
                .resizable()
                .scaledToFill()
                .frame(width: size, height: size)
                .grayscale(style == .monochrome ? 1 : 0)
                .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
        } else if let id = media.track?.bundleID, let icon = media.icon(for: id) {
            Image(nsImage: icon).resizable()
        } else {
            Image(systemName: "music.note")
        }
    }

    /// Glisse dans le sens du saut, ou un simple fondu si « Réduire les animations » est activé.
    private var transition: AnyTransition {
        guard !reduceMotion else { return .opacity }
        let backward = media.artworkSlidesBackward
        return .asymmetric(
            insertion: .move(edge: backward ? .leading : .trailing).combined(with: .opacity),
            removal: .move(edge: backward ? .trailing : .leading).combined(with: .opacity)
        )
    }
}

/// Fond de l'île ouverte. Il reste noir en haut : autour de l'encoche physique,
/// une autre couleur ferait apparaître sa découpe.
struct MusicBackground: View {
    @ObservedObject var media: MediaManager
    @AppStorage(SettingsKey.musicColorStyle) private var style = MusicColorStyle.artwork
    @AppStorage(SettingsKey.musicAnimatedBackground) private var animated = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var fadeFromBlack: LinearGradient {
        LinearGradient(colors: [.black, .black.opacity(0.45)], startPoint: .top, endPoint: .bottom)
    }

    // Le noir fixe la taille : la pochette en mode « remplir » déborde, et dans une `ZStack` elle
    // agrandirait aussi les dégradés, dont le haut noir finirait au-dessus de l'île, invisible.
    var body: some View {
        Color.black
            .overlay {
                if media.track != nil {
                    switch style {
                    case .artwork:
                        if let artwork = media.artwork {
                            if animated {
                                AnimatedArtwork(artwork: artwork, isPlaying: media.isPlaying && !reduceMotion)
                            } else {
                                Image(nsImage: artwork)
                                    .resizable()
                                    .scaledToFill()
                                    .blur(radius: 30)
                            }
                        }
                    case .gradient:
                        style.accent(from: media.accentColor).opacity(0.7)
                    case .colored, .monochrome:
                        EmptyView()
                    }
                }
            }
            .overlay {
                if media.track != nil, style == .gradient || (style == .artwork && media.artwork != nil) {
                    fadeFromBlack
                }
            }
            .clipped()
    }
}

/// Pochette floutée qui bouge lentement, comme un fond de lecteur vivant : deux copies agrandies
/// tournent en sens inverse et dérivent, leurs couleurs se mélangent. Le mouvement s'arrête en
/// pause (et avec « Réduire les animations ») ; la vue n'existe qu'île ouverte.
private struct AnimatedArtwork: View {
    let artwork: NSImage
    let isPlaying: Bool

    var body: some View {
        // 20 images par seconde suffisent pour un mouvement aussi lent.
        TimelineView(.animation(minimumInterval: 1 / 20, paused: !isPlaying)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            GeometryReader { proxy in
                let side = max(proxy.size.width, proxy.size.height) * 1.4
                ZStack {
                    layer(side: side)
                        .rotationEffect(.degrees(t * 6))
                        .offset(x: cos(t / 5) * side * 0.12, y: sin(t / 7) * side * 0.08)
                    layer(side: side)
                        .rotationEffect(.degrees(-t * 4 + 90))
                        .offset(x: sin(t / 6) * side * 0.15, y: cos(t / 4) * side * 0.1)
                        .opacity(0.7)
                        .blendMode(.plusLighter)
                }
                .frame(width: proxy.size.width, height: proxy.size.height)
            }
        }
        .blur(radius: 30)
        .saturation(1.3)
        .clipped()
    }

    private func layer(side: CGFloat) -> some View {
        Image(nsImage: artwork)
            .resizable()
            .scaledToFill()
            .frame(width: side, height: side)
    }
}
