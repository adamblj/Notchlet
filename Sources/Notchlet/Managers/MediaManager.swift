import AppKit
import CoreImage

struct Track: Equatable {
    var title: String
    var artist: String
    var album: String
    var bundleID: String
}

/// Dernière position connue. Entre deux lectures, on la calcule à partir de l'heure :
/// inutile d'interroger le lecteur chaque seconde.
struct PlaybackProgress: Equatable {
    var position: TimeInterval
    var duration: TimeInterval
    var updatedAt: Date

    func position(at date: Date, isPlaying: Bool) -> TimeInterval {
        let elapsed = isPlaying ? date.timeIntervalSince(updatedAt) : 0
        return min(max(position + elapsed, 0), duration)
    }

    /// Position demandée par l'utilisateur, ramenée dans les limites du morceau.
    func seeking(to newPosition: TimeInterval, at date: Date) -> PlaybackProgress {
        PlaybackProgress(position: min(max(newPosition, 0), duration), duration: duration, updatedAt: date)
    }
}

/// Suit la lecture dans Spotify et Musique.
///
/// État : via les notifications "distribuées" que ces apps publient à chaque
/// changement de morceau / play / pause.
/// Pochette, position et commandes : via AppleScript → macOS demandera une autorisation
/// "Automatisation" dès le premier morceau détecté.
@MainActor
final class MediaManager: NSObject, ObservableObject {
    @Published private(set) var track: Track? {
        didSet { if track != oldValue { onNowPlayingChanged?() } }
    }
    @Published private(set) var isPlaying = false {
        didSet {
            if isPlaying != oldValue {
                onPlaybackChanged?()
                onNowPlayingChanged?()
            }
        }
    }
    /// Appelé quand le morceau, la lecture ou la pochette change (widget de bureau).
    var onNowPlayingChanged: (@MainActor () -> Void)?
    /// Pochette telle que le lecteur l'a donnée, pour le widget sans la réencoder.
    private(set) var artworkData: Data?
    /// Appelé quand la lecture démarre ou s'arrête.
    var onPlaybackChanged: (@MainActor () -> Void)?
    @Published private(set) var progress: PlaybackProgress? {
        didSet { if progress != oldValue { onNowPlayingChanged?() } }
    }
    @Published private(set) var artwork: NSImage? {
        didSet { onNowPlayingChanged?() }
    }
    /// Couleur dominante de la pochette, assez vive pour rester lisible sur fond noir.
    @Published private(set) var accentColor: NSColor?
    @Published private(set) var isShuffling = false
    @Published private(set) var isRepeating = false
    @Published private(set) var isFavorite = false

    /// Appelé quand un nouveau morceau commence.
    var onTrackChanged: (@MainActor () -> Void)?

    private static let players: [String: String] = [
        "com.spotify.client": "Spotify",
        "com.apple.Music": "Music",
    ]

    private var iconCache: [String: NSImage] = [:]

    override init() {
        super.init()
        let center = DistributedNotificationCenter.default()
        center.addObserver(self, selector: #selector(spotifyChanged(_:)),
                           name: Notification.Name("com.spotify.client.PlaybackStateChanged"),
                           object: nil)
        center.addObserver(self, selector: #selector(musicChanged(_:)),
                           name: Notification.Name("com.apple.Music.playerInfo"),
                           object: nil)
        let timer = Timer.scheduledTimer(timeInterval: 2, target: self, selector: #selector(pollBrowsers),
                                         userInfo: nil, repeats: true)
        timer.tolerance = 0.5
    }

    @objc private func spotifyChanged(_ n: Notification) {
        handle(n.userInfo, bundleID: "com.spotify.client")
    }

    @objc private func musicChanged(_ n: Notification) {
        handle(n.userInfo, bundleID: "com.apple.Music")
    }

    private func handle(_ info: [AnyHashable: Any]?, bundleID: String) {
        let trackChanged = applyState(info, bundleID: bundleID)
        guard track != nil else { return }
        if trackChanged {
            loadArtwork()
            onTrackChanged?()
        }
        refreshProgress()
    }

