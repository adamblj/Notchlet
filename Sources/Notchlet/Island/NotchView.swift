import SwiftUI

struct NotchView: View {
    @ObservedObject var vm: NotchViewModel
    @ObservedObject var media: MediaManager
    @ObservedObject var battery: BatteryManager
    @ObservedObject var calendar: CalendarManager
    @ObservedObject var weather: WeatherManager
    let shelf: ShelfManager
    @ObservedObject var calls: CallManager
    @ObservedObject var timer: TimerManager
    @ObservedObject var downloads: DownloadManager
    @AppStorage(SettingsKey.pageButtons) private var pageButtonsValue = PageButtonKind.defaultValue
    @AppStorage(SettingsKey.shelfEnabled) private var shelfEnabled = true
    @AppStorage(SettingsKey.clipboardEnabled) private var clipboardEnabled = false
    @AppStorage(SettingsKey.transparentWhenClosed) private var transparentWhenClosed = false
    @AppStorage(SettingsKey.islandColor) private var islandColorHex = IslandColor.defaultHex
    @AppStorage(SettingsKey.islandColorFollowsArtwork) private var colorFollowsArtwork = false

    /// Couleur choisie, ou celle de la pochette si l'option est activée et qu'un morceau joue.
    private var islandColor: Color {
        if colorFollowsArtwork, let accent = media.accentColor { return Color(nsColor: accent) }
        return IslandColor.color(hex: islandColorHex)
    }

    private let spring = Animation.spring(response: 0.42, dampingFraction: 0.78)
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// Le contenu de l'île ouverte sort de sous l'encoche : il part un peu remonté, réduit et
    /// flou, et arrive juste après la forme. À la fermeture, il s'efface vite, avant elle.
    /// Une activité qui arrive (HUD, alerte, AirPods…) sort de l'encoche : l'île s'élargit avec
    /// un léger rebond, puis le contenu apparaît en se mettant au point. Elle repart vite.
    private var activitySpring: Animation {
        reduceMotion ? .easeInOut(duration: 0.2) : .spring(response: 0.4, dampingFraction: 0.72)
    }

    private var activityTransition: AnyTransition {
        guard !reduceMotion else { return .opacity }
        return .asymmetric(
            insertion: .modifier(active: EmergeFromNotch(progress: 0, scaleFrom: 0.7, anchor: .center),
                                 identity: EmergeFromNotch(progress: 1, scaleFrom: 0.7, anchor: .center))
                .animation(.spring(response: 0.35, dampingFraction: 0.8).delay(0.05)),
            removal: .opacity.animation(.easeIn(duration: 0.1))
        )
    }

    /// Changer de page dans l'île ouverte (musique, calendrier, étagère…) : l'ancienne s'efface
    /// pendant que la nouvelle se met au point, sans déplacer l'île.
    private var pageTransition: AnyTransition {
        guard !reduceMotion else { return .opacity }
        return .asymmetric(
            insertion: .modifier(active: EmergeFromNotch(progress: 0, scaleFrom: 0.96, offset: 0),
                                 identity: EmergeFromNotch(progress: 1, scaleFrom: 0.96, offset: 0))
                .animation(.spring(response: 0.35, dampingFraction: 0.85).delay(0.04)),
            removal: .opacity.animation(.easeIn(duration: 0.08))
        )
    }

    private var openContentTransition: AnyTransition {
        guard !reduceMotion else { return .opacity }
        return .asymmetric(
            insertion: .modifier(active: EmergeFromNotch(progress: 0), identity: EmergeFromNotch(progress: 1))
                .animation(.spring(response: 0.4, dampingFraction: 0.82).delay(0.06)),
            removal: .opacity.animation(.easeIn(duration: 0.1))
        )
    }

    /// Le contenu fermé (musique, activité) revient en fondu une fois que l'île s'est presque
    /// refermée, au lieu de se superposer au contenu ouvert qui part ; il s'efface vite à l'ouverture.
    private var closedContentTransition: AnyTransition {
        guard !reduceMotion else { return .opacity }
        return .asymmetric(
            insertion: .opacity.animation(.easeOut(duration: 0.18).delay(0.12)),
            removal: .opacity.animation(.easeIn(duration: 0.06))
        )
    }

