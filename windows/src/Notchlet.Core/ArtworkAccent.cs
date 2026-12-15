namespace Notchlet.Core;

/// Couleur la plus présente de la pochette (ou du logo affiché), assez vive pour rester
/// lisible sur fond noir : égaliseur et dégradé de l'île ouverte.
public static class ArtworkAccent
{
    // Sous ce niveau un pixel est presque noir, au-dessus de l'autre presque blanc (0 à 255) :
    // les fonds noirs ou blancs ne comptent pas, sinon presque toutes les pochettes seraient grises.
    const int DarkLimit = 30;
    const int LightLimit = 225;

    /// Les pixels opaques sont rangés par couleur proche (8 niveaux par composante) ; la couleur
    /// la plus présente est la moyenne du groupe le plus nombreux, ravivée : saturation × 1,4 et
    /// luminosité d'au moins 0,7, à teinte égale. `bgra` : 4 octets par pixel, l'alpha en dernier.
    /// Null s'il n'y a que de la transparence, du noir ou du blanc.
    public static (byte R, byte G, byte B)? FromPixels(byte[] bgra)
    {
        var counts = new int[512];
        var sums = new long[512 * 3];
        for (var i = 0; i + 3 < bgra.Length; i += 4)
        {
            if (bgra[i + 3] < 128) continue;
            int b = bgra[i], g = bgra[i + 1], r = bgra[i + 2];
            if (Math.Max(r, Math.Max(g, b)) < DarkLimit || Math.Min(r, Math.Min(g, b)) > LightLimit) continue;
            var key = (r >> 5) << 6 | (g >> 5) << 3 | (b >> 5);
            counts[key]++;
            sums[key * 3] += r;
            sums[key * 3 + 1] += g;
            sums[key * 3 + 2] += b;
        }
        var best = Array.IndexOf(counts, counts.Max());
        var count = counts[best];
        if (count == 0) return null;
        return Brighten(sums[best * 3] / (255.0 * count), sums[best * 3 + 1] / (255.0 * count), sums[best * 3 + 2] / (255.0 * count));
    }

    static (byte R, byte G, byte B) Brighten(double red, double green, double blue)
    {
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