    /// Met à jour l'état à partir d'une notification, sans appeler AppleScript.
    /// Renvoie `true` si le morceau a changé.
    @discardableResult
    func applyState(_ info: [AnyHashable: Any]?, bundleID: String) -> Bool {
        guard let info else { return false }
        let state = info["Player State"] as? String ?? "Stopped"

        if state == "Stopped" {
            if track?.bundleID == bundleID { clearTrack() }
            return false
        }
        // Une vidéo qui joue garde la place face à un lecteur en pause.
        if isVideo, isPlaying, state != "Playing" { return false }

        let new = Track(
            title: info["Name"] as? String ?? track?.title ?? String(localized: "Titre inconnu"),
            artist: info["Artist"] as? String ?? track?.artist ?? "",
            album: info["Album"] as? String ?? "",
            bundleID: bundleID
        )
        let trackChanged = new != track
        if trackChanged {
            track = new
            progress = nil
            browserTarget = nil
        }
        setPlaying(state == "Playing")
        return trackChanged
    }

    private func setPlaying(_ nowPlaying: Bool) {
        if nowPlaying != isPlaying, let current = progress {
            // Lecture ou pause : on fige la position atteinte avant de changer d'état.
            let now = Date()
            progress = PlaybackProgress(position: current.position(at: now, isPlaying: isPlaying),
                                        duration: current.duration, updatedAt: now)
        }
        isPlaying = nowPlaying
    }

    private func clearTrack() {
        track = nil
        isPlaying = false
        progress = nil
        artworkData = nil
        artwork = nil
        accentColor = nil
        browserTarget = nil
    }

    // MARK: - Contrôles

    func playPause() {
        guard let target = videoTarget else { return send("playpause") }
        setPlaying(!isPlaying)
        runInBrowser(BrowserVideo.togglePlayback, target)
    }

    /// Morceau suivant, ou 10 secondes plus loin dans une vidéo.
    func next() {
        guard videoTarget == nil else { return skipVideo(by: 10) }
        lastSkip = (backward: false, at: Date())
        send("next track")
    }

    /// Morceau précédent, ou 10 secondes plus tôt dans une vidéo.
    func previous() {
        guard videoTarget == nil else { return skipVideo(by: -10) }
        lastSkip = (backward: true, at: Date())
        // Après quelques secondes de lecture, « précédent » revient au début du même morceau :
        // aucune notification ne part alors, il faut relire la position nous-mêmes.
        guard let appName = runningPlayerName else { return }
        Task {
            _ = await Self.runAppleScript("tell application \"\(appName)\" to previous track")
            refreshProgress()
        }
    }

    private var lastSkip: (backward: Bool, at: Date)?

    /// Sens de l'animation de la pochette : vers l'arrière seulement juste après « précédent ».
    var artworkSlidesBackward: Bool {
        guard let lastSkip else { return false }
        return lastSkip.backward && Date().timeIntervalSince(lastSkip.at) < 5
    }

    /// Lit les modes de lecture. Les lecteurs ne signalent pas leur changement :
    /// on les relit à l'ouverture de l'île et après chaque commande.
    func refreshPlaybackModes() {
        guard let appName = runningPlayerName else { return }
        let script = isSpotify
            ? "tell application \"\(appName)\" to return (shuffling as text) & \"|\" & (repeating as text)"
            : "tell application \"\(appName)\" to return (shuffle enabled as text) & \"|\" & (song repeat as text) & \"|\" & (\(Self.favoriteProperty) of current track as text)"
        Task {
            guard let output = await Self.runAppleScript(script),
                  let modes = Self.parsePlaybackModes(output)
            else { return }
            isShuffling = modes.shuffling
            isRepeating = modes.repeating
            isFavorite = modes.favorite
        }
    }

    /// Lit "aléatoire|répétition", suivi de "|favori" pour Musique.
    /// Musique écrit off, one ou all pour la répétition ; Spotify écrit true ou false.
    nonisolated static func parsePlaybackModes(_ output: String) -> (shuffling: Bool, repeating: Bool, favorite: Bool)? {
        let parts = output.split(separator: "|").map(String.init)
        guard parts.count == 2 || parts.count == 3 else { return nil }
        return (parts[0] == "true", parts[1] != "false" && parts[1] != "off", parts.count == 3 && parts[2] == "true")
    }

    func toggleShuffle() {
        isShuffling.toggle()
        sendThenRefreshModes(isSpotify ? "set shuffling to not shuffling"
                                       : "set shuffle enabled to not shuffle enabled")
    }

    func toggleRepeat() {
        isRepeating.toggle()
        sendThenRefreshModes(isSpotify ? "set repeating to not repeating"
                                       : "set song repeat to \(isRepeating ? "all" : "off")")
    }

    private func sendThenRefreshModes(_ command: String) {
        guard let appName = runningPlayerName else { return }
        Task {
            _ = await Self.runAppleScript("tell application \"\(appName)\" to \(command)")
            refreshPlaybackModes()
        }
    }

