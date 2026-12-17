import AppKit
import SwiftUI
import WidgetKit

/// Copie du type écrit par Notchlet (NowPlayingWidgetWriter) : les deux cibles ne partagent pas de code.
struct NowPlayingSnapshot: Codable {
    var title: String
    var artist: String
    var isPlaying: Bool
    var position: TimeInterval?
    var duration: TimeInterval?
    var updatedAt: Date?
    var lyrics: [Line]?

    struct Line: Codable {
        var time: TimeInterval
        var text: String
    }

    /// Début et fin du morceau sur l'horloge, pour que la barre avance seule pendant la lecture.
    var playback: ClosedRange<Date>? {
        guard let position, let duration, let updatedAt, duration > 0 else { return nil }
        let start = updatedAt.addingTimeInterval(-position)
        return start...start.addingTimeInterval(duration)
    }

    /// Position dans le morceau à `date` : elle avance pendant la lecture, reste figée en pause.
    func position(at date: Date) -> TimeInterval {
        guard let position else { return 0 }
        guard isPlaying, let updatedAt else { return position }
        return position + date.timeIntervalSince(updatedAt)
    }

    /// Ligne chantée à `date`, ou `nil` avant la première et pendant les silences.
    func lyric(at date: Date) -> String? {
        let now = position(at: date)
        guard let line = lyrics?.last(where: { $0.time <= now }), !line.text.isEmpty else { return nil }
        return line.text
    }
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

    /// Une entrée par ligne de paroles à venir : macOS affiche chacune à son heure, sans réveiller
    /// le widget. En pause ou sans paroles, l'entrée actuelle suffit.
    func lyricEntries() -> [NowPlayingEntry] {
        guard let snapshot, snapshot.isPlaying, let lines = snapshot.lyrics, let playback = snapshot.playback
        else { return [self] }
        let upcoming = lines
            .map { playback.lowerBound.addingTimeInterval($0.time) }
            .filter { $0 > date && $0 < playback.upperBound }
            .map { NowPlayingEntry(date: $0, snapshot: snapshot, artwork: artwork) }
        return [self] + upcoming
    }
}

/// Le widget ne se met pas à jour seul : Notchlet le redessine quand le morceau change.
/// Entre deux, la barre et les temps avancent d'eux-mêmes, sans réveiller le widget.
struct NowPlayingProvider: TimelineProvider {
    func placeholder(in context: Context) -> NowPlayingEntry {
        NowPlayingEntry(date: .now, snapshot: NowPlayingSnapshot(title: "Titre", artist: "Artiste", isPlaying: true,
                                                                  position: 60, duration: 200, updatedAt: .now),
                        artwork: nil)
    }

    func getSnapshot(in context: Context, completion: @escaping (NowPlayingEntry) -> Void) {
        completion(.read())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<NowPlayingEntry>) -> Void) {
        completion(Timeline(entries: NowPlayingEntry.read().lyricEntries(), policy: .never))
    }
}

/// Ambre de l'accent par défaut de Notchlet.
private let accent = Color(red: 1, green: 0.62, blue: 0.04)

struct NowPlayingView: View {
    @Environment(\.widgetFamily) private var family
    let entry: NowPlayingEntry

    var body: some View {
        Group {
            if let snapshot = entry.snapshot {
                if family == .systemMedium { medium(snapshot) } else { small(snapshot) }
            } else {
                VStack(spacing: 6) {
                    Image(systemName: "music.note").font(.title2).foregroundStyle(.secondary)
                    Text("Rien en lecture").font(.caption).foregroundStyle(.secondary)
                }
            }
        }
        .containerBackground(for: .widget) { background }
        .environment(\.colorScheme, .dark)
    }

    // MARK: - Tailles