    var body: some View {
        let size = vm.currentSize
        let shape = NotchShape(topRadius: vm.topRadius, bottomRadius: vm.bottomRadius)

        VStack(spacing: 0) {
            ZStack(alignment: .top) {
                if vm.state == .open {
                    openContent
                        .scaledLayout(in: size, scale: vm.openContentScale, top: vm.openContentTop)
                        .transition(openContentTransition)
                } else {
                    closedContent
                        .transition(closedContentTransition)
                }
            }
            .frame(width: size.width, height: size.height, alignment: .top)
            .background {
                // Fermée, l'île reste noire pour se confondre avec l'encoche, sauf si l'utilisateur
                // préfère un fond transparent : l'encoche physique reste noire de toute façon.
                if vm.state == .open {
                    IslandBackground(media: media, color: islandColor, shape: shape,
                                     blackTop: vm.geometry.notchSize.height / max(size.height, 1))
                } else {
                    transparentWhenClosed ? Color.clear : Color.black
                }
            }
            .clipShape(shape)
            .overlay {
                if vm.showsResizeHint {
                    ResizeGrip(topRadius: vm.topRadius, bottomRadius: vm.bottomRadius)
                        .transition(.opacity.combined(with: .scale(scale: 0.85, anchor: .bottomTrailing)))
                }
            }
            .animation(.easeOut(duration: 0.18), value: vm.showsResizeHint)
            .overlay {
                // Le contour reste toujours là et suit la forme : retiré avec une transition, il
                // resterait figé à la taille ouverte pendant que l'île se referme.
                let isOpen = vm.state == .open
                IslandBorder(shape: shape, color: islandColor, notchHeight: vm.geometry.notchSize.height,
                             isActive: isOpen)
                    .padding(-IslandBorder<NotchShape>.margin)
                    // Pas d'`.animation` propre ici : elle s'appliquerait aussi à la taille, et le
                    // contour se détacherait de l'île pendant l'ouverture et la fermeture.
                    .opacity(isOpen ? 1 : 0)
            }
            .shadow(color: .black.opacity(vm.state == .open ? 0.45 : 0), radius: 14, y: 4)

            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .foregroundStyle(.white)
        .animation(spring, value: media.track)
        .animation(activitySpring, value: vm.displayed?.id)
        .animation(spring, value: vm.geometry)
        .animation(spring, value: vm.showsVolumeControl)
        .animation(spring, value: vm.showsCalendarPage)
        .animation(spring, value: vm.showsShelf)
        .animation(spring, value: vm.showsTimer)
        .animation(spring, value: vm.showsClipboard)
        .animation(spring, value: vm.showsWhatsNew)
        .animation(spring, value: timer.isActive)
        .animation(spring, value: downloads.current != nil)
    }

    // MARK: - Fermée : "live activity" de chaque côté de l'encoche

    @ViewBuilder
    private var closedContent: some View {
        if let activity = vm.displayed {
            VStack(spacing: 0) {
                activity.closedView
                    .padding(.horizontal, vm.closedTopRadius + 10)
                    .scaledLayout(in: CGSize(width: vm.closedSize.width, height: vm.closedRowHeight),
                                  scale: vm.closedContentScale, alignment: .center)
                if let footer = activity.closedFooter {
                    footer.frame(height: vm.closedFooterHeight)
                }
            }
            .id(activity.id)
            .transition(activityTransition)
        } else {
            Color.clear
        }
    }

    // MARK: - Ouverte

    private var openContent: some View {
        Group {
            if openPageID == "call" {
                CallOpenView(calls: calls, horizontalPadding: 18 + vm.openTopRadius,
                             topPadding: vm.geometry.notchSize.height + 6)
            } else if vm.showsWhatsNew, let whatsNew = vm.whatsNew {
                WhatsNewOpenView(whatsNew: whatsNew, horizontalPadding: 18 + vm.openTopRadius,
                                 topPadding: vm.geometry.notchSize.height + 6) { vm.showsWhatsNew = false }
            } else if vm.showsShelf {
                ShelfOpenView(
                    shelf: shelf,
                    horizontalPadding: 18 + vm.openTopRadius,
                    topPadding: vm.geometry.notchSize.height + 6
                )
            } else if vm.showsTimer {
                TimerOpenView(timer: timer, horizontalPadding: 18 + vm.openTopRadius,
                              topPadding: vm.geometry.notchSize.height + 6)
            } else if vm.showsClipboard {
                ClipboardOpenView(clipboard: vm.clipboard, horizontalPadding: 18 + vm.openTopRadius,
                                  topPadding: vm.geometry.notchSize.height + 6)
            } else if vm.showsCalendarPage {
                CalendarOpenView(
                    events: calendar.events,
                    horizontalPadding: 18 + vm.openTopRadius,
                    // Colonne laissée libre à droite pour les boutons des autres pages.
                    trailingInset: extraPageButtons.isEmpty ? 0 : 70,
                    topPadding: vm.geometry.notchSize.height + 4,
                    eventsOn: { calendar.events(on: $0) },
                    onJoin: { calendar.join($0) },
                    onOpen: { calendar.openCalendarApp() }
                )
            } else if media.track == nil {
                idleOpenContent
            } else {
                MusicOpenView(vm: vm, media: media)
            }
        }
        // Boutons de page descendus sous l'encoche : le contenu leur laisse la place.
        .padding(.top, vm.pageButtonsFitBesideNotch ? 0 : 30)
        .id(openPageID)
        .transition(pageTransition)
        // Le calendrier, l'étagère et le minuteur prennent toute la place : la météo passe à gauche de l'encoche.
        .overlay(alignment: .topLeading) {
            if let report = weather.report, openPageID != "music", openPageID != "idle", openPageID != "call" {
                weatherButton(report)
                    .frame(height: vm.geometry.notchSize.height)
                    .padding(.leading, vm.openTopRadius + 14)
            }
        }
        // Changer de page, à droite de l'encoche : les deux boutons choisis dans les réglages.
        // À gauche, la pochette occupe le coin.
        .overlay(alignment: .topTrailing) {
            VStack(alignment: .trailing, spacing: 4) {
                HStack(spacing: 4) {
                    ForEach(pageButtons) { pageButton($0) }
                }
                if !extraPageButtons.isEmpty {
                    HStack(spacing: 4) {
                        ForEach(extraPageButtons) { pageButton($0) }
                    }
                    .transition(.opacity)
                }
            }
            .padding(.top, vm.pageButtonsFitBesideNotch ? 4 : vm.geometry.notchSize.height + 2)
            .padding(.trailing, vm.openTopRadius + 8)
        }
        // Une activité brève s'affiche juste sous l'encoche : à côté, la place manque.
        .overlay(alignment: .topTrailing) {
            if let brief = vm.transientQueue.first {
                brief.closedView
                    .frame(width: 98, height: 28)
                    .padding(.horizontal, 6)
                    .background(RoundedRectangle(cornerRadius: 9).fill(Color.black.opacity(0.85)))
                    .padding(.top, vm.geometry.notchSize.height + 2)
                    // La forme de l'île retire `openTopRadius` de chaque côté.
                    .padding(.trailing, vm.openTopRadius + 6)
            }
        }
    }

    /// La page affichée, dans le même ordre que `openContent` : en changer joue `pageTransition`.
    private var openPageID: String {
        let otherPage = vm.showsShelf || vm.showsCalendar || vm.showsTimer || vm.showsClipboard || vm.showsWhatsNew
        if calls.incoming != nil || (calls.callStart != nil && !otherPage) { return "call" }
        if vm.showsWhatsNew, vm.whatsNew != nil { return "whatsNew" }
        if vm.showsShelf { return "shelf" }
        if vm.showsTimer { return "timer" }
        if vm.showsClipboard { return "clipboard" }
        if vm.showsCalendarPage { return "calendar" }
        return media.track == nil ? "idle" : "music"
    }

    private struct PageButton: Identifiable {
        let id: String
        let symbol: String
        let label: LocalizedStringKey
        var isActive = false
        let action: () -> Void
    }

    /// Boutons pour changer de page : les deux choisis dans les réglages, sur toutes les pages.
    private var pageButtons: [PageButton] {
        PageButtonKind.chosen(in: pageButtonsValue).compactMap(pageButton(for:))
    }

    /// Dans le calendrier, la place ne manque pas : les pages non choisies s'affichent
    /// sous les deux boutons habituels.
    private var extraPageButtons: [PageButton] {
        guard openPageID == "calendar" else { return [] }
        let chosen = PageButtonKind.chosen(in: pageButtonsValue)
        return PageButtonKind.allCases.filter { !chosen.contains($0) }.compactMap(pageButton(for:))
    }

    /// Bouton d'une page, ou `nil` quand la page n'a rien à montrer.
    private func pageButton(for kind: PageButtonKind) -> PageButton? {
        switch kind {
        case .calendar:
            // Toujours affiché, même sans musique ni événement : la page dit alors qu'il n'y a rien.
            // Avec de la musique, le bouton ramène au lecteur ; sinon, il s'allume comme les autres.
            let backToMusic = vm.showsCalendar && media.track != nil
            let isShown = openPageID == "calendar"
            return PageButton(id: "calendar", symbol: backToMusic ? "music.note" : "calendar",
                              label: backToMusic ? "Afficher la musique"
                                  : isShown ? "Fermer le calendrier" : "Afficher le calendrier",
                              isActive: isShown && !backToMusic) {
                vm.closePages()
                vm.showsCalendar = !isShown
            }
        case .timer:
            return PageButton(id: "timer", symbol: "timer",
                              label: vm.showsTimer ? "Fermer le minuteur" : "Afficher le minuteur",
                              isActive: vm.showsTimer) {
                let wasShown = vm.showsTimer
                vm.closePages()
                vm.showsTimer = !wasShown
            }
        case .shelf:
            guard shelfEnabled else { return nil }
            return PageButton(id: "shelf", symbol: "tray.full.fill",
                              label: vm.showsShelf ? "Fermer l'étagère" : "Afficher l'étagère",
                              isActive: vm.showsShelf) {
                let wasShown = vm.showsShelf
                vm.closePages()
                vm.showsShelf = !wasShown
            }
        case .clipboard:
            // Sans suivi du presse-papiers, la page resterait vide.
            guard clipboardEnabled else { return nil }
            return PageButton(id: "clipboard", symbol: "doc.on.clipboard",
                              label: vm.showsClipboard ? "Fermer le presse-papiers" : "Afficher le presse-papiers",
                              isActive: vm.showsClipboard) {
                let wasShown = vm.showsClipboard
                vm.closePages()
                vm.showsClipboard = !wasShown
            }
        }
    }

    private func pageButton(_ button: PageButton) -> some View {
        Button(action: button.action) {
            Image(systemName: button.symbol)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(button.isActive ? NotchletStyle.accent : Color.white)
                .frame(width: 30, height: 26)
                .islandButtonBackground(RoundedRectangle(cornerRadius: 8))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(button.label)
    }

    /// Le badge météo ouvre l'app Météo.
    private func weatherButton(_ report: WeatherReport) -> some View {
        Button { weather.openWeatherApp() } label: {
            WeatherBadge(report: report).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Ouvrir Météo")
    }

    /// Sans musique : l'heure, la date et le prochain événement à gauche ; la batterie et la météo
    /// du jour à droite.
    private var idleOpenContent: some View {
        VStack(spacing: 6) {
            Spacer(minLength: vm.geometry.notchSize.height)
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    ClockView()
                    Text(Date.now, format: .dateTime.weekday(.wide).day().month(.wide))
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.white.opacity(0.7))
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 10) {
                    BatteryView(battery: battery)
                        .padding(.top, 12)
                    if let report = weather.report {
                        weatherButton(report)
                        WeatherDetails(report: report)
                    } else {
                        Text("Lance Spotify ou Musique")
                            .font(.system(size: 11))
                            .foregroundStyle(.white.opacity(0.5))
                            .lineLimit(1)
                    }
                }
            }
            // Sur toute la largeur : le titre a la place de s'afficher.
            NextEventRow(calendar: calendar)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 8)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 18 + vm.openTopRadius)
        .padding(.bottom, 14)
    }
}

