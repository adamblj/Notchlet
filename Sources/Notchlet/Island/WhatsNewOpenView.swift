import SwiftUI

/// Île ouverte une fois après une mise à jour : les points forts de la nouvelle version.
struct WhatsNewOpenView: View {
    let whatsNew: WhatsNew
    let horizontalPadding: CGFloat
    let topPadding: CGFloat
    let onClose: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                Image(systemName: "sparkles")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(NotchletStyle.accent)
                Text("Nouveautés de la \(whatsNew.version)")
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                Spacer()
                Button(action: onClose) {
                    Image(systemName: "xmark")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.white.opacity(0.6))
                        .frame(width: 20, height: 20)
                        .background(Circle().fill(Color.white.opacity(0.1)))
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Fermer les nouveautés")
            }
            ForEach(whatsNew.titles, id: \.self) { title in
                HStack(spacing: 7) {
                    Circle().fill(NotchletStyle.accent).frame(width: 4, height: 4)
                    Text(verbatim: title)
                        .font(.system(size: 12))
                        .foregroundStyle(Color(white: 0.85))
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
            Button { NSWorkspace.shared.open(whatsNew.page) } label: {
                Text("Tout lire sur GitHub")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(NotchletStyle.accent)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, horizontalPadding)
        .padding(.top, topPadding)
        .padding(.bottom, 12)
    }
}