    /// Ajoute ou retire le morceau des favoris : directement dans Musique, par le raccourci
    /// clavier de Spotify sinon.
    func toggleFavorite() {
        guard track != nil else { return }
        if isSpotify {
            likeInSpotify()
            return
        }
        isFavorite.toggle()
        sendThenRefreshModes("set \(Self.favoriteProperty) of current track to \(isFavorite)")
    }

    /// FRAGILE : Spotify n'expose pas le like en AppleScript. On le met au premier plan, on simule
    /// son raccourci ⌥⇧B (ajouter aux Titres likés, ou retirer s'il y est déjà), puis on rend la
    /// main. Simuler une frappe et lire ses fenêtres demandent la permission Accessibilité.
    private func likeInSpotify() {
        // Valeur de `kAXTrustedCheckOptionPrompt`, que Swift 6 refuse de lire : c'est une variable C.
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        guard AXIsProcessTrustedWithOptions(options),
              let spotify = NSRunningApplication.runningApplications(withBundleIdentifier: "com.spotify.client").first
        else { return }
        let windows = SpotifyWindows(pid: spotify.processIdentifier)
        let wasActive = spotify.isActive
        let wasMinimized = windows.allMinimized
        Task {
            // Spotify ne fait pas toujours réapparaître sa fenêtre réduite : on la sort du Dock nous-mêmes.
            if wasMinimized { windows.restoreFirstWindow() }
            // `reopen` agit comme un clic sur l'icône du Dock : il rouvre une fenêtre fermée.
            if !wasActive { _ = await Self.runAppleScript("tell application \"Spotify\"\nreopen\nactivate\nend tell") }
            // Sans fenêtre de Spotify active, la frappe serait perdue, ou tapée dans l'app de l'utilisateur.
            for _ in 0..<20 where !(spotify.isActive && windows.hasFocusedWindow) {
                try? await Task.sleep(nanoseconds: 100_000_000)
            }
            guard spotify.isActive, windows.hasFocusedWindow else { return }
            Self.pressSpotifyLikeShortcut()
            try? await Task.sleep(nanoseconds: 300_000_000)
            if wasMinimized { windows.minimizeFocusedWindow() }
            if !wasActive { spotify.hide() }
        }
    }

    private static func pressSpotifyLikeShortcut() {
        let keyB: CGKeyCode = 11  // touche B, à la même place en AZERTY et en QWERTY
        for isDown in [true, false] {
            let event = CGEvent(keyboardEventSource: nil, virtualKey: keyB, keyDown: isDown)
            event?.flags = [.maskAlternate, .maskShift]
            event?.post(tap: .cghidEventTap)
        }
    }

    /// Code brut de la propriété : `loved` jusqu'à macOS 13, `favorited` ensuite, même code.
    private static let favoriteProperty = "«class pLov»"

    var isSpotify: Bool { track?.bundleID == "com.spotify.client" }