// MARK: - Composants

/// Accueil : le prochain événement de la journée, avec « Rejoindre » s'il a une visio.
/// Rien quand aucun événement n'est prévu, ou sans permission Calendrier.
private struct NextEventRow: View {
    @ObservedObject var calendar: CalendarManager

    var body: some View {
        // Le temps restant se met à jour chaque minute, sans autre minuteur.
        TimelineView(.everyMinute) { context in
            if let event = calendar.nextTimedEvent(after: context.date) {
                HStack(spacing: 8) {
                    Button { calendar.openCalendarApp() } label: {
                        HStack(spacing: 7) {
                            Image(systemName: "calendar")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.6))
                            Capsule()
                                .fill(Color(cgColor: event.color))
                                .frame(width: 4, height: 16)
                            Text(verbatim: event.title)
                                .font(.system(size: 12, weight: .semibold))
                                .lineLimit(1)
                            // Dans l'heure : le temps restant ; plus tard : le jour et l'heure.
                            Text(event.start.timeIntervalSince(context.date) < 3600
                                 ? event.countdown(from: context.date)
                                 : CalendarOpenView.timeLabel(for: event, now: context.date))
                                .font(.system(size: 12))
                                .monospacedDigit()
                                .foregroundStyle(.white.opacity(0.6))
                                .fixedSize()
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help("Ouvrir Calendrier")
                    if event.joinLink != nil {
                        Button("Rejoindre") { calendar.join(event) }
                            .buttonStyle(.plain)
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.black)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(Capsule().fill(NotchletStyle.accent))
                    }
                }
            }
        }
    }
}

