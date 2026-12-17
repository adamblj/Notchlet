import SwiftUI
import XCTest
@testable import Notchlet

@MainActor
final class DesignTests: XCTestCase {
    private func makeViewModel() -> NotchViewModel {
        NotchViewModel(geometry: NotchGeometry(notchSize: CGSize(width: 200, height: 32), hasNotch: true))
    }

    // MARK: - Modes de lecture

    func testParsesSpotifyAndMusicModes() throws {
        let spotify = try XCTUnwrap(MediaManager.parsePlaybackModes("true|false"))
        XCTAssertTrue(spotify.shuffling)
        XCTAssertFalse(spotify.repeating)

        let music = try XCTUnwrap(MediaManager.parsePlaybackModes("false|all"))
        XCTAssertFalse(music.shuffling)
        XCTAssertTrue(music.repeating)

        XCTAssertEqual(MediaManager.parsePlaybackModes("false|off")?.repeating, false)
        XCTAssertEqual(MediaManager.parsePlaybackModes("false|one")?.repeating, true)
        XCTAssertNil(MediaManager.parsePlaybackModes("erreur"))
    }

    func testReadsMusicFavorite() {
        XCTAssertEqual(MediaManager.parsePlaybackModes("false|off|true")?.favorite, true)
        XCTAssertEqual(MediaManager.parsePlaybackModes("false|off|false")?.favorite, false)
        XCTAssertEqual(MediaManager.parsePlaybackModes("true|false")?.favorite, false)
    }

    // MARK: - Île

    func testVolumeControlMakesIslandTaller() {
        let vm = makeViewModel()
        let normal = vm.openSize.height
        vm.showsVolumeControl = true
        XCTAssertGreaterThan(vm.openSize.height, normal)
    }

    func testOutputSymbolFollowsDevice() {
        XCTAssertEqual(AudioOutputSymbol.symbol(deviceName: "Haut-parleurs MacBook Air"), "laptopcomputer")
        XCTAssertEqual(AudioOutputSymbol.symbol(deviceName: "AirPods Pro de Sami"), "airpodspro")
        XCTAssertEqual(AudioOutputSymbol.symbol(deviceName: "Enceinte"), "hifispeaker.fill")
        XCTAssertEqual(AudioOutputSymbol.symbol(deviceName: nil), "speaker.wave.2.fill")
    }

    func testPercentageWidensHUD() {
        XCTAssertGreaterThan(HUDActivity(kind: .volume, level: 0.5, showsPercentage: true).closedWing,
                             HUDActivity(kind: .volume, level: 0.5).closedWing)
    }

    func testDurationsComeFromSettings() {
        XCTAssertEqual(HUDActivity(kind: .volume, level: 0.5, duration: 3).displayDuration, 3)
        XCTAssertEqual(BatteryAlertActivity(alert: .low(level: 10), duration: 7).displayDuration, 7)
    }

    // MARK: - Réglages

    func testEveryPageBelongsToExactlyOneGroup() {
        let grouped = SettingsPage.groups.flatMap(\.pages)
        XCTAssertEqual(Set(grouped), Set(SettingsPage.allCases))
        XCTAssertEqual(grouped.count, SettingsPage.allCases.count)
    }

    func testEverySettingsSymbolExists() {
        let symbols = SettingsPage.allCases.map(\.symbol)
            + MusicSideButton.allCases.map(\.symbol)
            + HUDAnimationSpeed.allCases.map(\.symbol)
            + IdleActivity.allCases.map(\.symbol)
        for symbol in symbols {
            XCTAssertNotNil(NSImage(systemSymbolName: symbol, accessibilityDescription: nil), symbol)
        }
    }

    // MARK: - Autorisations

    func testAccessToggleShowsOnOnlyWhenGranted() {
        var enabled = true
        var requests = 0
        let stored = Binding(get: { enabled }, set: { enabled = $0 })

        // Choix gardé d'une ancienne installation, sans accès : l'interrupteur paraît désactivé.
        let denied = Binding.requiringAccess(stored, granted: false) { requests += 1 }
        XCTAssertFalse(denied.wrappedValue)
        denied.wrappedValue = true
        XCTAssertEqual(requests, 1)
        XCTAssertTrue(enabled)

        let granted = Binding.requiringAccess(stored, granted: true) { requests += 1 }
        XCTAssertTrue(granted.wrappedValue)
        granted.wrappedValue = false
        XCTAssertFalse(enabled)
        XCTAssertEqual(requests, 1)
    }

    func testIslandColorSurvivesSaving() {
        for hex in ["#FF9F0A", "#00FF80", "#1A2B3C"] {
            XCTAssertEqual(IslandColor.hex(IslandColor.color(hex: hex)), hex)
        }
        // Une valeur abîmée retombe sur la couleur par défaut.
        XCTAssertEqual(IslandColor.hex(IslandColor.color(hex: "pas une couleur")), IslandColor.defaultHex)
        XCTAssertEqual(IslandStyle.allCases.filter(\.usesColor), [.solid, .neon])
    }

    func testAtMostTwoPageButtons() {
        XCTAssertEqual(PageButtonKind.chosen(in: PageButtonKind.defaultValue), [.calendar, .shelf])
        // L'ordre d'affichage ne dépend pas de l'ordre enregistré, et un troisième est ignoré.
        XCTAssertEqual(PageButtonKind.chosen(in: "shelf,timer"), [.timer, .shelf])
        XCTAssertEqual(PageButtonKind.chosen(in: "shelf,timer,calendar"), [.calendar, .timer])
        XCTAssertEqual(PageButtonKind.chosen(in: ""), [])
        XCTAssertEqual(PageButtonKind.value(for: [.shelf, .calendar]), "calendar,shelf")
    }
}