    /// Ouvre le lecteur du morceau en cours (Spotify ou Musique), comme un clic dans le Dock.
    func openPlayer() {
        guard let id = track?.bundleID,
              let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) else { return }
        NSWorkspace.shared.openApplication(at: url, configuration: NSWorkspace.OpenConfiguration())
    }

    private func send(_ command: String) {
        guard let appName = runningPlayerName else { return }
        Task { _ = await Self.runAppleScript("tell application \"\(appName)\" to \(command)") }
    }

    /// Nom AppleScript du lecteur. `nil` s'il est fermé : un `tell` le relancerait.
    private var runningPlayerName: String? {
        guard let id = track?.bundleID,
              !NSRunningApplication.runningApplications(withBundleIdentifier: id).isEmpty
        else { return nil }
        return Self.players[id]
    }

    // MARK: - Position

    /// Commandes d'avance en attente. Chaque `osascript` tourne dans son propre processus :
    /// sans file, une commande plus ancienne pouvait finir après la dernière et l'emporter.
    private var seekChain: Task<Void, Never>?
    private var pendingSeeks = 0
    /// Heure de la dernière avance demandée. Une lecture de position commencée avant est périmée.
    private var lastSeekRequest = Date.distantPast

    /// Avance ou recule dans le morceau. La barre bouge tout de suite, puis on relit
    /// la position réelle une fois la commande exécutée.
    func seek(to position: TimeInterval) {
        if let target = videoTarget {
            guard let moved = progress?.seeking(to: position, at: Date()) else { return }
            progress = moved
            return runInBrowser(BrowserVideo.seek(to: moved.position), target)
        }
        guard let appName = runningPlayerName, let target = progress?.seeking(to: position, at: Date()) else { return }
        progress = target
        pendingSeeks += 1
        lastSeekRequest = Date()
        // `Double` s'écrit toujours avec un point, la seule forme qu'accepte le code AppleScript.
        let script = "tell application \"\(appName)\" to set player position to \(target.position)"
        let previous = seekChain
        seekChain = Task {
            await previous?.value
            _ = await Self.runAppleScript(script)
            pendingSeeks -= 1
            // On ne relit la position qu'après la dernière commande, quand le lecteur y est.
            if pendingSeeks == 0 { refreshProgress() }
        }
    }

    /// Relit la position réelle : au changement d'état et à l'ouverture de l'île,
    /// car une avance manuelle dans le morceau n'envoie pas toujours de notification.
    func refreshProgress() {
        guard let appName = runningPlayerName, let requested = track else { return }
        let isSpotify = requested.bundleID == "com.spotify.client"
        let script = """
        tell application "\(appName)" to return (player position as text) & "|" & (duration of current track as text)
        """
        let startedAt = Date()
        Task {
            guard let output = await Self.runAppleScript(script),
                  track == requested,
                  pendingSeeks == 0, startedAt >= lastSeekRequest,
                  let values = Self.parseProgress(output, isSpotify: isSpotify)
            else { return }
            progress = PlaybackProgress(position: values.position, duration: values.duration, updatedAt: Date())
        }
    }

    /// Lit "position|durée". Selon la langue du Mac, AppleScript écrit "12,5" ou "12.5".
    nonisolated static func parseProgress(_ output: String, isSpotify: Bool) -> (position: TimeInterval, duration: TimeInterval)? {
        let parts = output.split(separator: "|").map { $0.replacingOccurrences(of: ",", with: ".") }
        guard parts.count == 2, let position = TimeInterval(parts[0]), var duration = TimeInterval(parts[1]),
              duration > 0
        else { return nil }
        // shortcut: Spotify documente des secondes mais peut renvoyer des millisecondes ;
        // au-delà de 10 000 on suppose des ms. Une piste Spotify de plus de 2 h 45 serait fausse.
        if isSpotify, duration > 10_000 { duration /= 1000 }
        return (position, duration)
    }

    // MARK: - Vidéos du navigateur

    /// Onglet de la vidéo affichée.
    private var browserTarget: BrowserVideo.Target?
    private var isPollingBrowsers = false
    /// Passages du timer sans interroger les navigateurs.
    private var skippedBrowserPolls = 0

    /// Vrai quand l'île montre une vidéo du navigateur plutôt qu'un morceau.
    var isVideo: Bool { track.map { BrowserVideo.isBrowser($0.bundleID) } ?? false }

    private var videoTarget: BrowserVideo.Target? { isVideo ? browserTarget : nil }

    /// Interroge les navigateurs ouverts, seulement si le réglage est activé : le premier appel
    /// déclenche la demande d'autorisation Automatisation. La musique qui joue garde la priorité.
    @objc private func pollBrowsers() {
        guard UserDefaults.standard.bool(forKey: SettingsKey.browserVideoEnabled) else {
            if isVideo { clearTrack() }
            return
        }
        guard !isPollingBrowsers, isVideo || !isPlaying else { return }
        // Un `tell` relancerait un navigateur fermé.
        let running = BrowserVideo.browsers.keys.filter {
            !NSRunningApplication.runningApplications(withBundleIdentifier: $0).isEmpty
        }
        // Économie d'énergie : chaque interrogation lance osascript et exécute du JavaScript
        // dans tous les onglets. Sans vidéo en lecture, on attend qu'un navigateur émette du
        // son (macOS 14.2 ou plus récent, sinon toutes les 6 s) ; une vidéo en pause est
        // revérifiée toutes les 10 s pour remarquer qu'elle a été fermée.
        if !(isVideo && isPlaying), !running.isEmpty {
            skippedBrowserPolls += 1
            let audible = AudioOutput.bundleIDsPlayingSound.map { playing in
                running.contains { BrowserVideo.isPlayingSound($0, playing: playing) }
            }
            let due = audible ?? (skippedBrowserPolls % 3 == 0)
            guard due || (isVideo && skippedBrowserPolls % 5 == 0) else { return }
        }
        skippedBrowserPolls = 0
        isPollingBrowsers = true
        Task {
            var found: [BrowserVideo.Found] = []
            for bundleID in running {
                let remembered = browserTarget?.bundleID == bundleID ? browserTarget?.reference : nil
                guard let script = BrowserVideo.scanScript(bundleID: bundleID, remembered: remembered),
                      let output = await Self.runAppleScript(script) else { continue }
                found += BrowserVideo.parse(output, bundleID: bundleID)
            }
            isPollingBrowsers = false
            applyBrowserVideo(BrowserVideo.best(found, preferring: browserTarget))
        }
    }

    /// Affiche la vidéo trouvée, ou retire celle qui n'est plus là.
    func applyBrowserVideo(_ found: BrowserVideo.Found?) {
        guard let found else {
            if isVideo { clearTrack() }
            return
        }
        // Une vidéo en pause ne remplace pas un morceau, et rien ne remplace un morceau qui joue.
        guard isVideo || track == nil || (found.state.playing && !isPlaying) else { return }
        let state = found.state
        let new = Track(title: state.title, artist: state.artist, album: "", bundleID: found.target.bundleID)
        let trackChanged = new != track
        browserTarget = found.target
        track = new
        isPlaying = state.playing
        progress = state.duration > 0
            ? PlaybackProgress(position: state.position, duration: state.duration, updatedAt: Date())
            : nil
        guard trackChanged else { return }
        Task {
            let data = await Self.download(from: state.artwork)
            guard track == new else { return }
            await showArtwork(data)
        }
        onTrackChanged?()
    }

    private func skipVideo(by seconds: TimeInterval) {
        guard let progress else { return }
        seek(to: progress.position(at: Date(), isPlaying: isPlaying) + seconds)
    }

    private func runInBrowser(_ javaScript: String, _ target: BrowserVideo.Target) {
        guard let script = BrowserVideo.commandScript(javaScript, in: target) else { return }
        Task { _ = await Self.runAppleScript(script) }
    }

    // MARK: - Pochette

    private func loadArtwork() {
        guard let appName = runningPlayerName, let requested = track else { return }
        let isSpotify = requested.bundleID == "com.spotify.client"
        let property = isSpotify ? "artwork url" : "raw data of artwork 1"
        Task {
            var data: Data?
            if let output = await Self.runAppleScript("tell application \"\(appName)\" to return \(property) of current track") {
                data = isSpotify ? await Self.download(from: output) : Self.parseArtworkData(output)
            }
            // Le morceau a pu changer pendant l'attente : on ignore cette réponse périmée.
            guard track == requested else { return }
            await showArtwork(data)
        }
    }

    /// Affiche la pochette. Le calcul de sa couleur, plus coûteux, se fait hors du thread principal.
    func showArtwork(_ data: Data?) async {
        guard let data else {
            artworkData = nil
            artwork = nil
            accentColor = nil
            return
        }
        let color = await Task.detached(priority: .userInitiated) {
            Self.accentColor(of: data)
        }.value
        artworkData = data
        artwork = NSImage(data: data)
        accentColor = color
    }

    private nonisolated static func download(from address: String) async -> Data? {
        guard let url = URL(string: address), url.scheme == "https",
              let (data, _) = try? await URLSession.shared.data(from: url)
        else { return nil }
        return data
    }

    /// AppleScript affiche une image sous la forme «data JPEGFFD8…» : un code de 4 lettres,
    /// puis les octets en hexadécimal.
    nonisolated static func parseArtworkData(_ output: String) -> Data? {
        guard output.hasPrefix("«data "), output.hasSuffix("»") else { return nil }
        let hex = Array(output.dropFirst("«data ".count + 4).dropLast().utf8)
        guard !hex.isEmpty, hex.count.isMultiple(of: 2) else { return nil }

        var bytes = [UInt8]()
        bytes.reserveCapacity(hex.count / 2)
        for i in stride(from: 0, to: hex.count, by: 2) {
            guard let high = hexValue(hex[i]), let low = hexValue(hex[i + 1]) else { return nil }
            bytes.append(high << 4 | low)
        }
        return Data(bytes)
    }

    private nonisolated static func hexValue(_ character: UInt8) -> UInt8? {
        switch character {
        case UInt8(ascii: "0")...UInt8(ascii: "9"): return character - UInt8(ascii: "0")
        case UInt8(ascii: "A")...UInt8(ascii: "F"): return character - UInt8(ascii: "A") + 10
        case UInt8(ascii: "a")...UInt8(ascii: "f"): return character - UInt8(ascii: "a") + 10
        default: return nil
        }
    }

    /// Moyenne des pixels (`CIAreaAverage`), ravivée pour ne pas donner un gris terne.
    nonisolated static func accentColor(of data: Data) -> NSColor? {
        guard let image = CIImage(data: data),
              let filter = CIFilter(name: "CIAreaAverage", parameters: [
                  kCIInputImageKey: image,
                  kCIInputExtentKey: CIVector(cgRect: image.extent),
              ]),
              let output = filter.outputImage
        else { return nil }

        var pixel = [UInt8](repeating: 0, count: 4)
        CIContext(options: [.workingColorSpace: NSNull()]).render(
            output, toBitmap: &pixel, rowBytes: 4,
            bounds: CGRect(x: 0, y: 0, width: 1, height: 1),
            format: .RGBA8, colorSpace: nil
        )

        let average = NSColor(srgbRed: CGFloat(pixel[0]) / 255, green: CGFloat(pixel[1]) / 255,
                              blue: CGFloat(pixel[2]) / 255, alpha: 1)
        var hue: CGFloat = 0, saturation: CGFloat = 0, brightness: CGFloat = 0, alpha: CGFloat = 0
        average.getHue(&hue, saturation: &saturation, brightness: &brightness, alpha: &alpha)
        return NSColor(hue: hue, saturation: min(saturation * 1.4, 1), brightness: max(brightness, 0.7), alpha: 1)
    }

    // MARK: - AppleScript

    /// Lance `osascript` sur un thread secondaire. Un lecteur bloqué peut faire attendre
    /// AppleScript deux minutes : sur le thread principal, l'interface serait figée.
    private nonisolated static func runAppleScript(_ source: String) async -> String? {
        await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let process = Process()
                let output = Pipe()
                process.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
                process.arguments = ["-e", source]
                process.standardOutput = output
                process.standardError = FileHandle.nullDevice
                do {
                    try process.run()
                } catch {
                    continuation.resume(returning: nil)
                    return
                }
                // Lire avant d'attendre la fin : une pochette peut remplir le tuyau et tout bloquer.
                let data = output.fileHandleForReading.readDataToEndOfFile()
                process.waitUntilExit()
                let text = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
                continuation.resume(returning: process.terminationStatus == 0 ? text : nil)
            }
        }
    }

    // MARK: - Icône de l'app qui joue

    func icon(for bundleID: String) -> NSImage? {
        if let cached = iconCache[bundleID] { return cached }
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return nil }
        let icon = NSWorkspace.shared.icon(forFile: url.path)
        iconCache[bundleID] = icon
        return icon
    }
}