/// Accueil : minimum et maximum du jour, et risque de pluie quand il est notable.
private struct WeatherDetails: View {
    let report: WeatherReport

    var body: some View {
        HStack(spacing: 8) {
            if let chance = report.rainChance, chance >= 20 {
                Label("\(chance) %", systemImage: "drop.fill")
                    .labelStyle(.titleAndIcon)
                    .foregroundStyle(Color(red: 0.45, green: 0.72, blue: 1))
                    .help("Risque de pluie aujourd'hui")
            }
            if let range = report.rangeText {
                Text(verbatim: range)
                    .foregroundStyle(.white.opacity(0.6))
                    .help("Minimum et maximum aujourd'hui")
            }
        }
        .font(.system(size: 11, weight: .medium))
        .monospacedDigit()
    }
}

struct WeatherBadge: View {
    let report: WeatherReport

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: report.symbol)
                .symbolRenderingMode(.multicolor)
                .font(.system(size: 14))
            Text(report.temperatureText)
                .font(.system(size: 13, weight: .semibold))
                .monospacedDigit()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(report.label), \(report.temperatureText)")
    }
}

struct ControlButton: View {
    let symbol: String
    var size: CGFloat = 14
    var isActive = false
    /// Symbole d'appareil : dessiné en relief, comme à la connexion Bluetooth.
    var isDevice = false
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Group {
                if isDevice {
                    DeviceIcon(name: symbol, tint: isActive ? NotchletStyle.accent : nil)
                } else {
                    Image(systemName: symbol)
                        .font(.system(size: size, weight: .semibold))
                        .foregroundStyle(isActive ? NotchletStyle.accent : Color.white)
                }
            }
                .frame(width: 44, height: 40)
                .islandButtonBackground(RoundedRectangle(cornerRadius: 12), opacity: 0.12, isVisible: hovering || isActive)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
    }
}

