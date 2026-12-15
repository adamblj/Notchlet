import XCTest
@testable import Notchlet

final class LocalizationTests: XCTestCase {
    /// Langue retenue par macOS pour un Mac réglé sur `languages`.
    private func chosen(_ languages: [String]) -> String? {
        Bundle.preferredLocalizations(from: Bundle.main.localizations, forPreferences: languages).first
    }

    func testLanguageFollowsTheMac() {
        XCTAssertEqual(chosen(["fr-FR"]), "fr")
        XCTAssertEqual(chosen(["fr-CA", "en-US"]), "fr")
        XCTAssertEqual(chosen(["en-GB"]), "en")
        // Une langue que Notchlet ne parle pas retombe sur l'anglais.
        XCTAssertEqual(chosen(["de-DE"]), "en")
    }

    func testBothTablesTranslate() throws {
        for (language, expected) in [("fr", "Minuteur"), ("en", "Timer")] {
            let path = try XCTUnwrap(Bundle.main.path(forResource: language, ofType: "lproj"))
            let bundle = try XCTUnwrap(Bundle(path: path))
            XCTAssertEqual(bundle.localizedString(forKey: "Minuteur", value: nil, table: nil), expected)
        }
    }

    /// Xcode ajoute au catalogue chaque nouveau texte de l'interface : ce test échoue tant
    /// qu'il manque sa traduction (à ajouter dans `scripts/translations_en.py`).
    func testEveryTextIsTranslated() throws {
        let catalog = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Sources/Notchlet/Localizable.xcstrings")
        let json = try JSONSerialization.jsonObject(with: Data(contentsOf: catalog)) as? [String: Any]
        let strings = try XCTUnwrap(json?["strings"] as? [String: [String: Any]])
        XCTAssertGreaterThan(strings.count, 100)
        let placeholders = try NSRegularExpression(pattern: "%(lld|@|%)")
        func formats(_ text: String) -> [String] {
            placeholders.matches(in: text, range: NSRange(text.startIndex..., in: text))
                .map { (text as NSString).substring(with: $0.range) }.sorted()
        }
        for (key, entry) in strings {
            let localizations = entry["localizations"] as? [String: [String: [String: String]]]
            for language in ["fr", "en"] {
                let value = localizations?[language]?["stringUnit"]?["value"]
                XCTAssertNotNil(value, "« \(key) » sans traduction \(language)")
                if let value { XCTAssertEqual(formats(value), formats(key), "« \(key) » (\(language))") }
            }
        }
    }
}
