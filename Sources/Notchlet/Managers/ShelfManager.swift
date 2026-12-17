import AppKit
import ImageIO
import QuickLookThumbnailing
import UniformTypeIdentifiers

/// Étagère : des raccourcis vers des fichiers, gardés le temps de la session.
/// Les fichiers restent à leur place : les retirer de l'étagère ne les supprime jamais.
@MainActor
final class ShelfManager: NSObject, ObservableObject {
    @Published private(set) var files: [URL] = [] { didSet { onFilesChanged?() } }
    /// Appelé à chaque ajout ou retrait (pour le widget de bureau).
    var onFilesChanged: (@MainActor () -> Void)?

    /// Appelé quand une nouvelle capture d'écran arrive sur l'étagère.
    var onScreenshot: ((URL) -> Void)?

    /// Surveille le dossier des captures. Le système prévient à chaque changement du dossier,
    /// sans qu'on ait à le relire en boucle.
    private var folderSource: DispatchSourceFileSystemObject?
    /// Captures déjà traitées : les retirer de l'étagère ne doit pas les y remettre.
    private var handledScreenshots: Set<URL> = []

    func add(_ url: URL) {
        guard url.isFileURL, !files.contains(url) else { return }
        files.append(url)
    }

    /// Un texte ou un lien déposé devient un petit fichier (.txt ou .webloc) : on peut alors
    /// l'ouvrir, le partager ou le faire glisser ailleurs comme les autres éléments.
    func addText(_ text: String) {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("Notchlet-etagere", isDirectory: true)
        if let url = Self.writeClip(text, into: folder) { add(url) }
    }

