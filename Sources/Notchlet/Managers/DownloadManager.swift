import Foundation

/// Téléchargements en cours dans le dossier Téléchargements.
///
/// Safari et Chrome publient la progression de chaque fichier qu'ils téléchargent : c'est ce
/// qui dessine la barre sur l'icône dans le Finder. `Progress.addSubscriber` nous abonne à ces
/// annonces (API publique de Foundation) : on ne lit pas le contenu des fichiers.
@MainActor
final class DownloadManager: NSObject, ObservableObject {
    struct Download: Equatable {
        let name: String
        let fraction: Double
    }

    /// Téléchargement affiché (le plus ancien encore en cours).
    @Published private(set) var current: Download?

    /// Appelé avec le nom du fichier quand un téléchargement se termine.
    var onFinished: ((String) -> Void)?

    private var subscriber: Any?
    private var active: [Progress] = []
    /// La progression change sans prévenir le fil principal : on la relit chaque seconde,
    /// seulement pendant un téléchargement.
    private var refreshTimer: Timer?

    func start() {
        NotificationCenter.default.addObserver(
            self, selector: #selector(updateSubscription),
            name: UserDefaults.didChangeNotification, object: nil
        )
        updateSubscription()
    }

    @objc private func updateSubscription() {
        let wanted = UserDefaults.standard.bool(forKey: SettingsKey.downloadsEnabled)
        guard wanted != (subscriber != nil) else { return }
        if let subscriber {
            Progress.removeSubscriber(subscriber)
            self.subscriber = nil
            active.removeAll()
            refresh()
            return
        }
        let folder = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask)[0]
        // Les deux blocs sont appelés hors du fil principal : on y revient avant de toucher à l'état.
        // `@Sendable` les détache du thread principal : sans lui, Swift 6 les croirait sur ce
        // thread et arrêterait l'app à leur premier appel.
        // Le bloc garde le gestionnaire en vie ; il vit de toute façon aussi longtemps que l'app,
        // et `removeSubscriber` libère le bloc. (Swift 6 refuse `unowned self` entre deux threads.)
        subscriber = Progress.addSubscriber(forFileURL: folder) { @Sendable [self] progress in
            Task { @MainActor in self.published(progress) }
            return {
                Task { @MainActor in self.unpublished(progress) }
            }
        }
    }

    func published(_ progress: Progress) {
        guard !active.contains(where: { $0 === progress }) else { return }
        active.append(progress)
        refresh()
    }

    func unpublished(_ progress: Progress) {
        active.removeAll { $0 === progress }
        // Un téléchargement annulé disparaît aussi : on ne signale que ceux arrivés au bout.
        if !progress.isCancelled, progress.fractionCompleted >= 0.99, let name = Self.name(of: progress) {
            onFinished?(name)
        }
        refresh()
    }

    @objc private func refresh() {
        current = active.first.map {
            Download(name: Self.name(of: $0) ?? "", fraction: min(max($0.fractionCompleted, 0), 1))
        }
        if active.isEmpty {
            refreshTimer?.invalidate()
            refreshTimer = nil
        } else if refreshTimer == nil {
            let timer = Timer(timeInterval: 1, target: self, selector: #selector(refresh),
                              userInfo: nil, repeats: true)
            RunLoop.main.add(timer, forMode: .common)
            refreshTimer = timer
        }
    }

    /// Nom du fichier, sans l'extension provisoire des navigateurs.
    nonisolated static func name(of progress: Progress) -> String? {
        guard let url = progress.fileURL ?? progress.userInfo[.fileURLKey] as? URL else { return nil }
        return displayName(of: url)
    }

    nonisolated static func displayName(of url: URL) -> String {
        let partial: Set<String> = ["crdownload", "download", "part"]
        let clean = partial.contains(url.pathExtension.lowercased()) ? url.deletingPathExtension() : url
        return clean.lastPathComponent
    }
}
