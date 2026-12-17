import SwiftUI

// `NSObject` est nécessaire pour que le timer appelle une méthode par `#selector`.
@MainActor
final class NotchViewModel: NSObject, ObservableObject {
    enum State { case closed, open }

    @Published var state: State = .closed
    @Published var geometry: NotchGeometry
    /// Activités brèves en attente : la première est affichée, puis retirée à la fin de sa durée.
    @Published private(set) var transientQueue: [any Activity] = []
    /// Ligne de volume sous les commandes de lecture.
    @Published var showsVolumeControl = false
    /// Avec de la musique, affiche les événements à la place du lecteur.
    @Published var showsCalendar = false
    @Published var showsShelf = false
    @Published var showsTimer = false
    @Published var showsClipboard = false
    /// Nouveautés de la version qui vient d'être installée, affichées une fois.
    @Published var whatsNew: WhatsNew?
    @Published var showsWhatsNew = false
    /// Option enfoncée au-dessus de l'île : une poignée montre qu'on peut l'agrandir en glissant.
    @Published var showsResizeHint = false
    /// Revient à la page principale (musique ou repos).
    func closePages() {
        showsCalendar = false
        showsShelf = false
        showsTimer = false
        showsClipboard = false
        showsWhatsNew = false
    }

    /// Appelé quand les nouveautés sont prêtes : la fenêtre ouvre l'île pour les montrer.
    var onWhatsNew: (() -> Void)?

    let calls = CallManager()
    let focus = FocusManager()
    let camera = CameraManager()
    let audioLevel = AudioLevelManager()
    let weather = WeatherManager()
    let lyrics = LyricsManager()
    let shelf = ShelfManager()
    let calendar = CalendarManager()
    let chime = ChimeManager()
    let media = MediaManager()
    let battery = BatteryManager()
    let hud = HUDManager()
    let bluetooth = BluetoothManager()
    let timer = TimerManager()
    let updates = UpdateManager()
    let downloads = DownloadManager()
    let clipboard = ClipboardManager()
    let nowPlayingWidget = NowPlayingWidgetWriter()

    // Rayons de la forme (fermée / ouverte)
    let closedTopRadius: CGFloat = 6
    let closedBottomRadius: CGFloat = 10
    let openTopRadius: CGFloat = 9
    let openBottomRadius: CGFloat = 26

    /// Taille de l'île ouverte sans le réglage de taille : 345 points visibles, car la forme
    /// retire `openTopRadius` de chaque côté.
    var defaultOpenSize: CGSize {
        CGSize(width: 345 + 2 * openTopRadius, height: showsVolumeControl ? 205 : 174)
    }

    var openSize: CGSize {
        let defaults = UserDefaults.standard
        return CGSize(width: defaultOpenSize.width + defaults.double(forKey: SettingsKey.openWidthOffset),
                      height: defaultOpenSize.height + defaults.double(forKey: SettingsKey.openHeightOffset))
    }

    /// Le contenu ouvert est prévu pour la taille par défaut : rognée, l'île le réduit d'autant ;
    /// agrandie dans les deux sens, elle l'agrandit. Élargie seulement, le contenu s'étire.
    /// Rognée en hauteur, seul l'espace sous l'encoche compte : l'encoche, elle, ne rétrécit pas.
    var openContentScale: CGFloat {
        let size = openSize, base = defaultOpenSize, notch = geometry.notchSize.height
        let scale = min(size.width / base.width, size.height / base.height)
        guard scale < 1 else { return min(scale, 1.4) }
        let below = (size.height - notch) / max(base.height - notch, 1)
        return max(min(size.width / base.width, below), 0.5)
    }

    /// La pochette de la musique se place à côté de l'encoche. Le contenu rétrécit avec l'île,
    /// pas l'encoche : une île étroite n'a plus la place, la pochette descend alors sous l'encoche.
    var artworkFitsBesideNotch: Bool {
        let scale = openContentScale
        let notchLeft = openSize.width / scale / 2 - geometry.notchSize.width / scale / 2
        return 18 + openTopRadius + 56 + 6 <= notchLeft
    }

    /// Les deux boutons de page (30 points et 4 d'écart) tiennent à droite de l'encoche. Sinon,
    /// sur une île rognée en largeur, le premier passerait à moitié sous la caméra : ils descendent.
    var pageButtonsFitBesideNotch: Bool {
        let scale = openContentScale
        let notchRight = openSize.width / scale / 2 - geometry.notchSize.width / scale / 2
        return openTopRadius + 8 + 64 <= notchRight
    }

