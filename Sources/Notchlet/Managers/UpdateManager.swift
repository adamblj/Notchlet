import AppKit
import CryptoKit

/// Cherche une version plus récente parmi les releases GitHub du projet, et peut l'installer.
///
/// La recherche ne contient que l'adresse publique du dépôt, aucune donnée de l'utilisateur.
/// L'installation n'a lieu que sur un clic : le zip est téléchargé depuis la release, son
/// empreinte SHA-256 comparée à celle que donne GitHub, puis l'app décompressée est vérifiée
/// (identifiant, version, signature) avant de remplacer l'actuelle.
@MainActor
final class UpdateManager: ObservableObject {
    enum Status: Equatable {
        case idle
        case checking
        case upToDate
        case available(version: String, page: URL)
        case installing
        case installFailed
        case failed
    }

    /// Zip de la release et son empreinte, tels que GitHub les annonce.
    struct Download: Equatable {
        let url: URL
        let sha256: String
    }

    @Published private(set) var status: Status = .idle
    /// `nil` si la release n'a pas de zip vérifiable : il reste alors le lien vers sa page.
    private(set) var download: Download?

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
            download = newest.download
            status = .available(version: newest.version, page: newest.page)
            onUpdateFound?(newest.version)
        }
    }

    private struct Release: Decodable {
        struct Asset: Decodable {
            let name: String
            let browser_download_url: URL
            let digest: String?
        }
        let tag_name: String
        let html_url: URL
        let draft: Bool
        let assets: [Asset]?
    }

    /// La version la plus haute parmi les releases publiées, sans le "v" du tag.
    nonisolated static func newestRelease(in data: Data) -> (version: String, page: URL, download: Download?)? {
        guard let releases = try? JSONDecoder().decode([Release].self, from: data) else { return nil }
        return releases
            .filter { !$0.draft && $0.html_url.scheme == "https" }
            .map { release in
                (version: release.tag_name.hasPrefix("v") ? String(release.tag_name.dropFirst()) : release.tag_name,
                 page: release.html_url,
                 download: release.assets?.lazy.compactMap(Self.download(from:)).first)
            }
            .max { isVersion($1.version, newerThan: $0.version) }
    }

    /// Seul un zip de Notchlet hébergé par ce dépôt, avec son empreinte, est accepté.
    private nonisolated static func download(from asset: Release.Asset) -> Download? {
        let url = asset.browser_download_url
        guard asset.name.hasPrefix("Notchlet-"), asset.name.hasSuffix(".zip"),
              url.scheme == "https", url.host == "github.com",
              url.path.hasPrefix("/sami-krm/Notchlet/releases/download/"),
              let digest = asset.digest, digest.hasPrefix("sha256:")
        else { return nil }
        let hash = String(digest.dropFirst("sha256:".count)).lowercased()
        guard hash.count == 64, hash.allSatisfy(\.isHexDigit) else { return nil }
        return Download(url: url, sha256: hash)
    }

    // MARK: - Nouveautés

    /// Titres en gras des puces de la release : « - **L'île sort de l'encoche** : … ».
    func releaseNotes(for version: String) async -> WhatsNew? {
        guard let url = URL(string: "https://api.github.com/repos/sami-krm/Notchlet/releases/tags/v\(version)") else { return nil }
        var request = URLRequest(url: url, timeoutInterval: 15)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        struct Notes: Decodable { let body: String?; let html_url: URL }
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let notes = try? JSONDecoder().decode(Notes.self, from: data),
              notes.html_url.scheme == "https"
        else { return nil }
        let titles = Self.highlights(in: notes.body ?? "")
        return titles.isEmpty ? nil : WhatsNew(version: version, titles: titles, page: notes.html_url)
    }

    nonisolated static func highlights(in body: String) -> [String] {
        let titles = body.split(whereSeparator: \.isNewline).compactMap { line -> String? in
            let line = line.trimmingCharacters(in: .whitespaces)
            guard line.hasPrefix("- **") else { return nil }
            let parts = line.dropFirst(4).components(separatedBy: "**")
            guard parts.count >= 2 else { return nil }
            let title = parts[0].trimmingCharacters(in: .whitespaces)
            return title.isEmpty ? nil : title
        }
        return Array(titles.prefix(4))
    }

    // MARK: - Installation

    /// L'app doit pouvoir être remplacée là où elle est : pas une copie lancée depuis Xcode,
    /// ni une app que macOS fait tourner depuis un emplacement temporaire en lecture seule.
    var canInstall: Bool {
        let app = Bundle.main.bundleURL
        return download != nil && app.pathExtension == "app" && !app.path.contains("/DerivedData/")
            && !app.path.contains("/AppTranslocation/")
            && FileManager.default.isWritableFile(atPath: app.deletingLastPathComponent().path)
    }

    /// Télécharge, vérifie, puis remplace l'app et la relance.
    func install() {
        guard case .available(let version, _) = status, let download, canInstall else { return }
        status = .installing
        let current = Bundle.main.bundleURL
        Task {
            do {
                let newApp = try await Self.prepare(download, version: version)
                try Self.launchReplacement(of: current, with: newApp)
                NSApp.terminate(nil)
            } catch {
                status = .installFailed
            }
        }
    }

    enum InstallError: Error { case download, checksum, unzip, wrongApp, signature }

    /// Hors du thread principal : téléchargement, empreinte, décompression et vérifications.
    nonisolated static func prepare(_ download: Download, version: String) async throws -> URL {
        let (file, response) = try await URLSession.shared.download(from: download.url)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw InstallError.download }
        let data = try Data(contentsOf: file)
        guard sha256(of: data) == download.sha256 else { throw InstallError.checksum }

        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("Notchlet-update-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        guard run("/usr/bin/ditto", ["-x", "-k", file.path, folder.path]) else { throw InstallError.unzip }

        let app = folder.appendingPathComponent("Notchlet.app")
        let info = NSDictionary(contentsOf: app.appendingPathComponent("Contents/Info.plist"))
        guard info?["CFBundleIdentifier"] as? String == Bundle.main.bundleIdentifier,
              info?["CFBundleShortVersionString"] as? String == version
        else { throw InstallError.wrongApp }
        guard run("/usr/bin/codesign", ["--verify", "--deep", "--strict", app.path]) else { throw InstallError.signature }
        return app
    }

    nonisolated static func sha256(of data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    private nonisolated static func run(_ tool: String, _ arguments: [String]) -> Bool {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: tool)
        process.arguments = arguments
        guard (try? process.run()) != nil else { return false }
        process.waitUntilExit()
        return process.terminationStatus == 0
    }

    /// Un petit script attend la fin de Notchlet, échange les deux apps (l'ancienne revient si
    /// l'échange échoue), puis relance Notchlet. Les chemins lui sont passés en arguments.
    private static func launchReplacement(of current: URL, with newApp: URL) throws {
        let script = """
        while kill -0 "$1" 2>/dev/null; do sleep 0.2; done
        old="$3.old-$$"
        if mv "$3" "$old"; then
          if mv "$2" "$3"; then rm -rf "$old"; else mv "$old" "$3"; fi
        fi
        open "$3"
        """
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = ["-c", script, "sh", String(ProcessInfo.processInfo.processIdentifier),
                             newApp.path, current.path]
        try process.run()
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

/// Nouveautés d'une version : les titres de ses points forts et la page de la release.
struct WhatsNew: Equatable {
    let version: String
    let titles: [String]
    let page: URL
}
