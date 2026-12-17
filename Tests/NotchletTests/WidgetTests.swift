import XCTest
@testable import Notchlet

@MainActor
final class WidgetTests: XCTestCase {
    /// Dossier temporaire : le test ne touche pas au vrai dossier lu par le widget.
    private var folder: URL!

    override func setUp() async throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    }

    override func tearDown() async throws {
        try? FileManager.default.removeItem(at: folder)
    }

    func testWritesTrackAndArtworkThenClearsThem() throws {
        let writer = NowPlayingWidgetWriter(folder: folder)
        let snapshot = NowPlayingSnapshot(title: "Titre", artist: "Artiste", isPlaying: true,
                                          position: 30, duration: 200, updatedAt: Date(timeIntervalSince1970: 1000),
                                          lyrics: [.init(time: 12.5, text: "Première ligne")])
        writer.update(snapshot, artwork: Data([1, 2, 3]))
        writer.writeNow()

        let info = try Data(contentsOf: folder.appendingPathComponent("nowplaying.json"))
        XCTAssertEqual(try JSONDecoder().decode(NowPlayingSnapshot.self, from: info), snapshot)
        XCTAssertEqual(try Data(contentsOf: folder.appendingPathComponent("artwork")), Data([1, 2, 3]))

        // Plus rien en lecture : le widget doit retrouver « Rien en lecture ».
        writer.update(nil, artwork: nil)
        writer.writeNow()
        XCTAssertFalse(FileManager.default.fileExists(atPath: folder.appendingPathComponent("nowplaying.json").path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: folder.appendingPathComponent("artwork").path))
    }
}
