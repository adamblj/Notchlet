// Pour le type AudioDeviceID gardé dans un @State : rien n'est appelé dans Core Audio ici.
import CoreAudio
import SwiftUI

/// Île ouverte quand un morceau est en cours : pochette, titre, progression et commandes.
struct MusicOpenView: View {
    @ObservedObject var vm: NotchViewModel
    @ObservedObject var media: MediaManager
    @AppStorage(SettingsKey.musicColorStyle) private var style = MusicColorStyle.artwork
    @AppStorage(SettingsKey.lyricsEnabled) private var lyricsEnabled = false

    private var accent: Color { style.accent(from: media.accentColor) }

    private var openLabel: LocalizedStringKey {
        media.isVideo ? "Ouvrir le navigateur" : media.isSpotify ? "Ouvrir Spotify" : "Ouvrir Musique"
    }

    var body: some View {
        let besideNotch = vm.artworkFitsBesideNotch
        // Sous l'encoche, les lignes se resserrent pour que les commandes tiennent encore.
        VStack(spacing: besideNotch ? 13 : 8) {
            // La pochette occupe le coin à côté de l'encoche ; le texte s'aligne en bas pour
            // commencer sous l'encoche.
            HStack(alignment: .bottom, spacing: 12) {
                Button { media.openPlayer() } label: {
                    ArtworkImage(media: media, size: 56, cornerRadius: 11)
                }
                .buttonStyle(.plain)
                .help(openLabel)
                .accessibilityLabel(openLabel)
                VStack(alignment: .leading, spacing: 2) {
                    Text(media.track?.title ?? "")
                        .font(.system(size: 14, weight: .semibold))
                        .lineLimit(1)
                    // Les paroles prennent la place de l'artiste : une ligne de plus pousserait
                    // le titre sous l'encoche.
                    if lyricsEnabled, !media.isVideo {
                        LyricsLine(lyrics: vm.lyrics, media: media, color: accent)
                    } else {
                        ArtistText(artist: media.track?.artist ?? "")
                    }
                }
                .padding(.bottom, 4)
                Spacer(minLength: 8)
                MusicBars(levels: vm.audioLevel, isPlaying: media.isPlaying, color: accent)
                    .padding(.bottom, 8)
            }

            if let progress = media.progress {
                TrackProgressBar(progress: progress, isPlaying: media.isPlaying, color: accent,
                                 onSeek: { media.seek(to: $0) })
            }

            HStack {
                // Aléatoire, répétition et favoris n'ont pas de sens pour une vidéo : le bouton
                // reste invisible pour garder les commandes à leur place.
                MusicSideControl(media: media)
                    .opacity(media.isVideo ? 0 : 1)
                    .disabled(media.isVideo)
                Spacer()
                ControlButton(symbol: media.isVideo ? "gobackward.10" : "backward.fill", size: 18) { media.previous() }
                Spacer()
                ControlButton(symbol: media.isPlaying ? "pause.fill" : "play.fill", size: 24) { media.playPause() }
                Spacer()
                ControlButton(symbol: media.isVideo ? "goforward.10" : "forward.fill", size: 18) { media.next() }
                Spacer()
                ControlButton(symbol: AudioOutputSymbol.current, size: 15, isActive: vm.showsVolumeControl, isDevice: true) {
                    vm.showsVolumeControl.toggle()
                }
            }

            if vm.showsVolumeControl {
                VolumeRow()
                    .transition(.opacity)
            }
        }
        // 18 points de marge visible, plus ce que la forme de l'île retire sur les côtés.
        .padding(.horizontal, 18 + vm.openTopRadius)
        .padding(.top, besideNotch ? 18 : vm.geometry.notchSize.height + 4)
    }
}

/// Bouton configurable à gauche des commandes.
private struct MusicSideControl: View {
    @ObservedObject var media: MediaManager
    @AppStorage(SettingsKey.musicSideButton) private var button = MusicSideButton.shuffle
    /// Spotify ne dit pas si le morceau est liké : on confirme seulement l'envoi du raccourci.
    @State private var didSendLike = false

    var body: some View {
        switch button {
        case .shuffle:
            ControlButton(symbol: button.symbol, size: 15, isActive: media.isShuffling) { media.toggleShuffle() }
        case .repeatTrack:
            ControlButton(symbol: button.symbol, size: 15, isActive: media.isRepeating) { media.toggleRepeat() }
        case .favorite:
            ControlButton(symbol: didSendLike ? "checkmark" : (media.isFavorite ? "heart.fill" : "heart"),
                          size: 15, isActive: media.isFavorite) {
                media.toggleFavorite()
                guard media.isSpotify else { return }
                didSendLike = true
                Task {
                    try? await Task.sleep(nanoseconds: 1_500_000_000)
                    didSendLike = false
                }
            }
        }
    }
}

