import Foundation
import WidgetKit

/// Ce que le widget « Lecture en cours » affiche. Le widget en a sa propre copie
/// (Sources/NotchletWidget) : les deux cibles ne partagent pas de code.
struct NowPlayingSnapshot: Codable, Equatable {
    var title: String
    var artist: String
    var isPlaying: Bool
    /// Position à `updatedAt` et durée, en secondes. Absentes tant que le lecteur ne les a pas données.
    var position: TimeInterval?
    var duration: TimeInterval?
    var updatedAt: Date?
    /// Paroles synchronisées, si le réglage est activé et que LRCLIB en a trouvé.
    var lyrics: [Line]?

    struct Line: Codable, Equatable {
        /// Instant où la ligne commence, en secondes depuis le début du morceau, avance comprise.
        var time: TimeInterval
        var text: String
    }
}

/// Transmet le morceau en cours au widget de bureau.
///
/// Sans compte développeur Apple, l'app et son widget ne peuvent pas partager de dossier
/// (App Group). Notchlet, qui n'est pas dans le bac à sable, écrit donc deux fichiers dans un
/// dossier que le widget a le droit de lire (voir Config/Widget.entitlements), puis demande
/// à macOS de redessiner le widget.
@MainActor
final class NowPlayingWidgetWriter: NSObject {
    static let kind = "NowPlaying"
    static let defaultFolder = FileManager.default.homeDirectoryForCurrentUser
        .appendingPathComponent("Library/Application Support/Notchlet/Widget", isDirectory: true)

    private let folder: URL
    private var pending: (snapshot: NowPlayingSnapshot?, artwork: Data?)
    private var written: (snapshot: NowPlayingSnapshot?, artwork: Data?)?
    private var timer: Timer?

    init(folder: URL = defaultFolder) {
        self.folder = folder
    }

    /// Un changement de morceau arrive en plusieurs temps (titre, lecture, puis pochette) :
    /// on attend une seconde de calme pour n'écrire et ne redessiner qu'une fois.
    func update(_ snapshot: NowPlayingSnapshot?, artwork: Data?) {
        pending = (snapshot, artwork)
        timer?.invalidate()
        let timer = Timer(timeInterval: 1, target: self, selector: #selector(writeNow), userInfo: nil, repeats: false)
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    /// Écrit tout de suite ce qui attend. Quelques ko : pas besoin de quitter le thread principal.
    @objc func writeNow() {
        timer = nil
        if let written, written.snapshot == pending.snapshot, written.artwork == pending.artwork { return }
        let fileManager = FileManager.default
        try? fileManager.createDirectory(at: folder, withIntermediateDirectories: true)
        let info = folder.appendingPathComponent("nowplaying.json")
        let artwork = folder.appendingPathComponent("artwork")
        if let snapshot = pending.snapshot, let data = try? JSONEncoder().encode(snapshot) {
            try? data.write(to: info, options: .atomic)
        } else {
            try? fileManager.removeItem(at: info)
        }
        if let data = pending.artwork {
            try? data.write(to: artwork, options: .atomic)
        } else {
            try? fileManager.removeItem(at: artwork)
        }
        written = pending
        WidgetCenter.shared.reloadTimelines(ofKind: Self.kind)
    }
}
