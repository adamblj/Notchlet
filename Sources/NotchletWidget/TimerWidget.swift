import SwiftUI
import WidgetKit

/// Copie du type écrit par Notchlet (DeskWidgetFiles) : les deux cibles ne partagent pas de code.
struct TimerSnapshot: Codable {
    var endDate: Date?
    var pausedRemaining: TimeInterval?
    var total: TimeInterval
}

struct TimerEntry: TimelineEntry {
    let date: Date
    let snapshot: TimerSnapshot?

    static func read() -> TimerEntry {
        let snapshot = (try? Data(contentsOf: widgetFolder.appendingPathComponent("timer.json")))
            .flatMap { try? JSONDecoder().decode(TimerSnapshot.self, from: $0) }
        return TimerEntry(date: .now, snapshot: snapshot)
    }
}

/// Le décompte avance seul. Une seconde entrée, à la fin prévue, efface le minuteur
/// même si Notchlet a été quitté entre-temps.
struct TimerProvider: TimelineProvider {
    func placeholder(in context: Context) -> TimerEntry {
        TimerEntry(date: .now, snapshot: TimerSnapshot(endDate: .now.addingTimeInterval(300), total: 600))
    }

    func getSnapshot(in context: Context, completion: @escaping (TimerEntry) -> Void) {
        completion(.read())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<TimerEntry>) -> Void) {
        let entry = TimerEntry.read()
        var entries = [entry]
        if let end = entry.snapshot?.endDate, end > entry.date {
            entries.append(TimerEntry(date: end, snapshot: nil))
        }
        completion(Timeline(entries: entries, policy: .never))
    }
}

struct TimerView: View {
    let entry: TimerEntry

    var body: some View {
        Group {
            if let snapshot = entry.snapshot, snapshot.total > 0,
               snapshot.pausedRemaining != nil || (snapshot.endDate ?? .distantPast) > entry.date {
                timer(snapshot)
            } else {
                WidgetPlaceholder(symbol: "timer", title: "Aucun minuteur", hint: "Lancez-en un depuis l'île")
            }
        }
        .containerBackground(for: .widget) {
            LinearGradient(colors: [accent.opacity(0.22), .black], startPoint: .topLeading, endPoint: .bottomTrailing)
        }
        .environment(\.colorScheme, .dark)
    }

    private func timer(_ snapshot: TimerSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Image(systemName: snapshot.pausedRemaining == nil ? "timer" : "pause.circle.fill")
                    .font(.title3.weight(.semibold)).foregroundStyle(accent)
                Spacer()
                if snapshot.pausedRemaining != nil {
                    Text("En pause").font(.caption.weight(.medium)).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 4)
            Group {
                if let paused = snapshot.pausedRemaining {
                    Text(Duration.seconds(paused.rounded(.up)),
                         format: .time(pattern: paused >= 3600 ? .hourMinuteSecond : .minuteSecond))
                } else if let range = range(snapshot) {
                    Text(timerInterval: range, countsDown: true)
                }
            }
            .font(.system(size: 38, weight: .semibold, design: .rounded).monospacedDigit())
            .minimumScaleFactor(0.5)
            .lineLimit(1)
            Text("sur \(Text(Duration.seconds(snapshot.total), format: .time(pattern: snapshot.total >= 3600 ? .hourMinuteSecond : .minuteSecond)))")
                .font(.caption).foregroundStyle(.secondary)
            Spacer(minLength: 6)
            Group {
                if let paused = snapshot.pausedRemaining {
                    ProgressView(value: paused, total: snapshot.total)
                } else if let range = range(snapshot) {
                    ProgressView(timerInterval: range, countsDown: true) { EmptyView() } currentValueLabel: { EmptyView() }
                }
            }
            .progressViewStyle(.linear).tint(accent)
        }
    }

    /// Du début (fin moins la durée totale) à la fin : le compteur et la barre en déduisent le reste.
    private func range(_ snapshot: TimerSnapshot) -> ClosedRange<Date>? {
        guard let end = snapshot.endDate else { return nil }
        return end.addingTimeInterval(-snapshot.total)...end
    }
}

struct TimerWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "Timer", provider: TimerProvider()) { entry in
            TimerView(entry: entry)
        }
        .configurationDisplayName("Minuteur")
        .description("Le minuteur lancé depuis l'île de Notchlet.")
        .supportedFamilies([.systemSmall])
    }
}
