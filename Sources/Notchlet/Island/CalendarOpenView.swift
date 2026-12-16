import SwiftUI

/// Île ouverte : les prochains événements, avec un bouton pour rejoindre les visioconférences.
struct CalendarOpenView: View {
    let events: [CalendarEvent]
    let horizontalPadding: CGFloat
    var trailingInset: CGFloat = 0
    let topPadding: CGFloat
    let onJoin: (CalendarEvent) -> Void
    let onOpen: () -> Void

    var body: some View {
        VStack(spacing: 6) {
            if events.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "calendar")
                        .font(.system(size: 26))
                    Text("Aucun événement à venir")
                        .font(.system(size: 13, weight: .medium))
                }
                .foregroundStyle(.white.opacity(0.5))
                .frame(maxWidth: .infinity)
                .padding(.top, 24)
            }
            ForEach(events.prefix(3)) { event in
                HStack(spacing: 9) {
                    // Toute la ligne ouvre Calendrier, sauf le bouton « Rejoindre », qui garde son rôle.
                    Button(action: onOpen) {
                        HStack(spacing: 9) {
                            Capsule()
                                .fill(Color(cgColor: event.color))
                                .frame(width: 4, height: 28)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(event.title)
                                    .font(.system(size: 13, weight: .semibold))
                                    .lineLimit(1)
                                Text(Self.timeLabel(for: event, now: Date()))
                                    .font(.system(size: 11))
                                    .foregroundStyle(.white.opacity(0.6))
                                    .lineLimit(1)
                            }
                            Spacer(minLength: 4)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("Ouvrir Calendrier")
                    .accessibilityLabel("\(event.title), ouvrir Calendrier")
                    if event.joinLink != nil {
                        Button("Rejoindre") { onJoin(event) }
                            .buttonStyle(.plain)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.black)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(Capsule().fill(NotchletStyle.accent))
                    }
                }
                .frame(height: 36)
            }
        }
        .padding(.horizontal, horizontalPadding)
        .padding(.trailing, trailingInset)
        .padding(.top, topPadding)
    }

    static func timeLabel(for event: CalendarEvent, now: Date) -> String {
        let calendar = Calendar.current
        let day: String
        if calendar.isDateInToday(event.start) || event.start <= now {
            day = ""
        } else if calendar.isDateInTomorrow(event.start) {
            day = String(localized: "Demain")
        } else {
            day = event.start.formatted(.dateTime.weekday(.wide))
        }
        if event.isAllDay {
            return day.isEmpty ? String(localized: "Toute la journée") : String(localized: "\(day), toute la journée")
        }
        let time = event.start.formatted(date: .omitted, time: .shortened)
        return day.isEmpty ? time : "\(day), \(time)"
    }
}