private struct ArtistText: View {
    let artist: String

    var body: some View {
        Text(artist)
            .font(.system(size: 12))
            .foregroundStyle(.white.opacity(0.6))
            .lineLimit(1)
    }
}

/// Ligne de paroles chantée en ce moment, à la place de l'artiste. L'artiste revient avant la
/// première ligne, pendant les silences et quand LRCLIB n'a pas de paroles synchronisées.
private struct LyricsLine: View {
    @ObservedObject var lyrics: LyricsManager
    @ObservedObject var media: MediaManager
    let color: Color
    @AppStorage(SettingsKey.lyricsOffset) private var offset = 0.0

    var body: some View {
        // Deux fois par seconde : assez pour suivre le chant, sans travail inutile.
        TimelineView(.periodic(from: .now, by: 0.5)) { context in
            let position = (media.progress?.position(at: context.date, isPlaying: media.isPlaying) ?? 0) + offset
            LyricText(line: LyricsManager.line(at: position, in: lyrics.lines),
                      artist: media.track?.artist ?? "", color: color)
        }
        .task(id: media.track) {
            await lyrics.load(for: media.track, duration: media.progress?.duration)
        }
    }
}

private struct LyricText: View {
    let line: String?
    let artist: String
    let color: Color

    var body: some View {
        ZStack(alignment: .leading) {
            if let line {
                Text(verbatim: line)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(color)
                    .lineLimit(1)
                    .id(line)
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            } else {
                ArtistText(artist: artist)
                    .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.25), value: line)
    }
}

/// Symbole de la sortie audio en cours.
@MainActor
enum AudioOutputSymbol {
    static var current: String { forced ?? symbol(deviceName: AudioOutput.deviceName) }
    /// Les tests en images fixent le symbole : sinon l'image changerait avec la sortie de ce Mac.
    static var forced: String?

    static func symbol(deviceName: String?) -> String {
        guard let name = deviceName?.lowercased() else { return "speaker.wave.2.fill" }
        if name.contains("macbook") { return "laptopcomputer" }
        return BluetoothActivity.symbol(name: name, minorType: "Speaker")
    }
}

/// Ligne de volume. Le réglage s'applique pendant le glissement, pour entendre le résultat.
private struct VolumeRow: View {
    @State private var volume = AudioOutput.volume ?? 0
    /// Lues à l'ouverture de la ligne, pas à chaque mouvement du curseur.
    @State private var devices: [AudioOutput.Device] = []
    @State private var currentDevice = AudioOutput.currentDeviceID

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "speaker.fill")
                .font(.system(size: 11))
                .foregroundStyle(.white.opacity(0.6))
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.2)).frame(height: 5)
                    Capsule().fill(Color.white).frame(width: proxy.size.width * CGFloat(volume), height: 5)
                }
                .frame(maxHeight: .infinity)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0).onChanged { value in
                        volume = Float(min(max(value.location.x / proxy.size.width, 0), 1))
                        AudioOutput.setVolume(volume)
                        AudioOutput.setMuted(false)
                    }
                )
            }
            .frame(height: 14)
            Image(systemName: "speaker.wave.3.fill")
                .font(.system(size: 11))
                .foregroundStyle(.white.opacity(0.6))
            if devices.count > 1 { outputMenu }
        }
        .padding(.top, 2)
        .onAppear { devices = AudioOutput.outputDevices }
    }

    /// Choix de la sortie : AirPods, haut-parleurs, écran…
    private var outputMenu: some View {
        Menu {
            ForEach(devices) { device in
                Button {
                    AudioOutput.setOutputDevice(device.id)
                    currentDevice = AudioOutput.currentDeviceID
                    // Chaque sortie a son propre volume.
                    volume = AudioOutput.volume ?? volume
                } label: {
                    if device.id == currentDevice {
                        Label(device.name, systemImage: "checkmark")
                    } else {
                        Text(device.name)
                    }
                }
            }
        } label: {
            Image(systemName: AudioOutputSymbol.symbol(deviceName: devices.first { $0.id == currentDevice }?.name))
                .font(.system(size: 12, weight: .semibold))
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
        .help(Text("Sortie audio"))
        .accessibilityLabel(Text("Sortie audio"))
    }
}
