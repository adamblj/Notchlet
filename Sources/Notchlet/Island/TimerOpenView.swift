import SwiftUI

/// Île ouverte : le minuteur. Sans minuteur en cours, des durées toutes prêtes et une durée
/// au choix ; pendant le décompte, le temps restant, la progression et les commandes.
struct TimerOpenView: View {
    @ObservedObject var timer: TimerManager
    let horizontalPadding: CGFloat
    let topPadding: CGFloat
    /// Durée au choix, en minutes.
    @State private var customMinutes = 20

    private static let presets = [1, 5, 10, 15, 25, 45]

    var body: some View {
        VStack(spacing: 12) {
            if timer.isActive {
                running
            } else {
                picker
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(.horizontal, horizontalPadding)
        .padding(.top, topPadding)
        .padding(.bottom, 14)
    }

    private var picker: some View {
        VStack(spacing: 12) {
            HStack(spacing: 6) {
                ForEach(Self.presets, id: \.self) { minutes in
                    Button { timer.start(TimeInterval(minutes * 60)) } label: {
                        Text("\(minutes) min")
                            .font(.system(size: 12, weight: .semibold))
                            .frame(maxWidth: .infinity)
                            .frame(height: 30)
                            .background(Capsule().fill(Color.white.opacity(0.12)))
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Minuteur de \(minutes) minutes")
                }
            }
            HStack(spacing: 6) {
                ControlButton(symbol: "minus", size: 13) { customMinutes = max(customMinutes - 1, 1) }
                    .accessibilityLabel("Une minute de moins")
                Text("\(customMinutes) min")
                    .font(.system(size: 20, weight: .semibold))
                    .monospacedDigit()
                    .frame(minWidth: 76)
                ControlButton(symbol: "plus", size: 13) { customMinutes = min(customMinutes + 1, 180) }
                    .accessibilityLabel("Une minute de plus")
                Button { timer.start(TimeInterval(customMinutes * 60)) } label: {
                    Label("Démarrer", systemImage: "play.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .fixedSize()
                        .foregroundStyle(.black)
                        .padding(.horizontal, 14)
                        .frame(height: 30)
                        .background(Capsule().fill(NotchletStyle.accent))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .padding(.leading, 8)
            }
        }
    }

    private var running: some View {
        VStack(spacing: 10) {
            TimerCountdown(timer: timer, size: 34)
            // La barre avance une fois par seconde, et s'arrête en pause.
            TimelineView(.periodic(from: .now, by: 1)) { context in
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.2))
                        Capsule().fill(NotchletStyle.accent)
                            .frame(width: proxy.size.width * timer.progress(at: context.date))
                    }
                }
                .frame(height: 4)
            }
            HStack(spacing: 18) {
                ControlButton(symbol: "xmark", size: 15) { timer.cancel() }
                    .accessibilityLabel("Arrêter le minuteur")
                ControlButton(symbol: timer.isPaused ? "play.fill" : "pause.fill", size: 22) {
                    timer.isPaused ? timer.resume() : timer.pause()
                }
                .accessibilityLabel(timer.isPaused ? Text("Reprendre") : Text("Mettre en pause"))
                Button { timer.add(60) } label: {
                    Text("+1 min")
                        .font(.system(size: 13, weight: .semibold))
                        .frame(width: 60, height: 32)
                        .background(Capsule().fill(Color.white.opacity(0.12)))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
    }
}
