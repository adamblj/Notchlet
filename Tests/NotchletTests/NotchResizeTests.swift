import XCTest
@testable import Notchlet

final class NotchResizeTests: XCTestCase {
    private var defaults: UserDefaults!

    override func setUp() {
        defaults = UserDefaults(suiteName: "NotchResizeTests")
        defaults.removePersistentDomain(forName: "NotchResizeTests")
    }

    func testRightEdgeWidensBothSidesAndDownMakesTaller() {
        let resize = NotchResize(mode: .open, start: CGPoint(x: 600, y: 900), centerX: 500, defaults: defaults)
        let offsets = resize.offsets(at: CGPoint(x: 610, y: 880))
        XCTAssertEqual(offsets.width, 20)
        XCTAssertEqual(offsets.height, 20)
    }

    func testLeftEdgeWidensWhenDraggedLeft() {
        let resize = NotchResize(mode: .active, start: CGPoint(x: 400, y: 900), centerX: 500, defaults: defaults)
        XCTAssertEqual(resize.offsets(at: CGPoint(x: 395, y: 900)).width, 10)
        XCTAssertEqual(resize.offsets(at: CGPoint(x: 410, y: 900)).width, -20)
    }

    func testStartsFromSavedValueAndStaysInRange() {
        defaults.set(-8.0, forKey: SettingsKey.notchHeightOffset)
        let resize = NotchResize(mode: .idle, start: CGPoint(x: 600, y: 900), centerX: 500, defaults: defaults)
        XCTAssertEqual(resize.offsets(at: CGPoint(x: 600, y: 901)).height, -9)
        XCTAssertEqual(resize.offsets(at: CGPoint(x: 600, y: 990)).height, -10)
        XCTAssertEqual(resize.offsets(at: CGPoint(x: 900, y: 900)).width, 30)
        resize.apply(at: CGPoint(x: 605, y: 900), to: defaults)
        XCTAssertEqual(defaults.double(forKey: SettingsKey.notchWidthOffset), 10)
    }

    @MainActor
    func testContentScalesWithTheIsland() {
        let d = UserDefaults.standard
        // Les tests partagent les réglages de l'app : on remet ceux de l'utilisateur à la fin.
        let keys = [SettingsKey.openWidthOffset, SettingsKey.openHeightOffset,
                    SettingsKey.activeWidthOffset, SettingsKey.activeHeightOffset, SettingsKey.islandStyle]
        let saved = keys.map { d.object(forKey: $0) }
        defer { for (key, value) in zip(keys, saved) { d.set(value, forKey: key) } }
        keys.forEach(d.removeObject(forKey:))
        let vm = NotchViewModel(geometry: NotchGeometry(notchSize: CGSize(width: 185, height: 32), hasNotch: true))
        XCTAssertEqual(vm.openContentScale, 1)
        // Rognée en hauteur : le contenu rétrécit autant que la hauteur.
        d.set(-87.0, forKey: SettingsKey.openHeightOffset)
        XCTAssertEqual(vm.openContentScale, 0.5, accuracy: 0.001)
        // Au minimum du curseur : seul l'espace sous l'encoche (102 sur 142 points) est réduit,
        // et le haut du contenu (la marge de l'encoche) retombe exactement sous l'encoche.
        d.set(-40.0, forKey: SettingsKey.openHeightOffset)
        XCTAssertEqual(vm.openContentScale, 102.0 / 142.0, accuracy: 0.001)
        XCTAssertEqual(vm.openContentTop + vm.openContentScale * 32, 32, accuracy: 0.001)
        // La pochette tient à côté de l'encoche par défaut, pas quand l'île est étroite.
        d.set(0.0, forKey: SettingsKey.openHeightOffset)
        XCTAssertTrue(vm.artworkFitsBesideNotch)
        d.set(-80.0, forKey: SettingsKey.openWidthOffset)
        XCTAssertFalse(vm.artworkFitsBesideNotch)
        d.set(0.0, forKey: SettingsKey.openWidthOffset)
        // Élargie seulement : le contenu garde sa taille et s'étire.
        d.set(0.0, forKey: SettingsKey.openHeightOffset)
        d.set(100.0, forKey: SettingsKey.openWidthOffset)
        XCTAssertEqual(vm.openContentScale, 1)
        // Côtés rognés de moitié avec une activité : contenu fermé réduit de moitié.
        vm.enqueue(BatteryAlertActivity(alert: .low(level: 10)))
        d.set(-50.0, forKey: SettingsKey.activeWidthOffset)
        XCTAssertEqual(vm.closedContentScale, 0.5, accuracy: 0.001)
    }
}
