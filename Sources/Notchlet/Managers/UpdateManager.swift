import Foundation

/// Cherche une version plus récente parmi les releases GitHub du projet.
///
/// Notchlet ne télécharge ni n'installe rien : l'app n'est pas notarisée, l'utilisateur
/// récupère le zip lui-même depuis la page de la release. La requête ne contient que l'adresse
/// publique du dépôt, aucune donnée de l'utilisateur.
@MainActor
final class UpdateManager: ObservableObject {
    enum Status: Equatable {
        case idle
        case checking
        case upToDate
        case available(version: String, page: URL)
        case failed
    }

    @Published private(set) var status: Status = .idle

    /// Appelé quand une version plus récente est trouvée.
    var onUpdateFound: (@MainActor (String) -> Void)?

    /// Toutes les releases, pré-versions comprises : `releases/latest` les ignore.
    private static let releasesURL = URL(string: "https://api.github.com/repos/sami-krm/Notchlet/releases?per_page=10")!

    var currentVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
    }

    func check() {
        guard status != .checking else { return }
        status = .checking
        var request = URLRequest(url: Self.releasesURL, timeoutInterval: 15)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        let current = currentVersion
        Task {
            guard let (data, response) = try? await URLSession.shared.data(for: request),
                  (response as? HTTPURLResponse)?.statusCode == 200
            else {
                status = .failed
                return
            }
            guard let newest = Self.newestRelease(in: data), Self.isVersion(newest.version, newerThan: current) else {
                status = .upToDate
                return
            }
            status = .available(version: newest.version, page: newest.page)
            onUpdateFound?(newest.version)
        }
    }

    private struct Release: Decodable {
        let tag_name: String
        let html_url: URL
        let draft: Bool
    }

    /// La version la plus haute parmi les releases publiées, sans le "v" du tag.
    nonisolated static func newestRelease(in data: Data) -> (version: String, page: URL)? {
        guard let releases = try? JSONDecoder().decode([Release].self, from: data) else { return nil }
        return releases
            .filter { !$0.draft && $0.html_url.scheme == "https" }
            .map { (version: $0.tag_name.hasPrefix("v") ? String($0.tag_name.dropFirst()) : $0.tag_name, page: $0.html_url) }
            .max { isVersion($1.version, newerThan: $0.version) }
    }

    /// Compare "0.10.0" et "0.9.2" nombre par nombre, pas comme du texte.
    nonisolated static func isVersion(_ candidate: String, newerThan current: String) -> Bool {
        let parse = { (version: String) in version.split(separator: ".").map { Int($0) ?? 0 } }
        let (a, b) = (parse(candidate), parse(current))
        for index in 0..<max(a.count, b.count) {
            let (x, y) = (index < a.count ? a[index] : 0, index < b.count ? b[index] : 0)
            if x != y { return x > y }
        }
        return false
    }
}
