import XCTest
@testable import Notchlet

@MainActor
final class FileTests: XCTestCase {
    private var folder: URL!

    override func setUpWithError() throws {
        folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: folder)
    }

    private func makeFile(_ name: String, screenshot: Bool, age: TimeInterval = 0) throws -> URL {
        let url = folder.appendingPathComponent(name)
        try Data([0]).write(to: url)
        if screenshot {
            let value = Data("1".utf8)
            _ = value.withUnsafeBytes {
                setxattr(url.path, ShelfManager.screenshotAttribute, $0.baseAddress, value.count, 0, 0)
            }
        }
        try FileManager.default.setAttributes([.creationDate: Date().addingTimeInterval(-age)],
                                              ofItemAtPath: url.path)
        return url
    }

    // MARK: - Captures d'écran

    func testOnlyRecentScreenshotsReachTheShelf() throws {
        let shot = try makeFile("capture.png", screenshot: true)
        _ = try makeFile("photo.png", screenshot: false)
        _ = try makeFile("ancienne.png", screenshot: true, age: 600)
        let shelf = ShelfManager()
        var announced: [URL] = []
        shelf.onScreenshot = { announced.append($0) }

        shelf.scanScreenshots(in: folder)
        XCTAssertEqual(shelf.files.map(\.lastPathComponent), ["capture.png"])
        XCTAssertEqual(announced.map(\.lastPathComponent), [shot.lastPathComponent])

        // Retirée de l'étagère, la capture n'y revient pas au prochain changement du dossier.
        shelf.remove(shelf.files[0])
        shelf.scanScreenshots(in: folder)
        XCTAssertTrue(shelf.files.isEmpty)
        XCTAssertEqual(announced.count, 1)
    }

    func testScreenshotFolderFollowsTheSystemSetting() throws {
        let suite = "notchlet.tests.screencapture"
        let settings = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { settings.removePersistentDomain(forName: suite) }
        XCTAssertEqual(ShelfManager.screenshotFolder(settings: settings).lastPathComponent, "Desktop")
        settings.set("~/Captures", forKey: "location")
        XCTAssertEqual(ShelfManager.screenshotFolder(settings: settings).path,
                       NSHomeDirectory() + "/Captures")
    }

    // MARK: - Téléchargements

    private func download(_ name: String) -> Progress {
        let progress = Progress(totalUnitCount: 100)
        progress.setUserInfoObject(folder.appendingPathComponent(name), forKey: .fileURLKey)
        return progress
    }

    func testDownloadProgressAndEnd() {
        let downloads = DownloadManager()
        var finished: [String] = []
        downloads.onFinished = { finished.append($0) }

        let file = download("film.mp4.crdownload")
        file.completedUnitCount = 40
        downloads.published(file)
        XCTAssertEqual(downloads.current, .init(name: "film.mp4", fraction: 0.4))

        let cancelled = download("autre.zip.download")
        downloads.published(cancelled)
        cancelled.cancel()
        downloads.unpublished(cancelled)

        file.completedUnitCount = 100
        downloads.unpublished(file)
        XCTAssertNil(downloads.current)
        XCTAssertEqual(finished, ["film.mp4"])
    }

    func testDisplayNameDropsBrowserExtensions() {
        XCTAssertEqual(DownloadManager.displayName(of: URL(fileURLWithPath: "/a/b.pdf.part")), "b.pdf")
        XCTAssertEqual(DownloadManager.displayName(of: URL(fileURLWithPath: "/a/b.pdf")), "b.pdf")
    }

    func testImageQuickActionsNeverOverwrite() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        // Image PNG de 40 × 20 pixels.
        let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 40, pixelsHigh: 20, bitsPerSample: 8,
                                   samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                   colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        let original = folder.appendingPathComponent("photo.png")
        try rep.representation(using: .png, properties: [:])!.write(to: original)
        XCTAssertTrue(ShelfManager.isImage(original))

        let jpeg = try XCTUnwrap(ShelfManager.convert(original, action: .jpeg, into: folder))
        XCTAssertEqual(jpeg.lastPathComponent, "photo.jpg")
        let png = try XCTUnwrap(ShelfManager.convert(original, action: .png, into: folder))
        XCTAssertEqual(png.lastPathComponent, "photo 2.png")
        let half = try XCTUnwrap(ShelfManager.convert(original, action: .half, into: folder))
        XCTAssertEqual(half.lastPathComponent, "photo (50 %).png")
        XCTAssertEqual(NSBitmapImageRep(data: try Data(contentsOf: half))?.pixelsWide, 20)
    }

    func testColorHex() {
        XCTAssertEqual(ColorPickedActivity.hex(of: NSColor(srgbRed: 1, green: 0.69, blue: 0, alpha: 1)), "#FFB000")
        XCTAssertEqual(ColorPickedActivity.hex(of: .black), "#000000")
    }
}