/// Fenêtres de Spotify, lues par l'API d'accessibilité (permission Accessibilité).
@MainActor
private struct SpotifyWindows {
    let app: AXUIElement

    init(pid: pid_t) { app = AXUIElementCreateApplication(pid) }

    /// Vrai si toutes les fenêtres sont réduites dans le Dock (et qu'il y en a au moins une).
    var allMinimized: Bool {
        let windows = elements(app, kAXWindowsAttribute)
        return !windows.isEmpty && windows.allSatisfy { bool($0, kAXMinimizedAttribute) }
    }

    var hasFocusedWindow: Bool {
        guard let window = focusedWindow else { return false }
        return !bool(window, kAXMinimizedAttribute)
    }

    func restoreFirstWindow() {
        guard let window = elements(app, kAXWindowsAttribute).first else { return }
        AXUIElementSetAttributeValue(window, kAXMinimizedAttribute as CFString, kCFBooleanFalse)
        AXUIElementPerformAction(window, kAXRaiseAction as CFString)
    }

    func minimizeFocusedWindow() {
        guard let window = focusedWindow else { return }
        AXUIElementSetAttributeValue(window, kAXMinimizedAttribute as CFString, kCFBooleanTrue)
    }

    private var focusedWindow: AXUIElement? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXFocusedWindowAttribute as CFString, &value) == .success,
              let value, CFGetTypeID(value) == AXUIElementGetTypeID()
        else { return nil }
        return (value as! AXUIElement)
    }

    private func elements(_ element: AXUIElement, _ attribute: String) -> [AXUIElement] {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success else { return [] }
        return value as? [AXUIElement] ?? []
    }

    private func bool(_ element: AXUIElement, _ attribute: String) -> Bool {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute as CFString, &value) == .success else { return false }
        return (value as? Bool) ?? false
    }
}
