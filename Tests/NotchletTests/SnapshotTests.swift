import SwiftUI
import XCTest
@testable import Notchlet

/// Tests en images : l'île est dessinée dans plusieurs états, puis comparée à une image de
/// référence rangée dans `Snapshots/`. Une différence visible (pochette sous l'encoche, texte
/// rogné…) fait échouer le test, et l'image obtenue est jointe au résultat dans Xcode.
///
/// Pas encore de référence pour un état (nouvel état, ou autre langue que celle du Mac qui les
/// a enregistrées) : le test l'enregistre et passe son tour. Après un changement voulu de
/// l'interface, supprime les images concernées et relance les tests.
@MainActor
final class SnapshotTests: XCTestCase {
    private static let size = CGSize(width: 680, height: 280)
    private var savedSettings: [String: Any] = [:]
    /// Réglages remis à zéro le temps des tests, puis rendus à l'utilisateur.
    private static let keys = Array(SettingsKey.defaults.keys) + [SettingsKey.clipboardEnabled, SettingsKey.clipboardPinned]

    override func setUp() async throws {
        AudioOutputSymbol.forced = "speaker.wave.2.fill"
        // L'app de test partage les réglages de Notchlet sur ce Mac : on repart des valeurs
        // par défaut pour dessiner la même île partout, puis on remet celles de l'utilisateur.
        let defaults = UserDefaults.standard
        for key in Self.keys {
            if let value = defaults.object(forKey: key) { savedSettings[key] = value }
            defaults.set(SettingsKey.defaults[key], forKey: key)
        }
    }

    override func tearDown() async throws {
        AudioOutputSymbol.forced = nil
        let defaults = UserDefaults.standard
        for key in Self.keys {
            defaults.set(savedSettings[key], forKey: key)
        }
    }

    private func makeViewModel(playing: Bool = true) -> NotchViewModel {
        let vm = NotchViewModel(geometry: NotchGeometry(notchSize: CGSize(width: 200, height: 32), hasNotch: true))
        if playing {
            // Lecteur installé nulle part : sans pochette, l'île montre l'icône du lecteur s'il est
            // installé (Spotify sur un Mac, pas sur celui de GitHub) ; ici, toujours `music.note`.
            vm.media.applyState(["Player State": "Playing", "Name": "Un titre assez long pour être rogné",
                                 "Artist": "Artiste", "Album": "Album"], bundleID: "app.notchlet.tests.lecteur")
        }
        return vm
    }

    func testClosedWithMusic() throws {
        try assertSnapshot(makeViewModel(), named: "closed-music")
    }

    func testVolumeHUD() throws {
        let vm = makeViewModel()
        vm.enqueue(HUDActivity(kind: .volume, level: 0.6))
        try assertSnapshot(vm, named: "closed-hud-volume")
    }

    /// Le mot « Téléchargé » doit rester entier, à droite de l'encoche.
    func testClosedDownloadDone() throws {
        let vm = makeViewModel()
        vm.enqueue(DownloadDoneActivity(name: "rapport.pdf"))
        try assertSnapshot(vm, named: "closed-download-done")
    }

    func testClosedBatteryCharging() throws {
        let vm = makeViewModel()
        vm.enqueue(BatteryAlertActivity(alert: .charging(level: 64)))
        try assertSnapshot(vm, named: "closed-battery-charging")
    }

    func testOpenMusic() throws {
        let vm = makeViewModel()
        vm.state = .open
        try assertSnapshot(vm, named: "open-music")
    }

    /// Île ouverte réduite au minimum : la pochette et le titre doivent rester sous l'encoche.
    func testOpenMusicNarrow() throws {
        UserDefaults.standard.set(NotchResize.Mode.open.widthRange.lowerBound, forKey: SettingsKey.openWidthOffset)
        UserDefaults.standard.set(NotchResize.Mode.open.heightRange.lowerBound, forKey: SettingsKey.openHeightOffset)
        let vm = makeViewModel()
        vm.state = .open
        try assertSnapshot(vm, named: "open-music-narrow")
    }

    /// `ImageRenderer` ne sait pas dessiner les zones de dépôt (`onDrop`) : il les remplace par
    /// un cadre jaune barré. L'image vérifie quand même que l'étagère vide occupe toute la largeur, sans bouton AirDrop.
    func testOpenShelf() throws {
        let vm = makeViewModel()
        vm.state = .open
        vm.showsShelf = true
        try assertSnapshot(vm, named: "open-shelf")
    }

    func testOpenClipboard() throws {
        UserDefaults.standard.set(true, forKey: SettingsKey.clipboardEnabled)
        UserDefaults.standard.set("shelf,clipboard", forKey: SettingsKey.pageButtons)
        let vm = makeViewModel()
        vm.state = .open
        vm.showsClipboard = true
        try assertSnapshot(vm, named: "open-clipboard")
    }

    func testOpenClipboardWithItems() throws {
        UserDefaults.standard.set(true, forKey: SettingsKey.clipboardEnabled)
        UserDefaults.standard.set("shelf,clipboard", forKey: SettingsKey.pageButtons)
        let vm = makeViewModel()
        vm.state = .open
        vm.showsClipboard = true
        for text in ["https://github.com/sami-krm/Notchlet", "Un texte\nsur deux lignes", "Bonjour", "Adresse épinglée"] {
            vm.clipboard.record(text)
        }
        vm.clipboard.pin("Adresse épinglée")
        try assertSnapshot(vm, named: "open-clipboard-items")
    }