    nonisolated static func writeClip(_ text: String, into folder: URL) -> URL? {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty,
              (try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)) != nil
        else { return nil }
        let name: String
        let data: Data?
        if let link = URL(string: text), let host = link.host, ["http", "https"].contains(link.scheme?.lowercased()),
           !text.contains(where: \.isWhitespace) {
            // Le format des raccourcis web du Finder : un double clic ouvre le lien.
            name = host + ".webloc"
            data = try? PropertyListSerialization.data(fromPropertyList: ["URL": link.absoluteString], format: .xml, options: 0)
        } else {
            let firstLine = text.prefix { !$0.isNewline }.prefix(30)
            name = firstLine.trimmingCharacters(in: .whitespaces) + ".txt"
            data = text.data(using: .utf8)
        }
        // « / » et « : » sont interdits dans un nom de fichier.
        let safeName = String(name.map { "/:".contains($0) ? "-" : $0 })
        let url = uniqueURL(folder.appendingPathComponent(safeName))
        guard let data, (try? data.write(to: url)) != nil else { return nil }
        return url
    }

    func remove(_ url: URL) {
        files.removeAll { $0 == url }
    }

    /// Vide l'étagère. Les fichiers restent où ils sont : l'étagère ne garde que des raccourcis.
    func removeAll() {
        files.removeAll()
    }

    func open(_ url: URL) {
        NSWorkspace.shared.open(url)
    }

    /// Ouvre directement le choix du destinataire AirDrop, sans passer par le menu Partager.
    /// `NSSharingService` est l'API publique du partage : aucune permission à demander.
    func airDrop(_ urls: [URL]) {
        let service = NSSharingService(named: .sendViaAirDrop)
        guard !urls.isEmpty, let service, service.canPerform(withItems: urls)
        else {
            // AirDrop coupé, ou rien de partageable : macOS ne propose rien.
            NSSound.beep()
            return
        }
        // AirDrop ne s'affiche que s'il a une fenêtre d'ancrage. L'île, panneau qui ne devient jamais
        // fenêtre principale, ne convient pas : on lui prête une fenêtre invisible au centre de l'écran.
        let anchor = airDropAnchor ?? NSWindow(contentRect: NSRect(x: 0, y: 0, width: 360, height: 260),
                                               styleMask: [.titled], backing: .buffered, defer: false)
        anchor.isReleasedWhenClosed = false
        anchor.alphaValue = 0
        anchor.ignoresMouseEvents = true
        anchor.center()
        anchor.orderFrontRegardless()
        airDropAnchor = anchor
        service.delegate = self
        airDropService = service   // gardé en vie le temps de l'envoi
        // La fenêtre d'AirDrop appartient à Notchlet : sans activation, elle resterait derrière.
        NSApp.activate(ignoringOtherApps: true)
        service.perform(withItems: urls)
    }

    private var airDropAnchor: NSWindow?
    private var airDropService: NSSharingService?

    private func endAirDrop() {
        airDropAnchor?.orderOut(nil)
        airDropService = nil
    }

    func reveal(_ url: URL) {
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    func icon(for url: URL) -> NSImage {
        NSWorkspace.shared.icon(forFile: url.path)
    }

    /// Aperçu du contenu (image, PDF, vidéo…) par Quick Look, comme dans le Finder.
    /// `nil` pour un fichier sans aperçu : on garde alors son icône.
    func thumbnail(for url: URL, size: CGSize) async -> NSImage? {
        let request = QLThumbnailGenerator.Request(fileAt: url, size: size, scale: 2,
                                                   representationTypes: .thumbnail)
        return try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: request).nsImage
    }

    // MARK: - Actions rapides sur les images

    enum ImageAction { case jpeg, png, half }

    nonisolated static func isImage(_ url: URL) -> Bool {
        UTType(filenameExtension: url.pathExtension)?.conforms(to: .image) == true
    }

    func copyImage(_ url: URL) {
        guard let image = NSImage(contentsOf: url) else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.writeObjects([image])
    }

    /// Crée la nouvelle image à côté de l'originale (hors du thread principal), puis la met
    /// sur l'étagère. L'original n'est jamais modifié.
    func apply(_ action: ImageAction, to url: URL) {
        Task {
            let result = await Task.detached(priority: .userInitiated) {
                Self.convert(url, action: action, into: url.deletingLastPathComponent())
                    // Dossier en lecture seule : la copie va dans le dossier temporaire.
                    ?? Self.convert(url, action: action, into: FileManager.default.temporaryDirectory)
            }.value
            if let result { add(result) }
        }
    }

    nonisolated static func convert(_ url: URL, action: ImageAction, into folder: URL) -> URL? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let base = url.deletingPathExtension().lastPathComponent
        let writable = CGImageDestinationCopyTypeIdentifiers() as? [String] ?? []

        let type: UTType
        let name: String
        switch action {
        case .jpeg: (type, name) = (.jpeg, base)
        case .png: (type, name) = (.png, base)
        case .half:
            let original = CGImageSourceGetType(source).flatMap { UTType($0 as String) } ?? .png
            type = writable.contains(original.identifier) ? original : .png
            name = "\(base) (50 %)"
        }
        let target = uniqueURL(folder.appendingPathComponent(name)
            .appendingPathExtension(type == .jpeg ? "jpg" : type.preferredFilenameExtension ?? "png"))
        guard let destination = CGImageDestinationCreateWithURL(target as CFURL, type.identifier as CFString, 1, nil)
        else { return nil }

        if action == .half {
            let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any] ?? [:]
            let width = properties[kCGImagePropertyPixelWidth] as? Int ?? 0
            let height = properties[kCGImagePropertyPixelHeight] as? Int ?? 0
            // La miniature applique l'orientation de la photo : l'image n'est pas pivotée.
            let options: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: max(max(width, height) / 2, 1),
            ]
            guard let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else { return nil }
            CGImageDestinationAddImage(destination, image, nil)
        } else {
            // Copier depuis la source garde les métadonnées, dont l'orientation.
            let options = [kCGImageDestinationLossyCompressionQuality: 0.85] as CFDictionary
            CGImageDestinationAddImageFromSource(destination, source, 0, options)
        }
        return CGImageDestinationFinalize(destination) ? target : nil
    }

    /// « photo.jpg », sinon « photo 2.jpg », « photo 3.jpg »… : on n'écrase jamais un fichier.
    nonisolated static func uniqueURL(_ url: URL) -> URL {
        let manager = FileManager.default
        guard manager.fileExists(atPath: url.path) else { return url }
        let base = url.deletingPathExtension().lastPathComponent
        let folder = url.deletingLastPathComponent()
        var number = 2
        while true {
            let candidate = folder.appendingPathComponent("\(base) \(number)").appendingPathExtension(url.pathExtension)
            if !manager.fileExists(atPath: candidate.path) { return candidate }
            number += 1
        }
    }

    // MARK: - Dernière capture d'écran

    func startScreenshots() {
        NotificationCenter.default.addObserver(
            self, selector: #selector(updateScreenshotWatch),
            name: UserDefaults.didChangeNotification, object: nil
        )
        updateScreenshotWatch()
    }

    /// Démarre ou arrête la surveillance selon les réglages.
    @objc private func updateScreenshotWatch() {
        let defaults = UserDefaults.standard
        let wanted = defaults.bool(forKey: SettingsKey.shelfEnabled)
            && defaults.bool(forKey: SettingsKey.shelfScreenshots)
        guard wanted != (folderSource != nil) else { return }
        folderSource?.cancel()
        folderSource = nil
        guard wanted else { return }

        let folder = Self.screenshotFolder()
        // `O_EVTONLY` : on ouvre le dossier seulement pour être prévenu, sans le bloquer.
        let descriptor = Darwin.open(folder.path, O_EVTONLY)
        guard descriptor >= 0 else { return }
        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: descriptor, eventMask: .write, queue: .main
        )
        source.setEventHandler { [weak self] in
            Task { @MainActor in self?.scanScreenshots(in: folder) }
        }
        source.setCancelHandler { close(descriptor) }
        source.resume()
        folderSource = source
    }

    /// Ajoute les captures faites dans la dernière minute et pas encore traitées.
    func scanScreenshots(in folder: URL, now: Date = Date()) {
        guard let items = try? FileManager.default.contentsOfDirectory(
            at: folder, includingPropertiesForKeys: [.creationDateKey], options: .skipsHiddenFiles
        ) else { return }
        let recent = items.compactMap { url -> (URL, Date)? in
            guard !handledScreenshots.contains(url),
                  let created = try? url.resourceValues(forKeys: [.creationDateKey]).creationDate,
                  now.timeIntervalSince(created) < 60,
                  Self.isScreenshot(url)
            else { return nil }
            return (url, created)
        }
        for (url, _) in recent.sorted(by: { $0.1 < $1.1 }) {
            handledScreenshots.insert(url)
            add(url)
            onScreenshot?(url)
        }
    }

    /// Dossier choisi dans l'app Capture d'écran, sinon le Bureau.
    nonisolated static func screenshotFolder(
        settings: UserDefaults? = UserDefaults(suiteName: "com.apple.screencapture")
    ) -> URL {
        if let path = settings?.string(forKey: "location"), !path.isEmpty {
            return URL(fileURLWithPath: (path as NSString).expandingTildeInPath, isDirectory: true)
        }
        return FileManager.default.urls(for: .desktopDirectory, in: .userDomainMask)[0]
    }

    /// macOS marque chaque capture d'un attribut étendu : plus sûr que le nom du fichier,
    /// qui change avec la langue du système.
    nonisolated static func isScreenshot(_ url: URL) -> Bool {
        getxattr(url.path, screenshotAttribute, nil, 0, 0, 0) >= 0
    }

    nonisolated static let screenshotAttribute = "com.apple.metadata:kMDItemIsScreenCapture"
}

extension ShelfManager: NSSharingServiceDelegate {
    nonisolated func sharingService(_ sharingService: NSSharingService, sourceWindowForShareItems items: [Any],
                                    sharingContentScope: UnsafeMutablePointer<NSSharingService.SharingContentScope>) -> NSWindow? {
        MainActor.assumeIsolated { airDropAnchor }
    }

    nonisolated func sharingService(_ sharingService: NSSharingService, didShareItems items: [Any]) {
        MainActor.assumeIsolated { endAirDrop() }
    }

    /// Aussi appelé quand on ferme la fenêtre d'AirDrop sans rien envoyer.
    nonisolated func sharingService(_ sharingService: NSSharingService, didFailToShareItems items: [Any], error: Error) {
        MainActor.assumeIsolated { endAirDrop() }
    }
}
