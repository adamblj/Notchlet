import AppKit

/// Minuteur lancé depuis l'île. On garde la date de fin plutôt qu'un décompte : l'affichage
/// la compare à l'heure, et un seul timer se déclenche à la fin.
@MainActor
final class TimerManager: NSObject, ObservableObject {
    /// Fin prévue, quand le minuteur tourne.
    @Published private(set) var endDate: Date? { didSet { onChange?() } }
    /// Temps restant figé, quand le minuteur est en pause.
    @Published private(set) var pausedRemaining: TimeInterval? { didSet { onChange?() } }
    /// Durée totale, pour la barre de progression.
    @Published private(set) var total: TimeInterval = 0

    /// Appelé quand le temps est écoulé.
    var onFinished: (@MainActor () -> Void)?
    /// Appelé à chaque départ, pause, reprise, ajout de temps ou arrêt (pour le widget de bureau).
    var onChange: (@MainActor () -> Void)?

    private var timer: Timer?

    var isActive: Bool { endDate != nil || pausedRemaining != nil }
    var isPaused: Bool { pausedRemaining != nil }

    func remaining(at date: Date = Date()) -> TimeInterval {
        if let pausedRemaining { return pausedRemaining }
        guard let endDate else { return 0 }
        return max(endDate.timeIntervalSince(date), 0)
    }

    /// Part écoulée, de 0 à 1.
    func progress(at date: Date = Date()) -> Double {
        guard total > 0 else { return 0 }
        return min(max(1 - remaining(at: date) / total, 0), 1)
    }

    func start(_ seconds: TimeInterval, now: Date = Date()) {
        guard seconds > 0 else { return }
        total = seconds
        pausedRemaining = nil
        endDate = now.addingTimeInterval(seconds)
        schedule()
    }

    func pause(now: Date = Date()) {
        guard endDate != nil else { return }
        pausedRemaining = remaining(at: now)
        endDate = nil
        timer?.invalidate()
    }

    func resume(now: Date = Date()) {
        guard let pausedRemaining else { return }
        self.pausedRemaining = nil
        endDate = now.addingTimeInterval(pausedRemaining)
        schedule()
    }

    /// Ajoute (ou retire, si négatif) du temps, sans descendre sous une seconde.
    func add(_ seconds: TimeInterval, now: Date = Date()) {
        guard isActive else { return }
        let new = max(remaining(at: now) + seconds, 1)
        total = max(total + seconds, new)
        if isPaused {
            pausedRemaining = new
        } else {
            endDate = now.addingTimeInterval(new)
            schedule()
        }
    }

    func cancel() {
        timer?.invalidate()
        timer = nil
        endDate = nil
        pausedRemaining = nil
    }

    private func schedule() {
        timer?.invalidate()
        guard let endDate else { return }
        let timer = Timer(fireAt: endDate, interval: 0, target: self, selector: #selector(finish),
                          userInfo: nil, repeats: false)
        // Mode `.common` : le minuteur sonne même pendant un survol ou un défilement.
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    @objc private func finish() {
        cancel()
        if UserDefaults.standard.bool(forKey: SettingsKey.timerSoundEnabled) {
            NSSound(named: "Glass")?.play()
        }
        onFinished?()
    }

    /// "4:05", ou "1:02:03" au-delà d'une heure.
    nonisolated static func format(_ seconds: TimeInterval) -> String {
        let total = Int(seconds.rounded(.up))
        let (hours, minutes, secs) = (total / 3600, total % 3600 / 60, total % 60)
        return hours > 0 ? String(format: "%d:%02d:%02d", hours, minutes, secs)
                         : String(format: "%d:%02d", minutes, secs)
    }
}
