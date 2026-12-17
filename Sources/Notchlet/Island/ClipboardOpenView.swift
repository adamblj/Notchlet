import SwiftUI

/// Île ouverte : les derniers textes copiés. Un clic en recopie un, qui reste à sa place.
struct ClipboardOpenView: View {
    @ObservedObject var clipboard: ClipboardManager
    let horizontalPadding: CGFloat
    let topPadding: CGFloat
    @State private var copied: String?
    @State private var copyID = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            if clipboard.visible.isEmpty {
                VStack(spacing: 6) {
                    Image(systemName: "doc.on.clipboard")
                        .font(.system(size: 22))
                        .foregroundStyle(.white.opacity(0.5))
                    Text("Copie du texte : il apparaîtra ici")
                        .font(.system(size: 12))
                        .foregroundStyle(.white.opacity(0.6))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                VStack(spacing: 3) {
                    ForEach(clipboard.visible, id: \.self) { text in
                        let isPinned = clipboard.pinned.contains(text)
                        ClipboardRow(text: text, isCopied: copied == text, isPinned: isPinned,
                                     canPin: clipboard.canPin) {
                            copy(text)
                        } onTogglePin: {
                            isPinned ? clipboard.unpin(text) : clipboard.pin(text)
                        } onRemove: {
                            clipboard.remove(text)
                        }
                        // Un texte copié ailleurs arrive par le haut et pousse les autres.
                        .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
                    }
                    Spacer(minLength: 0)
                }
                .animation(reduceMotion ? .easeInOut(duration: 0.2) : .spring(response: 0.35, dampingFraction: 0.8),
                           value: clipboard.visible)
            }
        }
        .padding(.horizontal, horizontalPadding)
        .padding(.top, topPadding)
        .padding(.bottom, 12)
    }

    /// La ligne copiée s'allume puis s'éteint ; un nouveau clic relance la confirmation.
    private func copy(_ text: String) {
        clipboard.copy(text)
        copyID += 1
        let id = copyID
        withAnimation(.spring(response: 0.25, dampingFraction: 0.6)) { copied = text }
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 1_200_000_000)
            guard id == copyID else { return }
            withAnimation(.easeOut(duration: 0.3)) { copied = nil }
        }
    }
}

private struct ClipboardRow: View {
    let text: String
    let isCopied: Bool
    let isPinned: Bool
    let canPin: Bool
    let onCopy: () -> Void
    let onTogglePin: () -> Void
    let onRemove: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: onCopy) {
            HStack(spacing: 8) {
                if isPinned {
                    Image(systemName: "pin.fill")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(NotchletStyle.accent)
                        .accessibilityLabel("Épinglé")
                }
                // Les retours à la ligne deviennent des espaces : une ligne par élément.
                Text(text.split(whereSeparator: \.isNewline).joined(separator: " "))
                    .font(.system(size: 12))
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: 4)
                if isCopied {
                    Label("Copié", systemImage: "checkmark")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(NotchletStyle.accent)
                        .transition(.scale(scale: 0.5).combined(with: .opacity))
                } else {
                    Image(systemName: "doc.on.doc")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white.opacity(hovering ? 0.8 : 0.35))
                        .transition(.opacity)
                }
            }
            .padding(.horizontal, 10)
            .frame(height: 22)
            .background(
                RoundedRectangle(cornerRadius: 7)
                    .fill(isCopied ? NotchletStyle.accent.opacity(0.22) : Color.white.opacity(hovering ? 0.12 : 0.05))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 7)
                    .strokeBorder(NotchletStyle.accent.opacity(isCopied ? 0.6 : 0), lineWidth: 1)
            )
            // Petite pression au clic, sans déplacer la ligne.
            .scaleEffect(isCopied ? 1.02 : 1)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help("Copier")
        .contextMenu {
            Button("Copier", action: onCopy)
            if isPinned {
                Button("Désépingler", action: onTogglePin)
            } else {
                Button("Épingler", action: onTogglePin)
                    .disabled(!canPin)
                Button("Retirer de la liste", action: onRemove)
            }
        }
    }
}