struct ClockView: View {
    var body: some View {
        TimelineView(.everyMinute) { context in
            Text(context.date, format: .dateTime.hour().minute())
                .font(.system(size: 34, weight: .semibold, design: .rounded))
                .monospacedDigit()
        }
    }
}

struct BatteryView: View {
    @ObservedObject var battery: BatteryManager
    @AppStorage(SettingsKey.batteryHidesPercentage) private var hidesPercentage = false

    var body: some View {
        if let level = battery.level {
            BatteryIcon(level: level, isCharging: battery.isCharging, showsPercentage: !hidesPercentage, height: 15)
        }
    }
}

/// Batterie dessinée comme dans la barre d'état d'iOS 26 : un bloc arrondi qui se remplit, le
/// pourcentage au centre et une petite borne à droite. Couleur selon le niveau, voir `fill`.
struct BatteryIcon: View {
    let level: Int
    var isCharging = false
    var showsPercentage = true
    var height: CGFloat = 13

    static let green = Color(red: 0.20, green: 0.84, blue: 0.40)
    static let red = Color(red: 1.0, green: 0.27, blue: 0.23)

    private var fraction: CGFloat { CGFloat(min(max(level, 0), 100)) / 100 }

    static let orange = Color(red: 1.0, green: 0.62, blue: 0.04)

