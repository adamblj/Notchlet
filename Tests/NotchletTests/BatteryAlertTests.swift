import XCTest
@testable import Notchlet

@MainActor
final class BatteryAlertTests: XCTestCase {
    func testPluggingInAlertsButLaunchingDoesNot() {
        var monitor = BatteryAlertMonitor()
        XCTAssertNil(monitor.update(level: 50, isPluggedIn: true, threshold: 20))
        XCTAssertNil(monitor.update(level: 51, isPluggedIn: true, threshold: 20))
        XCTAssertNil(monitor.update(level: 50, isPluggedIn: false, threshold: 20))
        XCTAssertEqual(monitor.update(level: 50, isPluggedIn: true, threshold: 20), .charging(level: 50))
    }

    func testLowAlertFiresOnceBelowThreshold() {
        var monitor = BatteryAlertMonitor()
        XCTAssertNil(monitor.update(level: 21, isPluggedIn: false, threshold: 20))
        XCTAssertEqual(monitor.update(level: 20, isPluggedIn: false, threshold: 20), .low(level: 20))
        XCTAssertNil(monitor.update(level: 19, isPluggedIn: false, threshold: 20))
    }

    func testLowAlertFiresAtLaunchIfAlreadyLow() {
        var monitor = BatteryAlertMonitor()
        XCTAssertEqual(monitor.update(level: 10, isPluggedIn: false, threshold: 20), .low(level: 10))
    }

    func testLowAlertRearmsAfterCharging() {
        var monitor = BatteryAlertMonitor()
        XCTAssertEqual(monitor.update(level: 15, isPluggedIn: false, threshold: 20), .low(level: 15))
        XCTAssertEqual(monitor.update(level: 15, isPluggedIn: true, threshold: 20), .charging(level: 15))
        XCTAssertEqual(monitor.update(level: 15, isPluggedIn: false, threshold: 20), .low(level: 15))
    }

    func testRepeatedPluggingShowsOneAlertAtATime() {
        let vm = NotchViewModel(geometry: NotchGeometry(notchSize: CGSize(width: 200, height: 32), hasNotch: true))
        vm.enqueue(BatteryAlertActivity(alert: .charging(level: 50)))
        vm.enqueue(BatteryAlertActivity(alert: .charging(level: 50)))
        XCTAssertEqual(vm.displayed?.id, "battery.charging")

        vm.finishCurrentTransient()
        XCTAssertNil(vm.displayed)
    }

    func testWingFollowsDisplayedActivity() {
        // Sans le réglage de l'utilisateur, l'aile est exactement celle de l'activité.
        let defaults = UserDefaults.standard
        let saved = defaults.object(forKey: SettingsKey.activeWidthOffset)
        defer { defaults.set(saved, forKey: SettingsKey.activeWidthOffset) }
        defaults.set(0.0, forKey: SettingsKey.activeWidthOffset)
        let vm = NotchViewModel(geometry: NotchGeometry(notchSize: CGSize(width: 200, height: 32), hasNotch: true))
        let emptyWidth = vm.closedSize.width
        vm.enqueue(BatteryAlertActivity(alert: .low(level: 10)))
        XCTAssertEqual(vm.closedSize.width, emptyWidth + 2 * 50)
    }

    func testActiveOffsetsTrimOnlyWithAnActivity() {
        let defaults = UserDefaults.standard
        // Les tests partagent les réglages de l'app : on remet ceux de l'utilisateur à la fin.
        let keys = [SettingsKey.activeWidthOffset, SettingsKey.activeHeightOffset]
        let saved = keys.map { defaults.object(forKey: $0) }
        defer { for (key, value) in zip(keys, saved) { defaults.set(value, forKey: key) } }
        defaults.set(-20.0, forKey: SettingsKey.activeWidthOffset)
        defaults.set(-4.0, forKey: SettingsKey.activeHeightOffset)
        let vm = NotchViewModel(geometry: NotchGeometry(notchSize: CGSize(width: 200, height: 32), hasNotch: true))
        let idle = vm.closedSize
        vm.enqueue(BatteryAlertActivity(alert: .low(level: 10)))
        XCTAssertEqual(vm.closedSize.width, idle.width + 2 * 50 - 20)
        XCTAssertEqual(vm.closedSize.height, idle.height - 4)
        // Les côtés ne descendent jamais sous zéro.
        defaults.set(-500.0, forKey: SettingsKey.activeWidthOffset)
        XCTAssertEqual(vm.closedSize.width, idle.width)
    }
}