    /// Décalage du contenu réduit : la bande de l'encoche garde sa hauteur réelle, sinon la
    /// pochette et le titre remonteraient sous la barre des menus.
    var openContentTop: CGFloat {
        geometry.notchSize.height * max(0, 1 - openContentScale)
    }

    /// Hauteur de la ligne de l'activité, à côté de l'encoche.
    var closedRowHeight: CGFloat {
        guard displayed != nil else { return geometry.notchSize.height }
        return max(geometry.notchSize.height + UserDefaults.standard.double(forKey: SettingsKey.activeHeightOffset), 1)
    }

    /// Réduction du contenu fermé quand le réglage « avec une activité » rogne les côtés ou la hauteur.
    var closedContentScale: CGFloat {
        guard let displayed, displayed.closedWing > 0, geometry.notchSize.height > 0 else { return 1 }
        let wing = displayed.closedWing + UserDefaults.standard.double(forKey: SettingsKey.activeWidthOffset) / 2
        return max(min(1, wing / displayed.closedWing, closedRowHeight / geometry.notchSize.height), 0.3)
    }

    /// Hauteur ajoutée sous l'encoche quand l'activité affichée a une ligne en plus.
    let closedFooterHeight: CGFloat = 22

    private var transientTimer: Timer?

    init(geometry: NotchGeometry) {
        self.geometry = geometry
        super.init()
        media.onNowPlayingChanged = { [weak self] in self?.exportNowPlaying() }
        lyrics.onLinesChanged = { [weak self] in self?.exportNowPlaying() }
        // Un réglage changé (paroles, avance, couleur…) doit aussi arriver aux widgets.
        NotificationCenter.default.addObserver(self, selector: #selector(defaultsChanged),
                                               name: UserDefaults.didChangeNotification, object: nil)
        exportWidgetStyle()
    }

    /// macOS peut prévenir depuis un autre thread : on revient sur le principal.
    @objc nonisolated private func defaultsChanged() {
        Task { @MainActor in
            self.exportWidgetStyle()
            self.exportNowPlaying()
        }
    }

    private var writtenWidgetStyle: WidgetStyle?

    /// Couleur et fond des widgets. N'écrit que si quelque chose a changé : la notification
    /// des réglages arrive souvent, pour des réglages qui ne concernent pas les widgets.
    private func exportWidgetStyle() {
        let defaults = UserDefaults.standard
        let style = WidgetStyle(accent: defaults.string(forKey: SettingsKey.accentColor) ?? NotchletStyle.defaultAccentHex,
                                artworkBackground: defaults.bool(forKey: SettingsKey.widgetArtworkBackground))
        guard style != writtenWidgetStyle else { return }
        writtenWidgetStyle = style
        DeskWidgetFiles.write(style, to: "style.json", kind: nil)
    }

    /// Transmet le morceau au widget de bureau, avec ses paroles si le réglage est activé.
    private func exportNowPlaying() {
        let defaults = UserDefaults.standard
        let lyricsEnabled = defaults.bool(forKey: SettingsKey.lyricsEnabled) && defaults.bool(forKey: SettingsKey.widgetLyrics)
        if lyricsEnabled {
            // L'île ne charge les paroles qu'ouverte ; le widget les veut dès le changement de morceau.
            Task { await lyrics.load(for: media.track, duration: media.progress?.duration) }
        }
        // Le widget compare la position du morceau à l'heure de chaque ligne : on y intègre l'avance réglée.
        let offset = defaults.double(forKey: SettingsKey.lyricsOffset)
        let lines = lyricsEnabled && !lyrics.lines.isEmpty
            ? lyrics.lines.map { NowPlayingSnapshot.Line(time: $0.time - offset, text: $0.text) }
            : nil
        let snapshot = media.track.map {
            NowPlayingSnapshot(title: $0.title, artist: $0.artist, isPlaying: media.isPlaying,
                               position: media.progress?.position, duration: media.progress?.duration,
                               updatedAt: media.progress?.updatedAt, lyrics: lines)
        }
        nowPlayingWidget.update(snapshot, artwork: media.artworkData)
    }

    var topRadius: CGFloat { state == .open ? openTopRadius : closedTopRadius }
    var bottomRadius: CGFloat { state == .open ? openBottomRadius : closedBottomRadius }

