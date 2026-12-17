import SwiftUI
import UniformTypeIdentifiers

/// Île ouverte : l'étagère. On y dépose des fichiers, puis on les ouvre ou les fait glisser ailleurs.
struct ShelfOpenView: View {
    @ObservedObject var shelf: ShelfManager
    let horizontalPadding: CGFloat
    let topPadding: CGFloat
    @State private var isTargeted = false

    var body: some View {
        HStack(spacing: 8) {
            shelfArea
            // AirDrop n'a rien à envoyer tant que l'étagère est vide : le bouton n'apparaît qu'ensuite.
            if !shelf.files.isEmpty {
                VStack(spacing: 6) {
                    AirDropTile(shelf: shelf)
                    ClearShelfButton(shelf: shelf)
                }
                .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.8), value: shelf.files.isEmpty)
        .padding(.horizontal, horizontalPadding)
        .padding(.top, topPadding)
        .padding(.bottom, 16)
    }

    private var shelfArea: some View {
        Group {
            if shelf.files.isEmpty {
                VStack(spacing: 6) {
                    Image(systemName: "tray.and.arrow.down.fill")
                        .font(.system(size: 22))
                        .foregroundStyle(.white.opacity(0.5))
                    Text("Dépose des fichiers, du texte ou un lien")
                        .font(.system(size: 12))
                        .foregroundStyle(.white.opacity(0.6))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(shelf.files, id: \.self) { url in
                            ShelfItem(shelf: shelf, url: url)
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color.white.opacity(isTargeted ? 0.12 : 0.04))
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(isTargeted ? NotchletStyle.accent : Color.white.opacity(0.12), lineWidth: isTargeted ? 2 : 1)
                )
        )
        .onDrop(of: [.fileURL, .url, .plainText], isTargeted: $isTargeted) { providers in
            for provider in providers {
                if provider.canLoadObject(ofClass: URL.self) {
                    _ = provider.loadObject(ofClass: URL.self) { url, _ in
                        guard let url else { return }
                        Task { @MainActor in url.isFileURL ? shelf.add(url) : shelf.addText(url.absoluteString) }
                    }
                } else {
                    _ = provider.loadObject(ofClass: String.self) { text, _ in
                        guard let text else { return }
                        Task { @MainActor in shelf.addText(text) }
                    }
                }
            }
            return !providers.isEmpty
        }
    }
}

/// Bouton AirDrop à droite de l'étagère : un clic envoie tout ce qui est sur l'étagère.
/// Au survol, il s'éclaire et la flèche devient une main, pour montrer qu'on peut cliquer.
private struct AirDropTile: View {
    @ObservedObject var shelf: ShelfManager
    @State private var isHovering = false

    var body: some View {
        Button { shelf.airDrop(shelf.files) } label: {
            VStack(spacing: 5) {
                Image(systemName: "dot.radiowaves.left.and.right")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(isHovering ? NotchletStyle.accent : .white.opacity(0.8))
                    .scaleEffect(isHovering ? 1.12 : 1)
                Text("AirDrop")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.white.opacity(isHovering ? 0.95 : 0.7))
            }
            .frame(width: 64)
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(AirDropTileStyle(isHovering: isHovering))
        .onHover { hovering in
            let wasHovering = isHovering
            isHovering = hovering
            // L'île ne devient jamais fenêtre active : on change le curseur nous-mêmes.
            if isHovering && !wasHovering { NSCursor.pointingHand.push() }
            if !isHovering && wasHovering { NSCursor.pop() }
        }
        // Le bouton disparaît quand on retire le dernier fichier : on rend la flèche.
        .onDisappear { if isHovering { NSCursor.pop() } }
        .animation(.spring(response: 0.25, dampingFraction: 0.7), value: isHovering)
        .help("Envoyer l'étagère par AirDrop")
    }
}

/// Fond de la tuile : clair au survol, plus sombre et légèrement enfoncé pendant le clic.
private struct AirDropTileStyle: ButtonStyle {
    let isHovering: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(isHovering ? NotchletStyle.accent.opacity(configuration.isPressed ? 0.28 : 0.16)
                                     : Color.white.opacity(0.04))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(isHovering ? NotchletStyle.accent : Color.white.opacity(0.12),
                                    lineWidth: isHovering ? 1.5 : 1)
                    )
            )
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
    }
}

private struct ShelfItem: View {
    @ObservedObject var shelf: ShelfManager
    let url: URL
    @State private var isHovering = false
    @State private var thumbnail: NSImage?

    var body: some View {
        VStack(spacing: 3) {
            Image(nsImage: thumbnail ?? shelf.icon(for: url))
                .resizable()
                .scaledToFit()
                .frame(width: 44, height: 44)
                .task(id: url) { thumbnail = await shelf.thumbnail(for: url, size: CGSize(width: 44, height: 44)) }
            Text(url.lastPathComponent)
                .font(.system(size: 10))
                .lineLimit(1)
                .truncationMode(.middle)
                .frame(width: 64)
        }
        .padding(6)
        .overlay(alignment: .topTrailing) {
            if isHovering {
                Button {
                    shelf.remove(url)
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 14))
                        .foregroundStyle(.white, .black.opacity(0.7))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Retirer \(url.lastPathComponent) de l'étagère")
            }
        }
        .contentShape(Rectangle())
        .onHover { isHovering = $0 }
        .onTapGesture(count: 2) { shelf.open(url) }
        .contextMenu {
            Button("Ouvrir") { shelf.open(url) }
            Button("Afficher dans le Finder") { shelf.reveal(url) }
            // `ShareLink` affiche les services de partage du système : AirDrop, Messages, Mail…
            ShareLink(item: url)
            if ShelfManager.isImage(url) {
                Menu("Actions rapides") {
                    Button("Copier l'image") { shelf.copyImage(url) }
                    Divider()
                    Button("Convertir en JPEG") { shelf.apply(.jpeg, to: url) }
                    Button("Convertir en PNG") { shelf.apply(.png, to: url) }
                    Button("Réduire de moitié") { shelf.apply(.half, to: url) }
                }
            }
            Divider()
            Button("Retirer de l'étagère") { shelf.remove(url) }
        }
        .onDrag { NSItemProvider(contentsOf: url) ?? NSItemProvider() }
    }
}

/// « Vider » sous AirDrop. Au survol, il passe au rouge et grossit un peu : c'est une action
/// qui retire tout, on la signale.
private struct ClearShelfButton: View {
    @ObservedObject var shelf: ShelfManager
    @State private var isHovering = false

    var body: some View {
        Button { shelf.removeAll() } label: {
            Label("Vider", systemImage: isHovering ? "trash.fill" : "trash")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(isHovering ? Color.white : .white.opacity(0.75))
                .frame(width: 64, height: 24)
                .background(RoundedRectangle(cornerRadius: 8).fill(isHovering ? Color.red : .white.opacity(0.1)))
                .scaleEffect(isHovering ? 1.06 : 1)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering in
            let wasHovering = isHovering
            isHovering = hovering
            // Comme AirDrop : l'île n'est jamais fenêtre active, on change le curseur nous-mêmes.
            if isHovering && !wasHovering { NSCursor.pointingHand.push() }
            if !isHovering && wasHovering { NSCursor.pop() }
        }
        // Le bouton disparaît avec le dernier élément : on rend la flèche.
        .onDisappear { if isHovering { NSCursor.pop() } }
        .animation(.spring(response: 0.25, dampingFraction: 0.7), value: isHovering)
        .help("Retirer tous les éléments de l'étagère")
    }
}
