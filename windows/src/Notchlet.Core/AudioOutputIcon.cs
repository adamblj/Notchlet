namespace Notchlet.Core;

/// Icône de la sortie audio : un casque ou un haut-parleur, d'après le nom que Windows lui donne
/// (comme `AudioOutputSymbol` sur Mac).
public static class AudioOutputIcon
{
    static readonly string[] HeadphoneWords =
        ["airpods", "casque", "écouteurs", "ecouteurs", "headphone", "headset", "earbuds", "buds"];

    public static bool IsHeadphones(string? deviceName) =>
        !string.IsNullOrEmpty(deviceName)
        && HeadphoneWords.Any(word => deviceName.Contains(word, StringComparison.OrdinalIgnoreCase));
}
