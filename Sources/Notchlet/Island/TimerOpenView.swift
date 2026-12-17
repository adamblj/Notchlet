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
            } else if #available(macOS 14, *) {
                TimerRulerPicker(timer: timer)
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
                            .islandButtonBackground(Capsule(), opacity: 0.12)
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
                        .islandButtonBackground(Capsule(), opacity: 0.12)
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
    }
}

/// Choix de la durée comme sur l'iPhone : une règle de minutes qu'on fait défiler sous un repère,
/// la durée en grand à droite, et un bouton pour lancer. macOS 14 : il faut le défilement aimanté.
@available(macOS 14, *)
private struct TimerRulerPicker: View {
    @ObservedObject var timer: TimerManager
    /// Minute sous le repère. `nil` pendant un instant au début du défilement. On part de 0,
    /// le début de la règle : c'est là que le défilement se trouve à l'ouverture.
    @State private var selection: Int? = 0
    @AppStorage(SettingsKey.hapticFeedback) private var haptics = true

    var body: some View {
        let minutes = selection ?? 0
        VStack(spacing: 6) {
            MinuteRuler(selection: $selection)
                .frame(height: 62)
            HStack(alignment: .center) {
                Button { timer.start(TimeInterval(minutes * 60)) } label: {
                    Text("Lancer le minuteur")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(NotchletStyle.accent)
                        .padding(.horizontal, 16)
                        .frame(height: 34)
                        .background(Capsule().fill(NotchletStyle.accent.opacity(0.22)))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                // À 0, rien à lancer : le bouton s'éteint, comme sur l'iPhone.
                .disabled(minutes == 0)
                .opacity(minutes == 0 ? 0.4 : 1)
                Spacer(minLength: 8)
                Text(TimerManager.format(TimeInterval(minutes * 60)))
                    .font(.system(size: 40, weight: .light))
                    .monospacedDigit()
                    .foregroundStyle(NotchletStyle.accent)
                    .contentTransition(.numericText())
                    .animation(.snappy(duration: 0.2), value: minutes)
                    .accessibilityLabel("\(minutes) minutes")
            }
        }
        // Un petit « clic » du trackpad à chaque minute, comme les crans d'une molette.
        .onChange(of: selection) { _, _ in
            if haptics { NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .now) }
        }
    }
}

/// Règle horizontale : un trait par minute, un nombre toutes les cinq. Le trait sous le repère
/// est la durée choisie ; les bords s'estompent.
@available(macOS 14, *)
private struct MinuteRuler: View {
    @Binding var selection: Int?
    private static let range = 0...180
    private static let step: CGFloat = 11

    var body: some View {
        GeometryReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 0) {
                    ForEach(Self.range, id: \.self) { minute in
                        tick(minute).frame(width: Self.step).id(minute)
                    }
                }
                .scrollTargetLayout()
            }
            // Une marge d'une demi-largeur : la première et la dernière minute peuvent venir au centre.
            .contentMargins(.horizontal, max(proxy.size.width / 2 - Self.step / 2, 0), for: .scrollContent)
            .scrollTargetBehavior(.viewAligned)
            .scrollPosition(id: $selection, anchor: .center)
        }
        .mask {
            LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.18),
                                   .init(color: .black, location: 0.82), .init(color: .clear, location: 1)],
                           startPoint: .leading, endPoint: .trailing)
        }
        .accessibilityElement()
        .accessibilityLabel("Durée du minuteur")
        .accessibilityValue("\(selection ?? 0) minutes")
        .accessibilityAdjustableAction { direction in
            let current = selection ?? 0
            selection = direction == .increment ? min(current + 1, Self.range.upperBound)
                                                 : max(current - 1, Self.range.lowerBound)
        }
    }

    private func tick(_ minute: Int) -> some View {
        let isSelected = minute == selection
        return VStack(spacing: 3) {
            // Les nombres débordent du trait sans élargir la règle.
            Text(minute % 5 == 0 ? "\(minute)" : " ")
                .font(.system(size: 13, weight: .semibold))
                .monospacedDigit()
                .fixedSize()
                .frame(width: Self.step)
                .foregroundStyle(isSelected ? Color.white : NotchletStyle.accent.opacity(0.85))
            // Le trait choisi grandit et s'illumine en blanc, avec un petit rebond.
            Capsule()
                .fill(isSelected ? Color.white : NotchletStyle.accent.opacity(minute % 5 == 0 ? 1 : 0.6))
                .frame(width: isSelected ? 3.5 : 2.5, height: 30)
                .scaleEffect(y: isSelected ? 1.2 : 1)
                .shadow(color: .white.opacity(isSelected ? 0.9 : 0), radius: 5)
                .shadow(color: .white.opacity(isSelected ? 0.5 : 0), radius: 10)
            // Le repère fait partie du trait choisi : il ne peut pas tomber à côté.
            Image(systemName: "triangle.fill")
                .font(.system(size: 8))
                .foregroundStyle(NotchletStyle.accent)
                .opacity(isSelected ? 1 : 0)
        }
        .animation(.spring(response: 0.25, dampingFraction: 0.55), value: isSelected)
    }
}
