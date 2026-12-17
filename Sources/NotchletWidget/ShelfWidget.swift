import AppKit
import SwiftUI
import WidgetKit

/// Copie du type écrit par Notchlet (DeskWidgetFiles) : les deux cibles ne partagent pas de code.
struct ShelfSnapshot: Codable {
    var count: Int
    var files: [File]

    struct File: Codable {
        var name: String
        var image: String?
    }
}

struct ShelfEntry: TimelineEntry {
    let date: Date
    let count: Int
    let files: [(name: String, image: NSImage?)]

    /// Le widget ne lit pas les fichiers de l'étagère (bac à sable) : Notchlet lui prépare leurs aperçus.
    static func read() -> ShelfEntry {
        let snapshot = (try? Data(contentsOf: widgetFolder.appendingPathComponent("shelf.json")))
            .flatMap { try? JSONDecoder().decode(ShelfSnapshot.self, from: $0) }
        let images = widgetFolder.appendingPathComponent("shelf", isDirectory: true)
        let files = (snapshot?.files ?? []).map { file in
            (name: file.name, image: file.image.flatMap { NSImage(contentsOf: images.appendingPathComponent($0)) })
        }
        return ShelfEntry(date: .now, count: snapshot?.count ?? 0, files: files)
    }
}

struct ShelfProvider: TimelineProvider {
    func placeholder(in context: Context) -> ShelfEntry {
        ShelfEntry(date: .now, count: 2, files: [("Rapport.pdf", nil), ("Photo.jpg", nil)])
    }

    func getSnapshot(in context: Context, completion: @escaping (ShelfEntry) -> Void) {
        completion(.read())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<ShelfEntry>) -> Void) {
        completion(Timeline(entries: [.read()], policy: .never))
    }
}

struct ShelfView: View {
    @Environment(\.widgetFamily) private var family
    let entry: ShelfEntry

    var body: some View {
        Group {
            if entry.files.isEmpty {
                WidgetPlaceholder(symbol: "tray", title: "Étagère vide", hint: "Déposez des fichiers sur l'île")
            } else {
                VStack(alignment: .leading, spacing: 10) {
                    header
                    if family == .systemMedium { row } else { grid }
                }
            }
        }
        .containerBackground(for: .widget) {
            LinearGradient(colors: [Color(white: 0.16), .black], startPoint: .top, endPoint: .bottom)
        }
        .environment(\.colorScheme, .dark)
    }

    private var header: some View {
        HStack {
            Label("Étagère", systemImage: "tray.full.fill")
                .font(.headline).labelStyle(.titleAndIcon).foregroundStyle(.primary)
                .symbolRenderingMode(.palette).foregroundStyle(accent, .primary)
            Spacer()
            Text("\(entry.count)")
                .font(.caption.weight(.bold).monospacedDigit()).foregroundStyle(.black)
                .padding(.horizontal, 7).padding(.vertical, 2)
                .background(accent, in: Capsule())
                .accessibilityLabel("\(entry.count) fichiers")
        }
    }

    /// Petit format : les aperçus seuls, deux par ligne.
    private var grid: some View {
        let files = Array(entry.files.prefix(4))
        return VStack(spacing: 8) {
            ForEach(Array(stride(from: 0, to: files.count, by: 2)), id: \.self) { start in
                HStack(spacing: 8) {
                    ForEach(start..<min(start + 2, files.count), id: \.self) { thumbnail(files[$0]) }
                    if start + 1 >= files.count { Color.clear.aspectRatio(1, contentMode: .fit) }
                }
            }
        }
    }

    /// Moyen format : une ligne d'aperçus avec leur nom.
    private var row: some View {
        HStack(alignment: .top, spacing: 10) {
            ForEach(Array(entry.files.prefix(4).enumerated()), id: \.offset) { _, file in
                VStack(spacing: 4) {
                    thumbnail(file)
                    Text(file.name).font(.caption2).foregroundStyle(.secondary)
                        .lineLimit(1).truncationMode(.middle)
                }
                .frame(maxWidth: .infinity)
            }
            ForEach(entry.files.count..<4, id: \.self) { _ in Color.clear.frame(maxWidth: .infinity) }
        }
    }

    private func thumbnail(_ file: (name: String, image: NSImage?)) -> some View {
        Group {
            if let image = file.image {
                Image(nsImage: image).resizable().aspectRatio(contentMode: .fit)
            } else {
                Image(systemName: "doc").font(.title2).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .aspectRatio(1, contentMode: .fit)
        .padding(4)
        .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .accessibilityLabel(file.name)
    }
}

struct ShelfWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "Shelf", provider: ShelfProvider()) { entry in
            ShelfView(entry: entry)
        }
        .configurationDisplayName("Étagère")
        .description("Les derniers fichiers déposés sur l'île de Notchlet.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}
