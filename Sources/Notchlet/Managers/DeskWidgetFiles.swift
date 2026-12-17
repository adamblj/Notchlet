import AppKit
import WidgetKit

/// Ce que le widget « Minuteur » affiche. Le widget en a sa propre copie (Sources/NotchletWidget).
struct TimerSnapshot: Codable, Equatable {
    static let kind = "Timer"
    /// Fin prévue pendant le décompte, temps restant figé en pause : l'un ou l'autre.
    var endDate: Date?
    var pausedRemaining: TimeInterval?
    var total: TimeInterval
}

/// Ce que le widget « Étagère » affiche : les derniers fichiers, du plus récent au plus ancien.
struct ShelfSnapshot: Codable, Equatable {
    static let kind = "Shelf"
    static let maxFiles = 4
    /// Nombre total de fichiers, y compris ceux que le widget n'a pas la place de montrer.
    var count: Int
    var files: [File]

    struct File: Codable, Equatable {
        var name: String
        /// Nom de l'aperçu PNG dans le dossier `shelf`, s'il a pu être fait.
        var image: String?
    }
}

/// Réglages communs aux widgets, choisis dans la rubrique Widgets.
struct WidgetStyle: Codable, Equatable {
    /// Couleur d'accent de Notchlet, en "#RRGGBB".
    var accent: String
    var artworkBackground: Bool
}

/// Écrit les fichiers des widgets « Minuteur » et « Étagère », dans le dossier que lit déjà
/// le widget « Lecture en cours » (voir NowPlayingWidgetWriter). Ils changent rarement, sur
/// une action de l'utilisateur : on écrit tout de suite, sans attendre.
@MainActor
enum DeskWidgetFiles {
    /// `kind` nil : tous les widgets de Notchlet sont redessinés.
    static func write<Value: Encodable>(_ value: Value?, to name: String, kind: String?,
                                        folder: URL = NowPlayingWidgetWriter.defaultFolder) {
        let file = folder.appendingPathComponent(name)
        if let value, let data = try? JSONEncoder().encode(value) {
            try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try? data.write(to: file, options: .atomic)
        } else {
            try? FileManager.default.removeItem(at: file)
        }
        if let kind { WidgetCenter.shared.reloadTimelines(ofKind: kind) } else { WidgetCenter.shared.reloadAllTimelines() }
    }

    /// Remplace les aperçus et la liste de l'étagère. Étagère vide : tout est effacé.
    static func writeShelf(names: [String], images: [Data?], count: Int,
                           folder: URL = NowPlayingWidgetWriter.defaultFolder) {
        let imageFolder = folder.appendingPathComponent("shelf", isDirectory: true)
        try? FileManager.default.removeItem(at: imageFolder)
        guard count > 0 else { return write(ShelfSnapshot?.none, to: "shelf.json", kind: ShelfSnapshot.kind, folder: folder) }
        try? FileManager.default.createDirectory(at: imageFolder, withIntermediateDirectories: true)
        var files: [ShelfSnapshot.File] = []
        for (index, name) in names.enumerated() {
            var image: String?
            if index < images.count, let data = images[index],
               (try? data.write(to: imageFolder.appendingPathComponent("\(index).png"))) != nil {
                image = "\(index).png"
            }
            files.append(.init(name: name, image: image))
        }
        write(ShelfSnapshot(count: count, files: files), to: "shelf.json", kind: ShelfSnapshot.kind, folder: folder)
    }

    /// Dessine l'image dans un carré de `side` pixels, proportions gardées, et la rend en PNG.
    static func png(_ image: NSImage, side: Int) -> Data? {
        guard image.size.width > 0, image.size.height > 0,
              let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side,
                                            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)
        else { return nil }
        let scale = CGFloat(side) / max(image.size.width, image.size.height)
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let rect = CGRect(x: (CGFloat(side) - size.width) / 2, y: (CGFloat(side) - size.height) / 2,
                          width: size.width, height: size.height)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        image.draw(in: rect)
        NSGraphicsContext.restoreGraphicsState()
        return bitmap.representation(using: .png, properties: [:])
    }
}
