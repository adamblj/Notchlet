import AppKit
import SwiftUI

/// Fenêtre de réglages. La scène SwiftUI `Settings` demande une app déclarée avec `App` ;
/// la nôtre démarre par `main.swift`, on affiche donc la vue dans une `NSWindow`.
@MainActor
final class SettingsWindowController {
    private let hud: HUDManager
    private let bluetooth: BluetoothManager
    private let calendar: CalendarManager
    private let weather: WeatherManager
    private let focus: FocusManager
    private let updates: UpdateManager
    private var window: NSWindow?
    private var welcomeWindow: NSWindow?

    init(hud: HUDManager, bluetooth: BluetoothManager, calendar: CalendarManager, weather: WeatherManager,
         focus: FocusManager, updates: UpdateManager) {
        self.focus = focus
        self.updates = updates
        self.hud = hud
        self.bluetooth = bluetooth
        self.calendar = calendar
        self.weather = weather
    }

    func show() {
        let window = window ?? makeWindow()
        self.window = window
        // Une app "accessoire" n'est jamais active d'elle-même : sans cet appel,
        // la fenêtre resterait derrière les autres.
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    /// Premier lancement : présente l'app et demande les permissions une par une.
    func showWelcomeIfNeeded() {
        guard !UserDefaults.standard.bool(forKey: SettingsKey.welcomeShown) else { return }
        let view = WelcomeView(hud: hud, bluetooth: bluetooth, calendar: calendar, weather: weather,
                               onSettings: { [weak self] in self?.closeWelcome(); self?.show() },
                               onDone: { [weak self] in self?.closeWelcome() })
        let window = styled(NSWindow(contentViewController: NSHostingController(rootView: view)))
        window.title = String(localized: "Bienvenue dans Notchlet")
        welcomeWindow = window
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    private func closeWelcome() {
        UserDefaults.standard.set(true, forKey: SettingsKey.welcomeShown)
        welcomeWindow?.close()
        welcomeWindow = nil
    }

    private func makeWindow() -> NSWindow {
        let window = styled(NSWindow(contentViewController: NSHostingController(rootView: SettingsView(hud: hud, bluetooth: bluetooth, calendar: calendar, weather: weather, focus: focus, updates: updates))))
        window.title = String(localized: "Réglages de Notchlet")
        return window
    }

    private func styled(_ window: NSWindow) -> NSWindow {
        // Le contenu monte sous la barre de titre, devenue invisible : seuls restent les
        // boutons de fenêtre, au-dessus de la barre latérale.
        window.styleMask = [.titled, .closable, .fullSizeContentView]
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isMovableByWindowBackground = true
        window.appearance = NSAppearance(named: .darkAqua)
        // La fenêtre fermée reste en mémoire pour être rouverte.
        window.isReleasedWhenClosed = false
        window.center()
        return window
    }
}
