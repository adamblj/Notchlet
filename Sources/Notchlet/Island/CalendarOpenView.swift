import SwiftUI

/// Île ouverte : les événements du jour choisi à gauche, avec un bouton pour rejoindre les
/// visioconférences ; à droite, le jour, entre deux flèches pour passer à la veille ou au lendemain.
struct CalendarOpenView: View {
    /// Prochains événements (48 h), tenus à jour par CalendarManager : ils servent aussi de signal
    /// pour relire le jour choisi quand le calendrier change.
    let events: [CalendarEvent]
    let horizontalPadding: CGFloat
    var trailingInset: CGFloat = 0
    let topPadding: CGFloat
    /// Événements d'un jour, lus par CalendarManager (la vue ne parle pas à EventKit).
    let eventsOn: (Date) -> [CalendarEvent]
    let onJoin: (CalendarEvent) -> Void
    let onOpen: () -> Void

    /// Décalage en jours depuis aujourd'hui : négatif pour les jours passés.
    @State private var dayOffset = 0
    @State private var dayEvents: [CalendarEvent] = []

    /// Les tests fixent « aujourd'hui » pour que l'image de référence ne change pas chaque jour.
    static var fixedToday: Date?
    static var today: Date { Calendar.current.startOfDay(for: fixedToday ?? Date()) }

    private var selectedDay: Date {
        Calendar.current.date(byAdding: .day, value: dayOffset, to: Self.today) ?? Self.today
    }

    /// Aujourd'hui : les prochains événements déjà lus, jusqu'à minuit. Autre jour : une lecture.
    private func loadDay() {
        if dayOffset == 0 {
            let midnight = Calendar.current.date(byAdding: .day, value: 1, to: Self.today) ?? Self.today
            dayEvents = events.filter { $0.start < midnight }
        } else {
            dayEvents = eventsOn(selectedDay)
        }
    }

    var body: some View {
        // Le sélecteur dans le coin en bas à droite, sous les boutons des pages ; la liste lui
        // laisse la colonne de droite.
        ZStack(alignment: .bottomTrailing) {
            eventList
                .padding(.trailing, max(trailingInset, 104))
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            DayPicker(offset: $dayOffset)
                .padding(.bottom, 14)
        }
        .padding(.horizontal, horizontalPadding)
        .padding(.top, topPadding)
        .onAppear(perform: loadDay)
        .onChange(of: dayOffset) { _ in loadDay() }
        .onChange(of: events) { _ in loadDay() }
    }

    /// Trois événements tiennent ; au-delà, deux et le nombre des autres.
    private var eventList: some View {
        let visible = dayEvents.count > 3 ? 2 : 3
        return VStack(alignment: .leading, spacing: 6) {
            if dayEvents.isEmpty {
                HStack(spacing: 8) {
                    Image(systemName: "calendar")
                        .font(.system(size: 18))
                    Text(dayOffset == 0 ? "Aucun événement à venir" : "Aucun événement ce jour-là")
                        .font(.system(size: 13, weight: .medium))
                }
                .foregroundStyle(.white.opacity(0.5))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 20)
            }
            ForEach(dayEvents.prefix(visible)) { event in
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
                                Text(Self.dayTimeLabel(for: event))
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
                        // Une icône plutôt que « Rejoindre » : le sélecteur de jour prend la place.
                        Button { onJoin(event) } label: {
                            Image(systemName: "video.fill")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(.black)
                                .frame(width: 28, height: 24)
                                .background(Capsule().fill(NotchletStyle.accent))
                        }
                        .buttonStyle(.plain)
                        .help("Rejoindre")
                        .accessibilityLabel("Rejoindre")
                    }
                }
                .frame(height: 36)
            }
            if dayEvents.count > visible {
                Button(action: onOpen) {
                    Text("+\(dayEvents.count - visible) dans Calendrier")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.white.opacity(0.6))
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.plain)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Tous les événements affichés sont du jour choisi : l'heure suffit.
    static func dayTimeLabel(for event: CalendarEvent) -> String {
        if event.isAllDay { return String(localized: "Toute la journée") }
        return "\(event.start.formatted(date: .omitted, time: .shortened)) – \(event.end.formatted(date: .omitted, time: .shortened))"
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

/// Le jour choisi entre deux flèches : ‹ la veille, › le lendemain. Un clic sur le jour revient à
/// aujourd'hui, qui est écrit dans la couleur d'accent.
private struct DayPicker: View {
    @Binding var offset: Int

    var body: some View {
        let today = CalendarOpenView.today
        let day = Calendar.current.date(byAdding: .day, value: offset, to: today) ?? today
        let isToday = offset == 0
        HStack(spacing: 0) {
            arrow("chevron.left", label: "Jour précédent") { offset -= 1 }
            Button { offset = 0 } label: {
                VStack(spacing: 0) {
                    Text(day.formatted(.dateTime.weekday(.abbreviated)).uppercased())
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(isToday ? NotchletStyle.accent : .white.opacity(0.6))
                    Text(day.formatted(.dateTime.day()))
                        .font(.system(size: 26, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(isToday ? NotchletStyle.accent : .white)
                        .contentTransition(.numericText())
                    Text(day.formatted(.dateTime.month(.wide)))
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.white.opacity(0.6))
                }
                // Le mois le plus long (« septembre ») tient sur une ligne.
                .fixedSize()
                .frame(minWidth: 48)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(isToday ? Text("Aujourd'hui") : Text("Revenir à aujourd'hui"))
            .accessibilityLabel(day.formatted(date: .complete, time: .omitted))
            arrow("chevron.right", label: "Jour suivant") { offset += 1 }
        }
        .animation(.snappy(duration: 0.2), value: offset)
    }

    private func arrow(_ symbol: String, label: LocalizedStringKey, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 10, weight: .bold))
                .frame(width: 22, height: 22)
                .islandButtonBackground(Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}