    /// Mini-agenda au repos : compte à rebours, titre et suite de la journée.
    func testClosedCalendarAgenda() throws {
        UserDefaults.standard.set(IdleActivity.calendar.rawValue, forKey: SettingsKey.idleActivity)
        let vm = makeViewModel(playing: false)
        vm.calendar.events = try Self.events()
        try assertSnapshot(vm, named: "closed-calendar-agenda")
    }

    private static func events() throws -> [CalendarEvent] {
        var day = DateComponents(year: 2030, month: 1, day: 7, hour: 10)
        let start = try XCTUnwrap(Calendar.current.date(from: day))
        day.hour = 14
        let later = try XCTUnwrap(Calendar.current.date(from: day))
        return [
            CalendarEvent(id: "a", title: "Point d'équipe", start: start, end: start.addingTimeInterval(1800),
                          isAllDay: false, color: CGColor(red: 0.3, green: 0.6, blue: 1, alpha: 1),
                          joinLink: URL(string: "https://meet.google.com/abc-defg-hij")),
            CalendarEvent(id: "b", title: "Cours de Swift", start: later, end: later.addingTimeInterval(3600),
                          isAllDay: false, color: CGColor(red: 1, green: 0.5, blue: 0.2, alpha: 1), joinLink: nil),
        ]
    }

    /// Dans le calendrier, les deux pages non choisies s'affichent sous les deux boutons habituels.
    func testOpenCalendarShowsEveryPage() throws {
        UserDefaults.standard.set(true, forKey: SettingsKey.clipboardEnabled)
        let vm = makeViewModel()
        vm.calendar.events = try Self.events()
        CalendarOpenView.fixedToday = vm.calendar.events.first?.start
        defer { CalendarOpenView.fixedToday = nil }
        vm.state = .open
        vm.showsCalendar = true
        try assertSnapshot(vm, named: "open-calendar")
    }

    func testOpenWhatsNew() throws {
        let vm = makeViewModel()
        vm.state = .open
        vm.whatsNew = WhatsNew(version: "9.9.0", titles: ["L'île sort de l'encoche", "Raccourci clavier"],
                               page: URL(string: "https://github.com/sami-krm/Notchlet/releases")!)
        vm.showsWhatsNew = true
        try assertSnapshot(vm, named: "open-whats-new")
    }

    // MARK: - Comparaison

    private func render(_ vm: NotchViewModel) throws -> CGImage {
        let view = NotchView(vm: vm, media: vm.media, battery: vm.battery, calendar: vm.calendar,
                             weather: vm.weather, shelf: vm.shelf, calls: vm.calls,
                             timer: vm.timer, downloads: vm.downloads)
            .frame(width: Self.size.width, height: Self.size.height)
            .background(Color(white: 0.5))
            .environment(\.locale, Locale(identifier: Bundle.main.preferredLocalizations.first ?? "en"))
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        return try XCTUnwrap(renderer.cgImage)
    }

    private func assertSnapshot(_ vm: NotchViewModel, named name: String,
                                file: StaticString = #filePath, line: UInt = #line) throws {
        let image = try render(vm)
        let language = Bundle.main.preferredLocalizations.first ?? "en"
        let folder = URL(fileURLWithPath: "\(file)").deletingLastPathComponent().appendingPathComponent("Snapshots")
        let reference = folder.appendingPathComponent("\(name).\(language).png")

        guard let data = try? Data(contentsOf: reference), let expected = NSBitmapImageRep(data: data)?.cgImage else {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try Self.png(image).write(to: reference)
            throw XCTSkip("Référence enregistrée : \(reference.lastPathComponent)")
        }

        let difference = Self.differingFraction(image, expected)
        if difference > 0.002 {
            let attachment = XCTAttachment(data: try Self.png(image), uniformTypeIdentifier: "public.png")
            attachment.name = "\(name)-obtenu.png"
            attachment.lifetime = .keepAlways
            add(attachment)
            XCTFail(String(format: "%@ diffère de sa référence (%.2f %% des pixels)", name, difference * 100),
                    file: file, line: line)
        }
    }

    private static func png(_ image: CGImage) throws -> Data {
        try XCTUnwrap(NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]))
    }

    /// Part des pixels qui changent nettement. Un petit écart de lissage des polices entre deux
    /// versions de macOS ne compte pas ; une image de taille différente compte en entier.
    static func differingFraction(_ a: CGImage, _ b: CGImage) -> Double {
        guard a.width == b.width, a.height == b.height else { return 1 }
        func pixels(_ image: CGImage) -> [UInt8] {
            var data = [UInt8](repeating: 0, count: image.width * image.height * 4)
            let context = CGContext(data: &data, width: image.width, height: image.height, bitsPerComponent: 8,
                                    bytesPerRow: image.width * 4, space: CGColorSpaceCreateDeviceRGB(),
                                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            context?.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
            return data
        }
        let pa = pixels(a), pb = pixels(b)
        var differing = 0
        for i in stride(from: 0, to: pa.count, by: 4) {
            let delta = (0..<4).map { abs(Int(pa[i + $0]) - Int(pb[i + $0])) }.max() ?? 0
            if delta > 40 { differing += 1 }
        }
        return Double(differing) / Double(a.width * a.height)
    }
}
