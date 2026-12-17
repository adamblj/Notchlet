import AppKit
import SwiftUI
import WidgetKit

/// Copie du type écrit par Notchlet (NowPlayingWidgetWriter) : les deux cibles ne partagent pas de code.
struct NowPlayingSnapshot: Codable {
    var title: String
    var artist: String
    var isPlaying: Bool
}

struct NowPlayingEntry: TimelineEntry {
    let date: Date
    let snapshot: NowPlayingSnapshot?
    let artwork: NSImage?

    /// Lit les fichiers écrits par Notchlet. Dans le bac à sable, le dossier personnel pointe vers
    /// le conteneur du widget : on prend le vrai, celui autorisé dans Config/Widget.entitlements.
    static func read() -> NowPlayingEntry {
        let home = getpwuid(getuid()).map { String(cString: $0.pointee.pw_dir) } ?? NSHomeDirectory()
        let folder = URL(fileURLWithPath: home).appendingPathComponent("Library/Application Support/Notchlet/Widget")
        let snapshot = (try? Data(contentsOf: folder.appendingPathComponent("nowplaying.json")))
            .flatMap { try? JSONDecoder().decode(NowPlayingSnapshot.self, from: $0) }
        let artwork = snapshot == nil ? nil : NSImage(contentsOf: folder.appendingPathComponent("artwork"))
        return NowPlayingEntry(date: .now, snapshot: snapshot, artwork: artwork)
    }
}

/// Le widget ne se met pas à jour seul : Notchlet le redessine quand le morceau change.
struct NowPlayingProvider: TimelineProvider {
    func placeholder(in context: Context) -> NowPlayingEntry {
        NowPlayingEntry(date: .now, snapshot: NowPlayingSnapshot(title: "Titre", artist: "Artiste", isPlaying: true), artwork: nil)
    }

    func getSnapshot(in context: Context, completion: @escaping (NowPlayingEntry) -> Void) {
        completion(.read())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<NowPlayingEntry>) -> Void) {
        completion(Timeline(entries: [.read()], policy: .never))
    }
}

struct NowPlayingView: View {
    @Environment(\.widgetFamily) private var family
    let entry: NowPlayingEntry

    var body: some View {
        Group {
            if let snapshot = entry.snapshot {
                if family == .systemMedium {
                    HStack(spacing: 14) {
                        cover.frame(width: 110, height: 110)
                        details(snapshot)
                        Spacer(minLength: 0)
                    }
                } else {
                    VStack(alignment: .leading, spacing: 8) {
                        cover.frame(width: 64, height: 64)
                        Spacer(minLength: 0)
                        details(snapshot)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            } else {
                VStack(spacing: 6) {
                    Image(systemName: "music.note").font(.title2).foregroundStyle(.secondary)
                    Text("Rien en lecture").font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .containerBackground(for: .widget) { Color.black }
        .environment(\.colorScheme, .dark)
    }

    private var cover: some View {
        Group {
            if let artwork = entry.artwork {
                Image(nsImage: artwork).resizable().aspectRatio(contentMode: .fill)
            } else {
                Image(systemName: "music.note").font(.title).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.white.opacity(0.1))
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .accessibilityHidden(true)
    }

    private func details(_ snapshot: NowPlayingSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(snapshot.title).font(.headline).lineLimit(2)
            Text(snapshot.artist).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
            // Même ambre que l'accent par défaut de Notchlet.
            Label(snapshot.isPlaying ? "En lecture" : "En pause",
                  systemImage: snapshot.isPlaying ? "play.fill" : "pause.fill")
                .font(.caption2)
                .foregroundStyle(Color(red: 1, green: 0.62, blue: 0.04))
                .padding(.top, 4)
        }
    }
}

@main
struct NowPlayingWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "NowPlaying", provider: NowPlayingProvider()) { entry in
            NowPlayingView(entry: entry)
        }
        .configurationDisplayName("Lecture en cours")
        .description("Le morceau joué dans Spotify ou Musique, transmis par Notchlet.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}
