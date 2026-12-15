namespace Notchlet.Core;

/// Couleur dominante de la pochette, assez vive pour rester lisible sur fond noir
/// (égaliseur, barre de progression). Même règle que sur Mac.
public static class ArtworkAccent
{
    /// Moyenne des pixels opaques, ravivée : saturation × 1,4 et luminosité d'au moins 0,7,
    /// à teinte égale. `bgra` : 4 octets par pixel, l'alpha en dernier. Null sans pixel opaque.
    public static (byte R, byte G, byte B)? FromPixels(byte[] bgra)
    {
        long r = 0, g = 0, b = 0, count = 0;
        for (var i = 0; i + 3 < bgra.Length; i += 4)
        {
            if (bgra[i + 3] < 128) continue;
            b += bgra[i];
            g += bgra[i + 1];
            r += bgra[i + 2];
            count++;
        }
        if (count == 0) return null;

        double red = r / (255.0 * count), green = g / (255.0 * count), blue = b / (255.0 * count);
        var max = Math.Max(red, Math.Max(green, blue));
        var min = Math.Min(red, Math.Min(green, blue));
        var saturation = max == 0 ? 0 : (max - min) / max;
        var newSaturation = Math.Min(saturation * 1.4, 1);
        var newBrightness = Math.Max(max, 0.7);

        // En TSL (HSV), chaque composante vaut luminosité × (1 − saturation × t), où t ne dépend
        // que de la teinte : on garde t et on change la saturation et la luminosité.
        byte Channel(double c)
        {
            var t = max == min ? 0 : (max - c) / (max - min);
            return (byte)Math.Round(255 * newBrightness * (1 - newSaturation * t));
        }
        return (Channel(red), Channel(green), Channel(blue));
    }
}
