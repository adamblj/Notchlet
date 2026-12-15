import SwiftUI

/// Activité brève : une couleur vient d'être prise à la pipette et copiée.
struct ColorPickedActivity: Activity {
    let color: NSColor

    var id: String { "color.\(hex)" }
    var hex: String { Self.hex(of: color) }
    var closedWing: CGFloat { 50 }
    var closedView: AnyView {
        AnyView(HStack {
            Circle()
                .fill(Color(nsColor: color))
                .overlay(Circle().stroke(Color.white.opacity(0.4), lineWidth: 1))
                .frame(width: 16, height: 16)
            Spacer()
            Image(systemName: "doc.on.doc.fill")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(NotchletStyle.accent)
        })
    }
    var closedFooter: AnyView? {
        AnyView(Text("\(hex) copié")
            .font(.system(size: 11, weight: .medium).monospaced())
            .foregroundStyle(.white.opacity(0.7)))
    }

    /// Code hexadécimal sRGB, comme dans les outils de design : « #FFB000 ».
    static func hex(of color: NSColor) -> String {
        guard let rgb = color.usingColorSpace(.sRGB) else { return "#000000" }
        let parts = [rgb.redComponent, rgb.greenComponent, rgb.blueComponent]
            .map { Int(($0 * 255).rounded().clamped(to: 0...255)) }
        return String(format: "#%02X%02X%02X", parts[0], parts[1], parts[2])
    }
}

private extension Comparable {
    func clamped(to range: ClosedRange<Self>) -> Self { min(max(self, range.lowerBound), range.upperBound) }
}
