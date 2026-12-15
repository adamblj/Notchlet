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

    private var fadeFromBlack: LinearGradient {
        LinearGradient(colors: [.black, .black.opacity(0.45)], startPoint: .top, endPoint: .bottom)
    }

    var body: some View {
        ZStack {
            Color.black
            if media.track != nil {
                switch style {
                case .artwork:
                    if let artwork = media.artwork {
                        Image(nsImage: artwork)
                            .resizable()
                            .scaledToFill()
                            .blur(radius: 30)
                        fadeFromBlack
                    }
                case .gradient:
                    style.accent(from: media.accentColor).opacity(0.7)
                    fadeFromBlack
                case .colored, .monochrome:
                    EmptyView()
                }
            }
        }
    }
}
