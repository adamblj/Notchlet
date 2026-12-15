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
}
