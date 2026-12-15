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
            AirDropTile(shelf: shelf)
        }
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

/// Zone AirDrop à droite de l'étagère : y déposer des fichiers ou un lien ouvre directement
/// le choix du destinataire. Un clic envoie tout ce qui est sur l'étagère.
private struct AirDropTile: View {
    @ObservedObject var shelf: ShelfManager
    @State private var isTargeted = false

    var body: some View {
        Button { shelf.airDrop(shelf.files) } label: {
            VStack(spacing: 5) {
                Image(systemName: "dot.radiowaves.left.and.right")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(isTargeted ? NotchletStyle.accent : .white.opacity(0.8))
                    .scaleEffect(isTargeted ? 1.15 : 1)
                Text("AirDrop")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.white.opacity(0.7))
            }
            .frame(width: 64)
            .frame(maxHeight: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(isTargeted ? NotchletStyle.accent.opacity(0.18) : Color.white.opacity(0.04))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(isTargeted ? NotchletStyle.accent : Color.white.opacity(0.12),
                                    lineWidth: isTargeted ? 2 : 1)
                    )
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .animation(.spring(response: 0.25, dampingFraction: 0.7), value: isTargeted)
        .help(shelf.files.isEmpty ? "Dépose des fichiers ici pour les envoyer par AirDrop"
                                  : "Envoyer l'étagère par AirDrop")
        .onDrop(of: [.fileURL, .url], isTargeted: $isTargeted) { providers in
            Task { @MainActor in
                var urls: [URL] = []
                for provider in providers {
                    if let url = await Self.loadURL(from: provider) { urls.append(url) }
                }
                shelf.airDrop(urls)
            }
            return !providers.isEmpty
        }
    }

    private static func loadURL(from provider: NSItemProvider) async -> URL? {
        await withCheckedContinuation { continuation in
            _ = provider.loadObject(ofClass: URL.self) { url, _ in continuation.resume(returning: url) }
        }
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
