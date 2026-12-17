import Foundation

/// Une ligne de paroles et l'instant où elle commence, en secondes depuis le début du morceau.
struct LyricLine: Equatable {
    let time: TimeInterval
    let text: String
}

/// Paroles synchronisées, via LRCLIB (lrclib.net), une base de paroles libre et sans clé.
///
/// Seuls le titre et l'artiste partent vers ce service, et seulement si le réglage est activé.
/// Les paroles du dernier morceau restent en mémoire, jamais sur le disque.
@MainActor
final class LyricsManager: ObservableObject {
    @Published private(set) var lines: [LyricLine] = [] {
        didSet { if lines != oldValue { onLinesChanged?() } }
    }
    /// Appelé quand les paroles changent (widget de bureau).
    var onLinesChanged: (@MainActor () -> Void)?
    /// Morceau dont les paroles ont été cherchées, trouvées ou non : on ne redemande pas.
    private var loadedTrack: Track?

    func load(for track: Track?, duration: TimeInterval?) async {
        guard track != loadedTrack else { return }
        loadedTrack = track
        lines = []
        guard let track, !track.title.isEmpty, let url = Self.searchURL(for: track) else { return }
        var request = URLRequest(url: url, timeoutInterval: 10)
        // LRCLIB demande aux applications de se présenter.
        request.setValue("Notchlet (https://github.com/sami-krm/Notchlet)", forHTTPHeaderField: "User-Agent")
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let found = Self.bestLyrics(in: data, duration: duration),
              track == loadedTrack // le morceau a pu changer pendant la requête
        else { return }
        lines = Self.parse(found)
    }

    nonisolated static func searchURL(for track: Track) -> URL? {
        var components = URLComponents(string: "https://lrclib.net/api/search")
        components?.queryItems = [
            URLQueryItem(name: "track_name", value: track.title),
            URLQueryItem(name: "artist_name", value: track.artist),
        ]
        return components?.url
    }

    /// Parmi les résultats synchronisés, celui dont la durée est la plus proche du morceau joué.
    nonisolated static func bestLyrics(in data: Data, duration: TimeInterval?) -> String? {
        struct Result: Decodable {
            let duration: Double?
            let syncedLyrics: String?
        }
        guard let results = try? JSONDecoder().decode([Result].self, from: data) else { return nil }
        let synced = results.filter { !($0.syncedLyrics ?? "").isEmpty }
        guard let duration else { return synced.first?.syncedLyrics }
        return synced.min { abs(($0.duration ?? 0) - duration) < abs(($1.duration ?? 0) - duration) }?.syncedLyrics
    }

    /// Lit le format LRC : « [01:23.45] texte ». Une ligne peut porter plusieurs horodatages ;
    /// les lignes sans horodatage (titre, auteur…) sont ignorées.
    nonisolated static func parse(_ lrc: String) -> [LyricLine] {
        var lines: [LyricLine] = []
        for rawLine in lrc.split(whereSeparator: \.isNewline) {
            var rest = Substring(rawLine)
            var times: [TimeInterval] = []
            while rest.hasPrefix("["), let close = rest.firstIndex(of: "]") {
                let stamp = rest[rest.index(after: rest.startIndex)..<close]
                let parts = stamp.split(separator: ":")
                if parts.count == 2, let minutes = Double(parts[0]), let seconds = Double(parts[1]) {
                    times.append(minutes * 60 + seconds)
                }
                rest = rest[rest.index(after: close)...]
            }
            let text = rest.trimmingCharacters(in: .whitespaces)
            lines += times.map { LyricLine(time: $0, text: text) }
        }
        return lines.sorted { $0.time < $1.time }
    }

    /// Ligne chantée à `position`, ou `nil` avant la première et pendant les silences.
    nonisolated static func line(at position: TimeInterval, in lines: [LyricLine]) -> String? {
        guard let current = lines.last(where: { $0.time <= position }), !current.text.isEmpty else { return nil }
        return current.text
    }
}
