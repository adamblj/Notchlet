namespace Notchlet.Core;

/// Icône de la sortie audio : un casque ou un haut-parleur, d'après le nom que Windows lui donne
/// (comme `AudioOutputSymbol` sur Mac).
public static class AudioOutputIcon
{
    static readonly string[] HeadphoneWords =
        ["airpods", "casque", "écouteurs", "ecouteurs", "headphone", "headset", "earbuds", "buds"];

    // EndpointFormFactor de Windows : Headphones = 3, Headset = 5.
    const int Headphones = 3, Headset = 5;

    /// Le type que Windows donne à la sortie prime ; le nom ne sert que s'il est inconnu ou autre
    /// (un casque Bluetooth s'appelle souvent d'après son modèle, « WH-1000XM4 »).
    public static bool IsHeadphones(string? deviceName, int? formFactor) =>
        formFactor is Headphones or Headset || IsHeadphones(deviceName);

    public static bool IsHeadphones(string? deviceName) =>
        !string.IsNullOrEmpty(deviceName)
        && HeadphoneWords.Any(word => deviceName.Contains(word, StringComparison.OrdinalIgnoreCase));
}
