using System.Globalization;
using System.Text.Json.Serialization;

namespace Notchlet.Core;

/// Apparence de l'île ouverte, comme chez Sami. Fermée, elle reste un trait noir.
[JsonConverter(typeof(JsonStringEnumConverter))]
public enum IslandStyle
{
    /// Noir, teinté par la pochette selon le style de couleur de la musique.
    Black,
    /// Fond de la couleur choisie, fondue dans le noir en haut.
    Solid,
    /// Fond noir, bord lumineux de la couleur choisie.
    Neon,
    /// Fond noir, bord arc-en-ciel qui tourne autour de l'île.
    Rainbow,
    /// Verre : ce qu'il y a derrière l'île, flouté (voir GlassWindow), avec un voile sombre réglable.
    Glass,
}

/// Couleur enregistrée en texte "#RRGGBB", comme chez Sami.
public static class HexColor
{
    /// Ambre, la couleur d'accent par défaut de Sami.
    public const string DefaultAccent = "#FAA633";
    /// Couleur par défaut des styles Couleur et Néon.
    public const string DefaultIsland = "#FF9F0A";

    /// Préréglages d'accent de Sami : Ambre, Bleu, Vert, Rose, Violet.
    public static readonly (string Name, string Hex)[] AccentPresets =
        [("Ambre", "#FAA633"), ("Bleu", "#0A84FF"), ("Vert", "#30D158"), ("Rose", "#FF375F"), ("Violet", "#BF5AF2")];

    /// Un texte illisible donne `fallback`.
    public static (byte R, byte G, byte B) Parse(string? hex, string fallback)
    {
        var digits = hex?.TrimStart('#');
        if (digits is { Length: 6 } && uint.TryParse(digits, NumberStyles.HexNumber, CultureInfo.InvariantCulture, out var v))
            return ((byte)(v >> 16), (byte)(v >> 8), (byte)v);
        return Parse(fallback, DefaultAccent);
    }

    public static string Format(byte r, byte g, byte b) => $"#{r:X2}{g:X2}{b:X2}";
}
