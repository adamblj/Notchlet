import AppKit
import SwiftUI

/// NSHostingView qui accepte le premier clic : les boutons marchent
/// sans devoir d'abord "activer" la fenêtre.
final class NotchHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

@MainActor
final class NotchWindowController: NSObject {
    /// Taille fixe de la fenêtre transparente (plus grande que l'île ouverte).
    private static let windowSize = CGSize(width: 680, height: 280)

    private let panel: NSPanel
    private let viewModel: NotchViewModel
    private var screen: NSScreen
    private var mouseTimer: Timer?
    private var mouseMonitors: [Any] = []
    private var lastMouseCheck = Date.distantPast
    private var hoverTimer = HoverTimer()
    /// Balayage en cours, s'il a commencé sur l'île.
    private var swipe: SwipeDetector?
    /// Après une fermeture par balayage, la souris doit quitter la zone : sinon le survol
    /// rouvrirait l'île aussitôt.
    private var hoverBlocked = false
    private var scrollMonitors: [Any] = []
    /// Jusqu'à cette date, l'île reste ouverte même sans la souris (aperçu rapide).
    private var peekEnd = Date.distantPast
    private let hotKey = HotKeyManager()
    /// Ouverte au clavier : l'île attend que la souris passe dessus, ou le raccourci, pour se fermer.
    private var openedByShortcut = false
    /// Dernier état connu du presse-papiers de glissement, pour repérer un nouveau glissement.
    private var lastDragChange = 0
    /// Redimensionnement à la souris en cours (⌥ + glisser).
    private var resize: NotchResize?
    /// Un menu est ouvert : l'île reste ouverte même si la souris en sort.
    private var isMenuOpen = false

