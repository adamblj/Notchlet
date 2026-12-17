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

    func testWritesShelfWithPreviewsThenClearsIt() throws {
        let preview = DeskWidgetFiles.png(NSImage(size: CGSize(width: 40, height: 20), flipped: false) { _ in true }, side: 16)
        XCTAssertNotNil(preview)
        DeskWidgetFiles.writeShelf(names: ["b.pdf", "a.txt"], images: [preview, nil], count: 5, folder: folder)
        let shelf = try JSONDecoder().decode(ShelfSnapshot.self,
                                             from: Data(contentsOf: folder.appendingPathComponent("shelf.json")))
        XCTAssertEqual(shelf, ShelfSnapshot(count: 5, files: [.init(name: "b.pdf", image: "0.png"), .init(name: "a.txt")]))
        XCTAssertTrue(FileManager.default.fileExists(atPath: folder.appendingPathComponent("shelf/0.png").path))

        DeskWidgetFiles.writeShelf(names: [], images: [], count: 0, folder: folder)
        XCTAssertFalse(FileManager.default.fileExists(atPath: folder.appendingPathComponent("shelf.json").path))
        XCTAssertFalse(FileManager.default.fileExists(atPath: folder.appendingPathComponent("shelf").path))
    }

    func testWritesTimerThenClearsIt() throws {
        let timer = TimerSnapshot(endDate: Date(timeIntervalSince1970: 500), total: 300)
        DeskWidgetFiles.write(timer, to: "timer.json", kind: TimerSnapshot.kind, folder: folder)
        let read = try Data(contentsOf: folder.appendingPathComponent("timer.json"))
        XCTAssertEqual(try JSONDecoder().decode(TimerSnapshot.self, from: read), timer)
        DeskWidgetFiles.write(TimerSnapshot?.none, to: "timer.json", kind: TimerSnapshot.kind, folder: folder)
        XCTAssertFalse(FileManager.default.fileExists(atPath: folder.appendingPathComponent("timer.json").path))
    }
}
