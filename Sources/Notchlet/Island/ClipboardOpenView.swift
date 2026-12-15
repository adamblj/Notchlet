import SwiftUI

/// Île ouverte : les derniers textes copiés. Un clic en recopie un.
struct ClipboardOpenView: View {
    @ObservedObject var clipboard: ClipboardManager
    let horizontalPadding: CGFloat
    let topPadding: CGFloat
    @State private var copied: String?

    var body: some View {
        Group {
            if clipboard.items.isEmpty {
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
                    ForEach(clipboard.items, id: \.self) { text in
                        ClipboardRow(text: text, isCopied: copied == text) {
                            clipboard.copy(text)
                            copied = text
                        } onRemove: {
                            clipboard.remove(text)
                        }
                    }
                    Spacer(minLength: 0)
                }
            }
        }
        .padding(.horizontal, horizontalPadding)
        .padding(.top, topPadding)
        .padding(.bottom, 12)
    }
}

private struct ClipboardRow: View {
    let text: String
    let isCopied: Bool
    let onCopy: () -> Void
    let onRemove: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: onCopy) {
            HStack(spacing: 8) {
                // Les retours à la ligne deviennent des espaces : une ligne par élément.
                Text(text.split(whereSeparator: \.isNewline).joined(separator: " "))
                    .font(.system(size: 12))
                    .lineLimit(1)
                    .truncationMode(.tail)
                Spacer(minLength: 4)
                Image(systemName: isCopied ? "checkmark" : "doc.on.doc")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(isCopied ? NotchletStyle.accent : .white.opacity(hovering ? 0.8 : 0.35))
            }
            .padding(.horizontal, 10)
            .frame(height: 22)
            .background(RoundedRectangle(cornerRadius: 7).fill(Color.white.opacity(hovering ? 0.12 : 0.05)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .help("Copier")
        .contextMenu {
            Button("Copier", action: onCopy)
            Button("Retirer de la liste", action: onRemove)
        }
    }
}
