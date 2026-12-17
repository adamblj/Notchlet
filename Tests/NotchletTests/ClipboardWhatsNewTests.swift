import XCTest
@testable import Notchlet

final class ClipboardWhatsNewTests: XCTestCase {
    func testClipboardKeepsFiveRecentTextsWithoutDuplicates() {
        var items: [String] = []
        for text in ["a", "b", "  ", "c", "a", "d", "e", "f"] {
            items = ClipboardManager.adding(text, to: items)
        }
        // Le blanc est ignoré, « a » recopié remonte, le plus ancien (« b ») sort.
        XCTAssertEqual(items, ["f", "e", "d", "a", "c"])
    }

    func testWhatsNewReadsTheBoldTitlesOfTheRelease() {
        let body = """
        ## Nouveautés

        - **L'île sort de l'encoche** : à l'ouverture…
        - **Légendes plus lisibles** : police arrondie.
        - sans titre en gras
        ## Installation
        - **Un** - **Deux** - **Trois**
        """
        XCTAssertEqual(UpdateManager.highlights(in: body),
                       ["L'île sort de l'encoche", "Légendes plus lisibles", "Un"])
    }

    func testShortcutsAreDistinctCarbonKeys() {
        let island = IslandShortcut.allCases.compactMap { HotKeyManager.keys(for: $0) }.map { "\($0.0)-\($0.1)" }
        let pages = ShortcutTarget.allCases.compactMap { HotKeyManager.pageKey(for: $0) }.map { "\($0.keyCode)-\($0.modifiers)" }
        XCTAssertEqual(island.count, IslandShortcut.allCases.count - 1)
        XCTAssertEqual(pages.count, ShortcutTarget.allCases.count - 1)
        // Aucun raccourci de page ne doit prendre celui de l'île.
        XCTAssertEqual(Set(island + pages).count, island.count + pages.count)
    }

    func testAgendaCountsOnlyTheRestOfToday() throws {
        let now = try XCTUnwrap(Calendar.current.date(from: DateComponents(year: 2030, month: 1, day: 7, hour: 9)))
        func event(_ id: String, hours: Double, allDay: Bool = false) -> CalendarEvent {
            let start = now.addingTimeInterval(hours * 3600)
            return CalendarEvent(id: id, title: id, start: start, end: start.addingTimeInterval(1800),
                                 isAllDay: allDay, color: CGColor(gray: 1, alpha: 1), joinLink: nil)
        }
        let next = event("next", hours: 1)
        let events = [next, event("later", hours: 3), event("allDay", hours: 4, allDay: true), event("tomorrow", hours: 24)]
        XCTAssertEqual(CalendarManager.remainingToday(after: next, in: events, now: now), 1)
        // Le prochain événement est demain : rien à compter « aujourd'hui ».
        let tomorrow = event("tomorrow", hours: 24)
        XCTAssertEqual(CalendarManager.remainingToday(after: tomorrow, in: events + [event("tomorrow2", hours: 25)], now: now), 0)
    }

    @MainActor
    func testPinnedTextsStayFirstAndAreLimited() {
        let defaults = UserDefaults.standard
        let saved = defaults.object(forKey: SettingsKey.clipboardPinned)
        defer { defaults.set(saved, forKey: SettingsKey.clipboardPinned) }

        let clipboard = ClipboardManager()
        for text in ["a", "b", "c", "d", "e", "f"] { clipboard.record(text) }
        clipboard.pin("b")
        XCTAssertEqual(clipboard.visible, ["b", "f", "e", "d", "c"])
        // Recopié ailleurs, un texte épinglé ne passe pas dans les récents.
        clipboard.record("b")
        XCTAssertEqual(clipboard.items, ["f", "e", "d", "c"])
        clipboard.pin("c"); clipboard.pin("d"); clipboard.pin("e")
        XCTAssertEqual(clipboard.pinned, ["b", "c", "d"])
        XCTAssertEqual(defaults.stringArray(forKey: SettingsKey.clipboardPinned), ["b", "c", "d"])
        clipboard.unpin("c")
        XCTAssertEqual(clipboard.visible.first(where: { !clipboard.pinned.contains($0) }), "c")
    }
}