    /// Verte en charge, rouge à 20 % et moins, orange jusqu'à 30 %, blanche au-delà.
    private var fill: Color {
        if isCharging { return Self.green }
        if level <= 20 { return Self.red }
        return level <= 30 ? Self.orange : .white
    }

    var body: some View {
        let width = height * 2.05
        let shape = RoundedRectangle(cornerRadius: height * 0.34, style: .continuous)
        HStack(spacing: height * 0.1) {
            ZStack(alignment: .leading) {
                shape.fill(Color.white.opacity(0.35))
                Rectangle().fill(fill).frame(width: width * fraction)
                if showsPercentage {
                    // Le chiffre est découpé dans la pile, comme sur iPhone : il laisse voir le fond
                    // noir de l'île, d'une seule couleur quel que soit le niveau.
                    label
                        .frame(width: width, height: height)
                        .blendMode(.destinationOut)
                }
            }
            .frame(width: width, height: height)
            .clipShape(shape)
            .compositingGroup()
            RoundedRectangle(cornerRadius: height * 0.1, style: .continuous)
                .fill(Color.white.opacity(0.32))
                .frame(width: height * 0.13, height: height * 0.36)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(isCharging ? Text("Batterie \(level) %, en charge") : Text("Batterie \(level) %"))
    }

    private var label: some View {
        HStack(spacing: height * 0.06) {
            Text("\(level)")
            if isCharging {
                Image(systemName: "bolt.fill").font(.system(size: height * 0.56, weight: .bold))
            }
        }
        .font(.system(size: height * 0.74, weight: .bold, design: .rounded))
        .monospacedDigit()
        .fixedSize()
    }
}

extension View {
    /// Dessine la vue dans `size / scale`, puis la met à l'échelle pour occuper exactement `size` :
    /// tout le contenu suit la taille de l'île au lieu d'être coupé.
    /// `top` : marge laissée au-dessus du contenu réduit, qui occupe alors le reste de la hauteur.
    func scaledLayout(in size: CGSize, scale: CGFloat, top: CGFloat = 0, alignment: Alignment = .top) -> some View {
        frame(width: size.width / scale, height: (size.height - top) / scale, alignment: alignment)
            .scaleEffect(scale, anchor: .top)
            .offset(y: top)
            .frame(width: size.width, height: size.height, alignment: .top)
    }
}

/// État intermédiaire du contenu qui sort de l'encoche : à 0, il est caché sous elle.
private struct EmergeFromNotch: ViewModifier {
    let progress: CGFloat
    var scaleFrom: CGFloat = 0.86
    var offset: CGFloat = -10
    var anchor: UnitPoint = .top

    func body(content: Content) -> some View {
        content
            .scaleEffect(scaleFrom + (1 - scaleFrom) * progress, anchor: anchor)
            .offset(y: offset * (1 - progress))
            .blur(radius: 6 * (1 - progress))
            .opacity(progress)
    }
}
