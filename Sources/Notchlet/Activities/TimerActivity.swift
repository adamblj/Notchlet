import SwiftUI

/// Activité de fond : le minuteur tourne ou est en pause.
struct TimerActivity: Activity {
    let timer: TimerManager

    let id = "timer"
    var closedWing: CGFloat { 50 }
    var closedView: AnyView {
        AnyView(HStack {
            Image(systemName: "timer")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(NotchletStyle.accent)
            Spacer()
            TimerCountdown(timer: timer)
        })
    }
    var compactView: AnyView? { AnyView(TimerCountdown(timer: timer)) }
}

/// Temps restant. `Text(timerInterval:)` se met à jour tout seul chaque seconde.
struct TimerCountdown: View {
    @ObservedObject var timer: TimerManager
    var size: CGFloat = 12

    var body: some View {
        Group {
            if let end = timer.endDate, end > Date() {
                Text(timerInterval: Date()...end, countsDown: true)
            } else {
                Text(TimerManager.format(timer.remaining()))
                    .opacity(0.6)
            }
        }
        .font(.system(size: size, weight: .semibold))
        .monospacedDigit()
        .foregroundStyle(NotchletStyle.accent)
        .fixedSize()
    }
}

/// Activité brève : le temps est écoulé.
struct TimerDoneActivity: Activity {
    let id = "timer.done"
    var displayDuration: TimeInterval { 6 }
    var closedWing: CGFloat { 60 }
    var closedView: AnyView {
        AnyView(HStack {
            Image(systemName: "timer")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(NotchletStyle.accent)
            Spacer()
            Text("Terminé")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(NotchletStyle.accent)
                .fixedSize()
        })
    }
}

/// Mode Duo : une activité de chaque côté de l'encoche, par exemple la pochette à gauche et
/// le minuteur à droite.
struct DuoActivity: Activity {
    let left: any Activity
    let right: any Activity

    var id: String { "duo.\(left.id).\(right.id)" }
    var closedWing: CGFloat { 50 }
    var closedView: AnyView {
        AnyView(HStack {
            left.compactView
            Spacer()
            right.compactView
        })
    }
}