    var closedSize: CGSize {
        var width = geometry.notchSize.width + 2 * closedTopRadius
        if let displayed {
            // Réglage « Avec une activité » : il s'ajoute à celui de l'encoche au repos.
            let offset = UserDefaults.standard.double(forKey: SettingsKey.activeWidthOffset)
            width += 2 * max(displayed.closedWing + offset / 2, 0)
        }
        let footer = displayed?.closedFooter == nil ? 0 : closedFooterHeight
        return CGSize(width: width, height: closedRowHeight + footer)
    }

    var currentSize: CGSize { state == .open ? openSize : closedSize }

    // MARK: - Activités

    /// Une activité brève passe avant l'activité de fond, puis celle-ci revient.
    var displayed: (any Activity)? { transientQueue.first ?? background }

    /// Un appel en cours passe avant les autres activités de fond.
    var isCallActive: Bool { calls.callStart != nil || calls.incoming != nil }

    private var background: (any Activity)? {
        let candidates = backgroundCandidates
        // Mode Duo : les deux premières activités se partagent l'île, la seconde à gauche
        // (la pochette garde sa place habituelle), la plus importante à droite.
        if UserDefaults.standard.bool(forKey: SettingsKey.duoEnabled), candidates.count >= 2,
           candidates[0].compactView != nil, candidates[1].compactView != nil {
            return DuoActivity(left: candidates[1], right: candidates[0])
        }
        return candidates.first
    }

    /// Activités de fond, de la plus importante à la moins importante.
    private var backgroundCandidates: [any Activity] {
        var candidates: [any Activity] = []
        if isCallActive { candidates.append(CallActivity(calls: calls)) }
        if timer.isActive { candidates.append(TimerActivity(timer: timer)) }
        if downloads.current != nil { candidates.append(DownloadActivity(downloads: downloads)) }
        let idle = UserDefaults.standard.string(forKey: SettingsKey.idleActivity)
        if idle == IdleActivity.calendar.rawValue, calendar.nextTimedEvent() != nil {
            candidates.append(CalendarIdleActivity(calendar: calendar))
        } else if idle != IdleActivity.none.rawValue, media.track != nil {
            candidates.append(MusicActivity(media: media, levels: audioLevel))
        }
        return candidates
    }

    /// Vérifie au lancement s'il existe une nouvelle version, et la signale une seule fois.
    func startUpdates() {
        updates.onUpdateFound = { [weak self] version in
            let defaults = UserDefaults.standard
            guard defaults.string(forKey: SettingsKey.updateNotifiedVersion) != version else { return }
            defaults.set(version, forKey: SettingsKey.updateNotifiedVersion)
            self?.enqueue(UpdateActivity(version: version))
        }
        if UserDefaults.standard.bool(forKey: SettingsKey.updateCheckEnabled) { updates.check() }

        // Premier lancement d'une version plus récente : on montre ses nouveautés. Une première
        // installation n'a rien à comparer, elle ne montre rien.
        let defaults = UserDefaults.standard
        let current = updates.currentVersion
        let last = defaults.string(forKey: SettingsKey.lastLaunchedVersion)
        defaults.set(current, forKey: SettingsKey.lastLaunchedVersion)
        // Comme la recherche de mise à jour : sans elle, Notchlet ne contacte pas GitHub.
        guard let last, UpdateManager.isVersion(current, newerThan: last),
              defaults.bool(forKey: SettingsKey.updateCheckEnabled) else { return }
        Task {
            guard let notes = await updates.releaseNotes(for: current) else { return }
            whatsNew = notes
            onWhatsNew?()
        }
    }

    func startFiles() {
        shelf.onFilesChanged = { [weak self] in self?.exportShelf() }
        exportShelf()
        shelf.onScreenshot = { [weak self] url in
            self?.enqueue(ScreenshotActivity(url: url))
        }
        shelf.startScreenshots()
        downloads.onFinished = { [weak self] name in
            self?.enqueue(DownloadDoneActivity(name: name))
        }
        downloads.start()
    }

    func startTimer() {
        timer.onFinished = { [weak self] in
            self?.enqueue(TimerDoneActivity())
        }
        timer.onChange = { [weak self] in self?.exportTimer() }
        exportTimer()
    }

    /// Transmet le minuteur au widget de bureau : sa fin suffit, le widget décompte seul.
    private func exportTimer() {
        let snapshot = timer.isActive
            ? TimerSnapshot(endDate: timer.endDate, pausedRemaining: timer.pausedRemaining, total: timer.total)
            : nil
        DeskWidgetFiles.write(snapshot, to: "timer.json", kind: TimerSnapshot.kind)
    }

