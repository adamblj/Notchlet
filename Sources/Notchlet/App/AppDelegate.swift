import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var notchController: NotchWindowController?
    private var statusItem: NSStatusItem?
    private var settingsWindow: SettingsWindowController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        UserDefaults.standard.register(defaults: SettingsKey.defaults)
        applyDockPolicy()
        // Lancée pour les tests unitaires, l'app ne démarre ni l'île ni la barre des menus :
        // les tests créent eux-mêmes ce qu'ils vérifient. Sur le Mac de GitHub, sans session
        // ordinaire, ce démarrage faisait planter l'app avant le premier test.
        guard ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] == nil else { return }

        let controller = NotchWindowController()
        controller.show()
        notchController = controller
        settingsWindow = SettingsWindowController(hud: controller.hud, bluetooth: controller.bluetooth,
                                                  calendar: controller.calendar, weather: controller.weather,
                                                  focus: controller.focus, updates: controller.updates)

        setupStatusItem()
        setupMainMenu()
        settingsWindow?.showWelcomeIfNeeded()
        NotificationCenter.default.addObserver(self, selector: #selector(defaultsChanged),
                                               name: UserDefaults.didChangeNotification, object: nil)

        // Écran branché/débranché, changement de résolution… → on repositionne l'île.
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(screensChanged),
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )
    }

    /// Un réglage a changé : on met à jour l'icône du Dock et celle de la barre des menus.
    @objc private func defaultsChanged() {
        applyDockPolicy()
        updateStatusIcon()
    }

    /// `.regular` : app ordinaire, avec son icône dans le Dock. `.accessory` : pas d'icône dans
    /// le Dock ni de menus en haut de l'écran, l'app reste joignable par la barre des menus.
    private func applyDockPolicy() {
        let policy: NSApplication.ActivationPolicy = UserDefaults.standard.bool(forKey: SettingsKey.showInDock) ? .regular : .accessory
        guard NSApp.activationPolicy() != policy else { return }
        NSApp.setActivationPolicy(policy)
        // En changeant de mode, macOS passe l'app à l'arrière-plan : on garde les réglages devant.
        NSApp.activate(ignoringOtherApps: true)
    }

    /// Texte choisi s'il y en a un (emoji, mot…), sinon le symbole choisi.
    private func updateStatusIcon() {
        guard let item = statusItem, let button = item.button else { return }
        let defaults = UserDefaults.standard
        let text = (defaults.string(forKey: SettingsKey.menuBarText) ?? "").trimmingCharacters(in: .whitespaces)
        if text.isEmpty {
            let symbol = defaults.string(forKey: SettingsKey.menuBarSymbol) ?? MenuBarSymbol.capsule.rawValue
            button.title = ""
            button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: "Notchlet")
                ?? NSImage(systemSymbolName: MenuBarSymbol.capsule.rawValue, accessibilityDescription: "Notchlet")
            item.length = NSStatusItem.squareLength
        } else {
            button.image = nil
            button.title = text
            item.length = NSStatusItem.variableLength
        }
    }

    @objc private func screensChanged() {
        notchController?.reposition()
    }

    @objc private func openSettings() {
        settingsWindow?.show()
    }

    /// Clic sur l'icône du Dock : on ouvre les réglages, l'île n'ayant pas de fenêtre à montrer.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        openSettings()
        return false
    }

    /// Menus affichés quand Notchlet est au premier plan. Sans eux, ⌘Q ou ⌘W ne feraient rien.
    private func setupMainMenu() {
        let appMenu = NSMenu()
        let settingsItem = NSMenuItem(title: String(localized: "Réglages…"), action: #selector(openSettings), keyEquivalent: ",")
        settingsItem.target = self
        appMenu.addItem(settingsItem)
        appMenu.addItem(.separator())
        appMenu.addItem(NSMenuItem(title: String(localized: "Masquer Notchlet"), action: #selector(NSApplication.hide(_:)), keyEquivalent: "h"))
        appMenu.addItem(NSMenuItem(title: String(localized: "Quitter Notchlet"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))

        let windowMenu = NSMenu(title: String(localized: "Fenêtre"))
        windowMenu.addItem(NSMenuItem(title: String(localized: "Réduire"), action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m"))
        windowMenu.addItem(NSMenuItem(title: String(localized: "Fermer"), action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w"))

        let mainMenu = NSMenu()
        for menu in [appMenu, windowMenu] {
            let item = NSMenuItem()
            item.submenu = menu
            mainMenu.addItem(item)
        }
        NSApp.mainMenu = mainMenu
        NSApp.windowsMenu = windowMenu
    }

    @objc private func pickColor() { notchController?.pickColor() }

    /// Petite icône dans la barre des menus : réglages, pipette et sortie de l'app.
    private func setupStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)

        let menu = NSMenu()
        let settingsItem = NSMenuItem(title: String(localized: "Réglages…"), action: #selector(openSettings), keyEquivalent: ",")
        settingsItem.target = self
        menu.addItem(settingsItem)
        let pickerItem = NSMenuItem(title: String(localized: "Prendre une couleur"), action: #selector(pickColor), keyEquivalent: "")
        pickerItem.target = self
        menu.addItem(pickerItem)
        menu.addItem(.separator())
        menu.addItem(NSMenuItem(title: String(localized: "Quitter Notchlet"),
                                action: #selector(NSApplication.terminate(_:)),
                                keyEquivalent: "q"))
        item.menu = menu
        statusItem = item
        updateStatusIcon()
    }
}