    private func small(_ snapshot: NowPlayingSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                cover.frame(width: 58, height: 58)
                Spacer(minLength: 0)
                stateBadge(snapshot)
            }
            Spacer(minLength: 6)
            Text(snapshot.title).font(.headline).lineLimit(1)
            if let line = snapshot.lyric(at: entry.date) {
                lyric(line).lineLimit(2)
            } else {
                Text(snapshot.artist).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 6)
            progressBar(snapshot)
        }
    }

    private func medium(_ snapshot: NowPlayingSnapshot) -> some View {
        HStack(spacing: 14) {
            cover.aspectRatio(1, contentMode: .fit)
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top) {
                    titles(snapshot, titleLines: 2)
                    Spacer(minLength: 4)
                    stateBadge(snapshot)
                }
                Spacer(minLength: 4)
                if let line = snapshot.lyric(at: entry.date) {
                    lyric(line).lineLimit(2)
                    Spacer(minLength: 4)
                }
                progressBar(snapshot)
                times(snapshot).padding(.top, 5)
            }
        }
    }

    // MARK: - Éléments

    /// La pochette floutée et assombrie remplit le fond, comme l'île avec le style « Pochette ».
    private var background: some View {
        ZStack {
            Color.black
            if let artwork = entry.artwork {
                Image(nsImage: artwork).resizable().aspectRatio(contentMode: .fill)
                    .blur(radius: 30).opacity(0.55)
            }
            LinearGradient(colors: [.black.opacity(0.15), .black.opacity(0.6)], startPoint: .top, endPoint: .bottom)
        }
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
        .shadow(color: .black.opacity(0.4), radius: 6, y: 3)
        .accessibilityHidden(true)
    }

    private func titles(_ snapshot: NowPlayingSnapshot, titleLines: Int) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(snapshot.title).font(.headline).lineLimit(titleLines)
            Text(snapshot.artist).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
        }
    }

    /// Ligne de paroles chantée, en blanc pour se détacher de l'artiste.
    private func lyric(_ line: String) -> some View {
        Text(line).font(.subheadline.weight(.semibold)).foregroundStyle(.white)
            .fixedSize(horizontal: false, vertical: true)
    }

    /// Pastille ambre au symbole d'un lecteur : pause pendant la lecture, lecture en pause.
    /// Pas cliquable : les boutons de widget (App Intents) exigent une app signée par un compte développeur.
    private func stateBadge(_ snapshot: NowPlayingSnapshot) -> some View {
        Image(systemName: snapshot.isPlaying ? "pause.fill" : "play.fill")
            .font(.system(size: 13, weight: .bold))
            .foregroundStyle(.black)
            .frame(width: 30, height: 30)
            .background(accent, in: Circle())
            .accessibilityLabel(snapshot.isPlaying ? "En lecture" : "En pause")
    }

    /// Pendant la lecture, la barre avance seule jusqu'à la fin du morceau ; en pause, elle est figée.
    @ViewBuilder
    private func progressBar(_ snapshot: NowPlayingSnapshot) -> some View {
        if let playback = snapshot.playback {
            if snapshot.isPlaying {
                ProgressView(timerInterval: playback, countsDown: false) { EmptyView() } currentValueLabel: { EmptyView() }
                    .progressViewStyle(.linear).tint(accent)
            } else {
                ProgressView(value: min(snapshot.position ?? 0, snapshot.duration ?? 0), total: snapshot.duration ?? 1)
                    .progressViewStyle(.linear).tint(accent)
            }
        }
    }

    /// Temps écoulé et temps restant, comme dans l'île.
    @ViewBuilder
    private func times(_ snapshot: NowPlayingSnapshot) -> some View {
        if let playback = snapshot.playback {
            // Un compteur réserve la largeur de son plus long texte : on l'aligne dans un cadre
            // pleine largeur plutôt qu'avec un Spacer, sinon le temps restant flotte au milieu.
            HStack(spacing: 0) {
                Group {
                    if snapshot.isPlaying {
                        Text(timerInterval: playback, countsDown: false)
                    } else {
                        Text(Duration.seconds(snapshot.position ?? 0), format: .time(pattern: .minuteSecond))
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Group {
                    if snapshot.isPlaying {
                        Text("-") + Text(timerInterval: playback, countsDown: true)
                    } else {
                        Text("-") + Text(Duration.seconds((snapshot.duration ?? 0) - (snapshot.position ?? 0)),
                                         format: .time(pattern: .minuteSecond))
                    }
                }
                .multilineTextAlignment(.trailing)
                .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .font(.caption2.monospacedDigit())
            .foregroundStyle(.secondary)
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