    private var shelfExport: Task<Void, Never>?

    /// Transmet au widget les derniers fichiers de l'étagère avec leur aperçu. Le widget, dans son
    /// bac à sable, ne peut pas lire les fichiers eux-mêmes : on lui donne des images toutes faites.
    private func exportShelf() {
        shelfExport?.cancel()
        let urls = Array(shelf.files.suffix(ShelfSnapshot.maxFiles).reversed())
        let count = shelf.files.count
        shelfExport = Task { [shelf] in
            var images: [Data?] = []
            for url in urls {
                let image = await shelf.thumbnail(for: url, size: CGSize(width: 64, height: 64)) ?? shelf.icon(for: url)
                images.append(DeskWidgetFiles.png(image, side: 128))
            }
            guard !Task.isCancelled else { return }
            DeskWidgetFiles.writeShelf(names: urls.map(\.lastPathComponent), images: images, count: count)
        }
    }

    func startFocus() {
        focus.onChange = { [weak self] mode in
            self?.enqueue(FocusActivity(mode: mode))
        }
        focus.start()
    }

    func startCamera() {
        camera.onChange = { [weak self] isOn in
            self?.enqueue(CameraActivity(isOn: isOn))
        }
        camera.start()
    }

    func startWeatherAndAudio() {
        weather.start()
        audioLevel.start()
        media.onPlaybackChanged = { [weak self] in
            guard let self else { return }
            self.audioLevel.setPlaying(self.media.isPlaying)
        }
    }

    /// Page des événements, ouverte par son bouton. Sans musique, l'accueil montre déjà le prochain.
    var showsCalendarPage: Bool { showsCalendar }

    func startCalendar() {
        calendar.onReminder = { [weak self] event in
            self?.enqueue(CalendarReminderActivity(
                event: event,
                duration: UserDefaults.standard.double(forKey: SettingsKey.calendarAlertDuration)
            ))
        }
        calendar.start()
        chime.start()
    }

    /// Branche les alertes de batterie sur la file. Séparé de `init` pour que les tests
    /// ne déclenchent ni alerte ni son selon l'état réel de la batterie.
    func startBatteryAlerts() {
        battery.onAlert = { [weak self] alert in
            let defaults = UserDefaults.standard
            self?.enqueue(BatteryAlertActivity(
                alert: alert,
                duration: defaults.double(forKey: SettingsKey.batteryAlertDuration),
                showsPercentage: !defaults.bool(forKey: SettingsKey.batteryHidesPercentage)
            ))
        }
        battery.update()
    }

    func startHUD() {
        hud.onActivity = { [weak self] activity in
            self?.showImmediately(activity)
        }
        hud.start()
    }

    func startBluetooth() {
        bluetooth.onActivity = { [weak self] activity in
            self?.enqueue(activity)
        }
        bluetooth.start()
    }

    /// Affiche l'activité tout de suite, sans attendre la file : un HUD doit répondre à
    /// l'appui. Elle remplace une activité de même genre et relance la durée d'affichage.
    func showImmediately(_ activity: any Activity) {
        transientQueue.removeAll { $0.id == activity.id }
        transientQueue.insert(activity, at: 0)
        startTransientTimer()
    }

    func enqueue(_ activity: any Activity) {
        // Brancher et débrancher plusieurs fois ne doit pas empiler la même alerte.
        guard !transientQueue.contains(where: { $0.id == activity.id }) else { return }
        transientQueue.append(activity)
        if transientQueue.count == 1 { startTransientTimer() }
    }

    /// Retire l'activité brève affichée et passe à la suivante.
    @objc func finishCurrentTransient() {
        transientTimer?.invalidate()
        transientTimer = nil
        guard !transientQueue.isEmpty else { return }
        transientQueue.removeFirst()
        if !transientQueue.isEmpty { startTransientTimer() }
    }

    private func startTransientTimer() {
        transientTimer?.invalidate()
        guard let current = transientQueue.first else { return }
        let timer = Timer(timeInterval: current.displayDuration, target: self,
                          selector: #selector(finishCurrentTransient), userInfo: nil, repeats: false)
        // Mode `.common` : le timer continue de tourner pendant un survol ou un défilement.
        RunLoop.main.add(timer, forMode: .common)
        transientTimer = timer
    }
}
