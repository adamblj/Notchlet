import XCTest
@testable import Notchlet

@MainActor
final class TimerDuoUpdateTests: XCTestCase {
    private let start = Date(timeIntervalSinceReferenceDate: 1000)

    // MARK: - Minuteur

    func testTimerCountsDownPausesAndResumes() {
        let timer = TimerManager()
        defer { timer.cancel() }
        timer.start(300, now: start)
        XCTAssertEqual(timer.remaining(at: start + 60), 240)
        XCTAssertEqual(timer.progress(at: start + 150), 0.5, accuracy: 0.001)
        timer.pause(now: start + 100)
        XCTAssertTrue(timer.isPaused)
        XCTAssertEqual(timer.remaining(at: start + 900), 200)
        timer.resume(now: start + 1000)
        XCTAssertEqual(timer.remaining(at: start + 1050), 150)
        timer.add(60, now: start + 1050)
        XCTAssertEqual(timer.remaining(at: start + 1050), 210)
        timer.cancel()
        XCTAssertFalse(timer.isActive)
    }

    func testTimerFormat() {
        XCTAssertEqual(TimerManager.format(65), "1:05")
        XCTAssertEqual(TimerManager.format(3723), "1:02:03")
        XCTAssertEqual(TimerManager.format(0.2), "0:01")
    }

    // MARK: - Duo

    func testDuoSharesTheIslandWithMusicAndTimer() {
        let defaults = UserDefaults.standard
        let keys = [SettingsKey.duoEnabled, SettingsKey.idleActivity]
        let saved = keys.map { defaults.object(forKey: $0) }
        defer { for (key, value) in zip(keys, saved) { defaults.set(value, forKey: key) } }
        defaults.set(IdleActivity.music.rawValue, forKey: SettingsKey.idleActivity)

        let vm = NotchViewModel(geometry: NotchGeometry(notchSize: CGSize(width: 185, height: 32), hasNotch: true))
        defer { vm.timer.cancel() }
        vm.media.applyState(["Player State": "Playing", "Name": "Morceau"], bundleID: "com.spotify.client")
        XCTAssertEqual(vm.displayed?.id, "music")
        vm.timer.start(60)
        defaults.set(true, forKey: SettingsKey.duoEnabled)
        XCTAssertEqual(vm.displayed?.id, "duo.music.timer")
        defaults.set(false, forKey: SettingsKey.duoEnabled)
        XCTAssertEqual(vm.displayed?.id, "timer")
    }

    // MARK: - Mises à jour

    func testComparesVersionsNumerically() {
        XCTAssertTrue(UpdateManager.isVersion("0.10.0", newerThan: "0.9.2"))
        XCTAssertTrue(UpdateManager.isVersion("1.0", newerThan: "0.9.9"))
        XCTAssertFalse(UpdateManager.isVersion("0.7.0", newerThan: "0.7.0"))
        XCTAssertFalse(UpdateManager.isVersion("0.6.1", newerThan: "0.7"))
    }

    func testFindsNewestPublishedRelease() throws {
        let json = #"""
        [{"tag_name":"v0.9.0","html_url":"https://github.com/x/y/releases/tag/v0.9.0","draft":true},
         {"tag_name":"v0.8.0","html_url":"https://github.com/x/y/releases/tag/v0.8.0","draft":false},
         {"tag_name":"v0.10.0","html_url":"https://github.com/x/y/releases/tag/v0.10.0","draft":false},
         {"tag_name":"v0.7.0","html_url":"http://exemple.com","draft":false}]
        """#
        let newest = try XCTUnwrap(UpdateManager.newestRelease(in: Data(json.utf8)))
        XCTAssertEqual(newest.version, "0.10.0")
        XCTAssertEqual(newest.page.absoluteString, "https://github.com/x/y/releases/tag/v0.10.0")
        XCTAssertNil(UpdateManager.newestRelease(in: Data("pas du json".utf8)))
    }
}
