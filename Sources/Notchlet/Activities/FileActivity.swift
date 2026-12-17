import SwiftUI

/// Activité de fond : un téléchargement est en cours.
struct DownloadActivity: Activity {
    let downloads: DownloadManager

    let id = "download"
    var closedWing: CGFloat { 50 }
    var closedView: AnyView {
        AnyView(HStack {
            Image(systemName: "arrow.down.circle.fill")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Color.blue)
            Spacer()
            DownloadProgressView(downloads: downloads)
        })
    }
    var compactView: AnyView? { AnyView(DownloadProgressView(downloads: downloads)) }
}

/// Anneau de progression et pourcentage.
struct DownloadProgressView: View {
    @ObservedObject var downloads: DownloadManager

    var body: some View {
        let fraction = downloads.current?.fraction ?? 0
        HStack(spacing: 5) {
            ZStack {
                Circle().stroke(Color.white.opacity(0.25), lineWidth: 2.5)
                Circle()
                    .trim(from: 0, to: fraction)
                    .stroke(Color.blue, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
            .frame(width: 14, height: 14)
            Text(fraction, format: .percent.precision(.fractionLength(0)))
                .font(.system(size: 12, weight: .semibold))
                .monospacedDigit()
                .fixedSize()
        }
        .animation(.linear(duration: 0.3), value: fraction)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("Téléchargement : \(Int(fraction * 100)) %"))
    }
}

/// Activité brève : un téléchargement vient de se terminer.
struct DownloadDoneActivity: Activity {
    let name: String

    var id: String { "download.done.\(name)" }
    var displayDuration: TimeInterval { 4 }
    /// Assez large pour « Téléchargé » (et « Downloaded ») : plus étroit, le mot passe sous l'encoche.
    var closedWing: CGFloat { 92 }
    var closedView: AnyView {
        AnyView(HStack {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Color.blue)
            Spacer()
            Text("Téléchargé")
                .font(.system(size: 12, weight: .semibold))
                .fixedSize()
        })
    }
    var closedFooter: AnyView? { AnyView(FileFooter(name: name)) }
}

/// Activité brève : une capture d'écran vient d'arriver sur l'étagère.
struct ScreenshotActivity: Activity {
    let url: URL

    var id: String { "screenshot.\(url.lastPathComponent)" }
    var displayDuration: TimeInterval { 3 }
    var closedWing: CGFloat { 50 }
    var closedView: AnyView {
        AnyView(HStack {
            ScreenshotThumbnail(url: url)
            Spacer()
            Image(systemName: "tray.and.arrow.down.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(NotchletStyle.accent)
        })
    }
    var closedFooter: AnyView? {
        AnyView(FileFooter(name: String(localized: "Capture ajoutée à l'étagère")))
    }
}

private struct ScreenshotThumbnail: View {
    let url: URL
    /// L'image n'est lue qu'une fois, à l'apparition de l'activité.
    @State private var image: NSImage?

    var body: some View {
        Group {
            if let image {
                Image(nsImage: image).resizable().scaledToFill()
            } else {
                Image(systemName: "camera.viewfinder").font(.system(size: 13))
            }
        }
        .frame(width: 26, height: 17)
        .clipShape(RoundedRectangle(cornerRadius: 3))
        .task { image = NSImage(contentsOf: url) }
    }
}

private struct FileFooter: View {
    let name: String

    var body: some View {
        Text(name)
            .islandFooterStyle()
            .truncationMode(.middle)
    }
}
