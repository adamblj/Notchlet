import AppKit

/// Étagère : des raccourcis vers des fichiers, gardés le temps de la session.
/// Les fichiers restent à leur place : les retirer de l'étagère ne les supprime jamais.
@MainActor
final class ShelfManager: NSObject, ObservableObject {
    @Published private(set) var files: [URL] = []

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

    func remove(_ url: URL) {
        files.removeAll { $0 == url }
    }

    func open(_ url: URL) {
        NSWorkspace.shared.open(url)
    }

    func reveal(_ url: URL) {
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    func icon(for url: URL) -> NSImage {
        NSWorkspace.shared.icon(forFile: url.path)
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
