import XCTest
@testable import Notchlet

@MainActor
final class BrowserVideoTests: XCTestCase {
    private func found(_ title: String, playing: Bool, tab: String = "tab id 1 of window id 1") -> BrowserVideo.Found {
        BrowserVideo.Found(
            target: BrowserVideo.Target(bundleID: "com.google.Chrome", reference: tab),
            state: BrowserVideo.State(title: title, artist: "youtube.com", position: 10, duration: 100,
                                      playing: playing, artwork: "")
        )
    }

    func testParsesTabLines() {
        let json = #"{"title":"Vidéo","artist":"Mister V","position":12.5,"duration":600,"playing":true,"artwork":"https://i.ytimg.com/a.jpg"}"#
        let output = "tab id 7 of window id 3\u{1F}\(json)\nligne cassée\n"
        let result = BrowserVideo.parse(output, bundleID: "com.google.Chrome")
        XCTAssertEqual(result.count, 1)
        XCTAssertEqual(result.first?.target.reference, "tab id 7 of window id 3")
        XCTAssertEqual(result.first?.state.title, "Vidéo")
        XCTAssertEqual(result.first?.state.duration, 600)
    }

    func testPrefersPlayingThenRememberedTab() {
        let paused = found("A", playing: false, tab: "tab id 1 of window id 1")
        let playing = found("B", playing: true, tab: "tab id 2 of window id 1")
        XCTAssertEqual(BrowserVideo.best([paused, playing], preferring: paused.target), playing)
        XCTAssertEqual(BrowserVideo.best([found("C", playing: false, tab: "x"), paused], preferring: paused.target), paused)
        XCTAssertNil(BrowserVideo.best([], preferring: nil))
    }

    func testEscapesJavaScriptForAppleScript() {
        XCTAssertEqual(BrowserVideo.escaped(#"a"b\c"#), #"a\"b\\c"#)
        let script = BrowserVideo.commandScript(BrowserVideo.togglePlayback,
                                                in: .init(bundleID: "com.apple.Safari", reference: "tab 1 of window id 2"))
        XCTAssertEqual(script?.hasPrefix("tell application \"Safari\" to do JavaScript \""), true)
        XCTAssertNil(BrowserVideo.commandScript("", in: .init(bundleID: "com.spotify.client", reference: "")))
    }

    func testVideoShowsWithoutMusicAndLeavesWhenGone() {
        let media = MediaManager()
        media.applyBrowserVideo(found("Vidéo", playing: true))
        XCTAssertTrue(media.isVideo)
        XCTAssertEqual(media.track?.title, "Vidéo")
        XCTAssertEqual(media.progress?.duration, 100)
        media.applyBrowserVideo(nil)
        XCTAssertNil(media.track)
    }

    func testPlayingMusicKeepsPriority() {
        let media = MediaManager()
        media.applyState(["Player State": "Playing", "Name": "Morceau"], bundleID: "com.spotify.client")
        media.applyBrowserVideo(found("Vidéo", playing: true))
        XCTAssertEqual(media.track?.title, "Morceau")
        // Musique en pause : une vidéo qui joue prend la place, pas une vidéo en pause.
        media.applyState(["Player State": "Paused", "Name": "Morceau"], bundleID: "com.spotify.client")
        media.applyBrowserVideo(found("Pause", playing: false))
        XCTAssertEqual(media.track?.title, "Morceau")
        media.applyBrowserVideo(found("Vidéo", playing: true))
        XCTAssertEqual(media.track?.title, "Vidéo")
    }

    func testBrowserSoundComesFromItsHelperProcess() {
        let playing: Set<String> = ["com.google.Chrome.helper", "com.apple.WebKit.GPU"]
        XCTAssertTrue(BrowserVideo.isPlayingSound("com.google.Chrome", playing: playing))
        XCTAssertTrue(BrowserVideo.isPlayingSound("com.apple.Safari", playing: playing))
        XCTAssertFalse(BrowserVideo.isPlayingSound("com.brave.Browser", playing: playing))
        XCTAssertFalse(BrowserVideo.isPlayingSound("com.apple.Safari", playing: ["com.spotify.client"]))
    }
}
