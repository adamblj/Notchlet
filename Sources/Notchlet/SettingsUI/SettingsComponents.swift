import SwiftUI

/// Couleur d'accent de l'app, ambre par défaut, au choix dans Réglages > Général.
enum NotchletStyle {
    static let defaultAccentHex = AccentPreset.amber.rawValue

    /// Lue à chaque affichage : une vue créée après un changement prend la nouvelle couleur.
    /// Une vue déjà à l'écran ne se redessine que si elle observe `SettingsKey.accentColor`.
    static var accent: Color {
        IslandColor.color(hex: UserDefaults.standard.string(forKey: SettingsKey.accentColor) ?? defaultAccentHex)
    }
}

/// Couleurs d'accent proposées en tuiles ; `custom` désigne une couleur prise au nuancier.
enum AccentPreset: String, CaseIterable, Identifiable {
    case amber = "#FAA633", blue = "#0A84FF", green = "#30D158", pink = "#FF375F", purple = "#BF5AF2", custom = ""

    var id: String { rawValue }

    var label: String {
        switch self {
        case .amber: return String(localized: "Ambre")
        case .blue: return String(localized: "Bleu")
        case .green: return String(localized: "Vert")
        case .pink: return String(localized: "Rose")
        case .purple: return String(localized: "Violet")
        case .custom: return String(localized: "Autre")
        }
    }

    /// Le préréglage d'une couleur enregistrée, ou `custom` si elle n'en est pas un.
    static func matching(_ hex: String) -> AccentPreset {
        allCases.first { $0 != .custom && $0.rawValue == hex } ?? .custom
    }
}

/// Icône colorée d'une rubrique : un symbole blanc sur un carré arrondi.
struct SettingsIcon: View {
    let symbol: String
    let colors: [Color]
    var size: CGFloat = 24

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.52, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(
                RoundedRectangle(cornerRadius: size * 0.28)
                    .fill(LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom))
            )
    }
}

/// Carte qui regroupe des lignes de réglages.
struct SettingsCard<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: 0) { content }
            .background(RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(0.05)))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.white.opacity(0.07)))
    }
}

// `LocalizedStringKey` : un texte écrit tel quel à l'appel est traduit selon la langue du Mac.
struct SettingsSectionTitle: View {
    let title: LocalizedStringKey

    var body: some View {
        Text(title)
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(.white.opacity(0.55))
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, 4)
            .padding(.top, 8)
    }
}

struct SettingsDivider: View {
    var body: some View {
        Rectangle().fill(Color.white.opacity(0.07)).frame(height: 1)
    }
}

extension Binding where Value == Bool {
    /// Interrupteur d'une fonction soumise à une autorisation de macOS : il n'apparaît activé que si
    /// l'accès est accordé, et l'activer lance la demande. Sinon, un choix gardé d'une ancienne
    /// installation afficherait « activé » alors que rien ne marche.
    static func requiringAccess(_ enabled: Binding<Bool>, granted: Bool,
                                request: @escaping @MainActor () -> Void = {}) -> Binding<Bool> {
        Binding(get: { enabled.wrappedValue && granted },
                set: { isOn in
                    enabled.wrappedValue = isOn
                    // SwiftUI modifie un interrupteur depuis le thread principal.
                    if isOn && !granted { MainActor.assumeIsolated { request() } }
                })
    }
}

struct SettingsToggleRow: View {
    let title: Text
    @Binding var isOn: Bool
    @AppStorage(SettingsKey.accentColor) private var accentHex = NotchletStyle.defaultAccentHex

    init(title: LocalizedStringKey, isOn: Binding<Bool>) {
        self.title = Text(title)
        _isOn = isOn
    }

    /// Texte affiché tel quel, sans traduction (le nom d'un calendrier, par exemple).
    init(verbatim: String, isOn: Binding<Bool>) {
        self.title = Text(verbatim: verbatim)
        _isOn = isOn
    }

    var body: some View {
        HStack {
            title
            Spacer()
            Toggle(isOn: $isOn) { title }
                .labelsHidden()
                .toggleStyle(.switch)
                .tint(IslandColor.color(hex: accentHex))
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 44)
    }
}

/// Curseur avec sa valeur affichée dans une pastille.
struct SettingsSliderRow: View {
    let title: LocalizedStringKey
    @Binding var value: Double
    let range: ClosedRange<Double>
    let step: Double
    let format: (Double) -> String
    @AppStorage(SettingsKey.accentColor) private var accentHex = NotchletStyle.defaultAccentHex

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                Text(title)
                Spacer()
                Text(format(value))
                    .font(.system(size: 12, weight: .medium, design: .monospaced))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(Color.white.opacity(0.08)))
            }
            slider
                .tint(IslandColor.color(hex: accentHex))
                .labelsHidden()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    /// Avec un pas, macOS dessine une graduation par valeur : au-delà de 20 valeurs, elles
    /// deviennent illisibles. Le curseur glisse alors librement, et la valeur est arrondie au pas.
    @ViewBuilder private var slider: some View {
        if (range.upperBound - range.lowerBound) / step > 20 {
            Slider(value: Binding(get: { value },
                                  set: { value = ($0 / step).rounded() * step }),
                   in: range)
        } else {
            Slider(value: $value, in: range, step: step)
        }
    }
}

/// Choix illustré : une tuile par option, entourée quand elle est sélectionnée.
struct SettingsTilePicker<Option: Identifiable & Hashable, Preview: View>: View {
    let options: [Option]
    @Binding var selection: Option
    let label: (Option) -> String
    @ViewBuilder let preview: (Option) -> Preview
    @AppStorage(SettingsKey.accentColor) private var accentHex = NotchletStyle.defaultAccentHex

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            ForEach(options) { option in
                let isSelected = option == selection
                Button {
                    selection = option
                } label: {
                    VStack(spacing: 6) {
                        preview(option)
                            .frame(maxWidth: .infinity)
                            .frame(height: 44)
                            .background(RoundedRectangle(cornerRadius: 9).fill(Color.black.opacity(0.55)))
                            .overlay(
                                RoundedRectangle(cornerRadius: 9)
                                    .stroke(isSelected ? IslandColor.color(hex: accentHex) : Color.white.opacity(0.1),
                                            lineWidth: isSelected ? 2 : 1)
                            )
                        Text(label(option))
                            .font(.system(size: 12, weight: isSelected ? .semibold : .regular))
                            .foregroundStyle(isSelected ? Color.white : Color.white.opacity(0.6))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }
}

/// Aperçu d'une barre dans une tuile.
struct BarPreview: View {
    let colors: [Color]
    var glow = false

    var body: some View {
        ZStack(alignment: .leading) {
            Capsule().fill(Color.white.opacity(0.18)).frame(width: 56)
            Capsule()
                .fill(LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing))
                .frame(width: 36)
                .shadow(color: glow ? .white : .clear, radius: 4)
        }
        .frame(height: 5)
    }
}