    override init() {
        screen = NotchGeometry.targetScreen()
        viewModel = NotchViewModel(geometry: .from(screen))

        panel = NSPanel(
            contentRect: .zero,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        super.init()

        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.isMovable = false
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
        // Au-dessus de la barre des menus pour recouvrir l'encoche.
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 3)
        // Fermée, l'île laisse passer les clics (la barre des menus reste utilisable).
        panel.ignoresMouseEvents = true

        let host = NotchHostingView(rootView: NotchView(
            vm: viewModel,
            media: viewModel.media,
            battery: viewModel.battery,
            calendar: viewModel.calendar,
            weather: viewModel.weather,
            shelf: viewModel.shelf,
            calls: viewModel.calls,
            timer: viewModel.timer,
            downloads: viewModel.downloads
        ))
        host.sizingOptions = []
        panel.contentView = host

        // Un réglage vient de changer : on l'applique tout de suite.
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(applySettings),
            name: UserDefaults.didChangeNotification,
            object: nil
        )
    }

    func show() {
        applySettings()
        panel.orderFrontRegardless()
        startMouseTracking()
        startSwipeTracking()
        startResizeTracking()
        viewModel.startBatteryAlerts()
        viewModel.startHUD()
        viewModel.startBluetooth()
        viewModel.startCalendar()
        viewModel.startWeatherAndAudio()
        viewModel.startFocus()
        viewModel.startCamera()
        viewModel.startTimer()
        viewModel.onWhatsNew = { [weak self] in
            guard let self, self.viewModel.state == .closed else { return }
            self.peekEnd = Date().addingTimeInterval(10)
            self.setState(.open)
            self.viewModel.showsWhatsNew = true
        }
        viewModel.startUpdates()
        viewModel.startFiles()
        viewModel.clipboard.start()
        // Un menu ouvert depuis l'île (Partager…) sort de sa zone : l'île l'attend avant de se fermer.
        NotificationCenter.default.addObserver(self, selector: #selector(menuBegan),
                                               name: NSMenu.didBeginTrackingNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(menuEnded),
                                               name: NSMenu.didEndTrackingNotification, object: nil)
        viewModel.calls.start()
        // L'île reste ouverte tant que l'appel sonne : les boutons doivent rester accessibles.
        viewModel.calls.onIncoming = { [weak self] in
            self?.peekEnd = Date().addingTimeInterval(30)
            self?.setState(.open)
        }
        viewModel.media.onTrackChanged = { [weak self] in self?.showQuickPeek() }
        hotKey.onPress = { [weak self] in self?.handleShortcut($0) }
    }

    /// Le raccourci de l'île l'ouvre ou la ferme. Celui d'une page l'ouvre directement sur
    /// cette page, ou referme l'île si elle l'affiche déjà.
    private func handleShortcut(_ target: ShortcutTarget) {
        guard panel.isOnActiveSpace else { return }
        let showsTarget: Bool
        switch target {
        case .island: showsTarget = true
        case .shelf: showsTarget = viewModel.showsShelf
        case .clipboard: showsTarget = viewModel.showsClipboard
        case .timer: showsTarget = viewModel.showsTimer
        }
        if viewModel.state == .open && showsTarget {
            openedByShortcut = false
            peekEnd = .distantPast
            setState(.closed)
            return
        }
        if viewModel.state == .closed {
            openedByShortcut = true
            peekEnd = .distantFuture
            setState(.open)
        }
        guard target != .island else { return }
        viewModel.closePages()
        switch target {
        case .island: break
        case .shelf: viewModel.showsShelf = true
        case .clipboard: viewModel.showsClipboard = true
        case .timer: viewModel.showsTimer = true
        }
    }

    /// Raccourcis à enregistrer d'après les réglages : une page absente de l'île n'en a pas.
    private var hotKeys: [HotKey] {
        let defaults = UserDefaults.standard
        var keys: [HotKey] = []
        let shortcut = IslandShortcut(rawValue: defaults.string(forKey: SettingsKey.islandShortcut) ?? "") ?? .none
        if let (code, modifiers) = HotKeyManager.keys(for: shortcut) {
            keys.append(HotKey(target: .island, keyCode: code, modifiers: modifiers))
        }
        guard defaults.bool(forKey: SettingsKey.pageShortcutsEnabled) else { return keys }
        if defaults.bool(forKey: SettingsKey.shelfEnabled) { keys += [HotKeyManager.pageKey(for: .shelf)].compactMap { $0 } }
        if defaults.bool(forKey: SettingsKey.clipboardEnabled) { keys += [HotKeyManager.pageKey(for: .clipboard)].compactMap { $0 } }
        keys += [HotKeyManager.pageKey(for: .timer)].compactMap { $0 }
        return keys
    }

    var hud: HUDManager { viewModel.hud }
    var bluetooth: BluetoothManager { viewModel.bluetooth }
    var calendar: CalendarManager { viewModel.calendar }
    var weather: WeatherManager { viewModel.weather }
    var focus: FocusManager { viewModel.focus }
    var updates: UpdateManager { viewModel.updates }

    @objc private func applySettings() {
        // Sans `.fullScreenAuxiliary`, macOS n'affiche pas la fenêtre dans les espaces plein écran.
        var behavior: NSWindow.CollectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
        if !UserDefaults.standard.bool(forKey: SettingsKey.hideInFullscreen) {
            behavior.insert(.fullScreenAuxiliary)
        }
        panel.collectionBehavior = behavior
        hotKey.apply(hotKeys)
        reposition()
    }

    func reposition() {
        screen = NotchGeometry.targetScreen()
        viewModel.geometry = .from(screen)

        let size = Self.windowSize
        let frame = screen.frame
        panel.setFrame(
            NSRect(x: frame.midX - size.width / 2,
                   y: frame.maxY - size.height,
                   width: size.width,
                   height: size.height),
            display: true
        )
    }

    // MARK: - Survol de la souris

    /// Économie d'énergie : la position de la souris n'est lue 10 fois/s que lorsqu'elle est
    /// près de l'île ou que l'île est ouverte. Le reste du temps, Notchlet attend un mouvement
    /// de la souris (moniteur global, sans permission) au lieu de se réveiller en boucle.
    private func startMouseTracking() {
        let mask: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged]
        let global = NSEvent.addGlobalMonitorForEvents(matching: mask) { [weak self] _ in
            self?.mouseMoved()
        }
        let local = NSEvent.addLocalMonitorForEvents(matching: mask) { [weak self] event in
            self?.mouseMoved()
            return event
        }
        mouseMonitors = [global, local].compactMap { $0 }
        wakeMouseTracking()
    }

    /// Un mouvement de souris pendant le repos : on reprend le suivi s'il approche de l'île.
    private func mouseMoved() {
        guard mouseTimer == nil else { return }
        let now = Date()
        // Au plus 10 vérifications par seconde, même si la souris envoie 120 événements.
        guard now.timeIntervalSince(lastMouseCheck) >= 0.1 else { return }
        lastMouseCheck = now
        if viewModel.state == .open || activeZone.insetBy(dx: -30, dy: -30).contains(NSEvent.mouseLocation) {
            wakeMouseTracking()
        }
    }

    private func wakeMouseTracking() {
        guard mouseTimer == nil else { return }
        let timer = Timer(timeInterval: 0.1, target: self,
                          selector: #selector(pollMouse), userInfo: nil, repeats: true)
        RunLoop.main.add(timer, forMode: .common)
        mouseTimer = timer
        pollMouse()
    }

    private func sleepMouseTracking() {
        mouseTimer?.invalidate()
        mouseTimer = nil
        setResizeHint(false)
    }

    /// N'écrit que si la valeur change : sinon SwiftUI redessinerait l'île 10 fois par seconde.
    private func setResizeHint(_ isVisible: Bool) {
        if viewModel.showsResizeHint != isVisible { viewModel.showsResizeHint = isVisible }
    }

    @objc private func pollMouse() {
        // Île masquée (plein écran) : le survol ne doit rien déclencher.
        // Pendant un redimensionnement, l'île garde son état même si la souris sort de la zone.
        guard panel.isOnActiveSpace, resize == nil else {
            // Pendant un redimensionnement, le suivi continue : l'île devra se refermer après.
            if resize == nil { sleepMouseTracking() }
            return
        }
        let isInZone = activeZone.contains(NSEvent.mouseLocation)
        detectFileDrag(isInZone: isInZone)
        // Lire les touches enfoncées ne demande aucune permission, contrairement à les surveiller.
        setResizeHint(NSEvent.modifierFlags.contains(.option) && islandFrame.contains(NSEvent.mouseLocation))

        let defaults = UserDefaults.standard

        switch viewModel.state {
        case .closed:
            if !isInZone { hoverBlocked = false }
            let canHover = isInZone && !hoverBlocked && defaults.bool(forKey: SettingsKey.expandOnHover)
            let delay = defaults.double(forKey: SettingsKey.hoverDelay)
            if hoverTimer.update(isInside: canHover, now: Date(), delay: delay) {
                setState(.open)
                playHaptic()
            }

        case .open:
            // Ouverte au clavier puis survolée : elle se referme ensuite comme au survol.
            if openedByShortcut && isInZone {
                openedByShortcut = false
                peekEnd = .distantPast
            }
            if !isInZone && Date() >= peekEnd && !isMenuOpen { setState(.closed) }
        }
        // Fermée et souris loin : plus rien à suivre avant le prochain mouvement.
        if viewModel.state == .closed && !isInZone { sleepMouseTracking() }
    }

    /// Pipette : `NSColorSampler` affiche la loupe de macOS, sans permission (pas besoin
    /// d'enregistrer l'écran). Le code de la couleur est copié, et l'île le montre.
    func pickColor() {
        NSColorSampler().show { [weak self] color in
            guard let color else { return } // Échap : rien n'a été choisi.
            Task { @MainActor in
                let activity = ColorPickedActivity(color: color)
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(activity.hex, forType: .string)
                self?.viewModel.enqueue(activity)
            }
        }
    }

    @objc private func menuBegan() { isMenuOpen = true }
    @objc private func menuEnded() { isMenuOpen = false }

    /// Fermée, l'île ignore la souris et ne recevrait pas un fichier glissé : on repère le
    /// glissement ici, puis on l'ouvre sur l'étagère. On lit seulement le type du contenu :
    /// fichier, lien ou texte.
    private func detectFileDrag(isInZone: Bool) {
        let board = NSPasteboard(name: .drag)
        guard NSEvent.pressedMouseButtons != 0 else {
            lastDragChange = board.changeCount
            return
        }
        guard isInZone, board.changeCount != lastDragChange,
              UserDefaults.standard.bool(forKey: SettingsKey.shelfEnabled),
              board.canReadObject(forClasses: [NSURL.self, NSString.self], options: nil)
        else { return }
        lastDragChange = board.changeCount
        setState(.open)
        viewModel.closePages()
        viewModel.showsShelf = true
    }

    /// Ouvre l'île quelques secondes quand le morceau change.
    private func showQuickPeek() {
        let defaults = UserDefaults.standard
        guard defaults.bool(forKey: SettingsKey.quickPeekEnabled),
              viewModel.state == .closed, panel.isOnActiveSpace
        else { return }
        peekEnd = Date().addingTimeInterval(defaults.double(forKey: SettingsKey.quickPeekDuration))
        setState(.open)
    }

    /// Une petite vibration du trackpad, sur les Mac qui en sont équipés.
    private func playHaptic() {
        guard UserDefaults.standard.bool(forKey: SettingsKey.hapticFeedback) else { return }
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now)
    }

    /// Zone où la souris agit sur l'île : un peu plus large que l'île elle-même.
    private var activeZone: NSRect {
        let frame = screen.frame
        switch viewModel.state {
        case .closed:
            let size = viewModel.closedSize
            return NSRect(x: frame.midX - size.width / 2 - 10,
                          y: frame.maxY - size.height - 4,
                          width: size.width + 20,
                          height: size.height + 10)
        case .open:
            let size = viewModel.openSize
            return NSRect(x: frame.midX - size.width / 2 - 24,
                          y: frame.maxY - size.height - 24,
                          width: size.width + 48,
                          height: size.height + 30)
        }
    }

    private func setState(_ newState: NotchViewModel.State) {
        guard viewModel.state != newState else { return }
        // L'île sort de l'encoche avec un ressort un peu élastique, puis y rentre plus vite et
        // sans rebond : on regarde ce qui apparaît plus longtemps que ce qui part.
        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        let animation: Animation = reduceMotion ? .easeInOut(duration: 0.2)
            : newState == .open ? .spring(response: 0.45, dampingFraction: 0.7)
            : .spring(response: 0.32, dampingFraction: 0.9)
        withAnimation(animation) {
            viewModel.state = newState
        }
        panel.ignoresMouseEvents = (newState == .closed)
        if newState == .open {
            // Ouverte autrement qu'au survol (appel, aperçu, balayage) : il faut suivre la
            // souris pour savoir quand la refermer.
            wakeMouseTracking()
            viewModel.media.refreshProgress()
            viewModel.media.refreshPlaybackModes()
        } else {
            viewModel.showsVolumeControl = false
            viewModel.closePages()
            openedByShortcut = false
        }
    }

    // MARK: - Redimensionnement à la souris

    /// Comme pour le défilement : moniteur global quand l'île fermée laisse passer les clics,
    /// local quand elle est ouverte. Suivre les clics ne demande pas de permission.
    private func startResizeTracking() {
        let mask: NSEvent.EventTypeMask = [.leftMouseDown, .leftMouseDragged, .leftMouseUp]
        let global = NSEvent.addGlobalMonitorForEvents(matching: mask) { [weak self] event in
            self?.handleResize(event)
        }
        // Le clic qui redimensionne ne doit pas aussi appuyer sur un bouton de l'île.
        let local = NSEvent.addLocalMonitorForEvents(matching: mask) { [weak self] event in
            self?.handleResize(event) == true ? nil : event
        }
        scrollMonitors += [global, local].compactMap { $0 }
    }

    /// Renvoie `true` si l'événement sert au redimensionnement.
    @discardableResult
    private func handleResize(_ event: NSEvent) -> Bool {
        let point = NSEvent.mouseLocation
        switch event.type {
        case .leftMouseDown:
            guard panel.isOnActiveSpace, event.modifierFlags.contains(.option), islandFrame.contains(point) else { return false }
            let mode: NotchResize.Mode = viewModel.state == .open ? .open : viewModel.displayed == nil ? .idle : .active
            resize = NotchResize(mode: mode, start: point, centerX: screen.frame.midX, defaults: .standard)
            return true
        case .leftMouseDragged:
            guard let resize else { return false }
            resize.apply(at: point, to: .standard)
            return true
        case .leftMouseUp:
            guard resize != nil else { return false }
            resize = nil
            return true
        default:
            return false
        }
    }

    /// L'île telle qu'elle est dessinée, sans la marge de survol.
    private var islandFrame: NSRect {
        let size = viewModel.currentSize
        let frame = screen.frame
        return NSRect(x: frame.midX - size.width / 2, y: frame.maxY - size.height,
                      width: size.width, height: size.height)
    }

    // MARK: - Gestes au trackpad

    /// Île fermée, la fenêtre ignore la souris : le moniteur global voit le défilement
    /// destiné aux autres apps. Île ouverte, c'est le moniteur local qui le reçoit.
    /// Suivre le défilement ne demande pas la permission Accessibilité.
    private func startSwipeTracking() {
        let global = NSEvent.addGlobalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
            self?.handleScroll(event)
        }
        let local = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
            self?.handleScroll(event)
            return event
        }
        scrollMonitors = [global, local].compactMap { $0 }
    }

    private func handleScroll(_ event: NSEvent) {
        // `hasPreciseScrollingDeltas` écarte la molette ; `momentumPhase` écarte l'inertie
        // qui continue après que les doigts ont quitté le trackpad.
        guard panel.isOnActiveSpace, event.hasPreciseScrollingDeltas, event.momentumPhase == [] else { return }

        if event.phase == .began {
            swipe = activeZone.contains(NSEvent.mouseLocation) ? SwipeDetector() : nil
        }
        // Avec le défilement naturel, le signe des valeurs suit les doigts ; sinon il est inversé.
        let defaults = UserDefaults.standard
        let deviceSign: CGFloat = event.isDirectionInvertedFromDevice ? 1 : -1
        let sign = defaults.bool(forKey: SettingsKey.naturalMovement) ? -deviceSign : deviceSign
        let detected = swipe?.update(fingerX: event.scrollingDeltaX * sign,
                                     fingerY: event.scrollingDeltaY * sign)
        let canToggle = defaults.bool(forKey: SettingsKey.swipeToOpen)
        // Hors de la page musique (étagère, règle du minuteur…), un glissement horizontal fait
        // défiler la page : il ne doit pas changer de morceau en même temps.
        let onOtherPage = viewModel.state == .open && (viewModel.showsShelf || viewModel.showsTimer
            || viewModel.showsClipboard || viewModel.showsCalendar)
        let canSkip = defaults.bool(forKey: SettingsKey.swipeToSkip) && !onOtherPage
        switch detected {
        case .down where canToggle:
            setState(.open)
            playHaptic()
        case .up where canToggle:
            hoverBlocked = true
            peekEnd = .distantPast
            setState(.closed)
            playHaptic()
        case .left where canSkip:
            viewModel.media.next()
            playHaptic()
        case .right where canSkip:
            viewModel.media.previous()
            playHaptic()
        default:
            break
        }
    }
}
