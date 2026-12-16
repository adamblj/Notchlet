using System.Text.Json.Serialization;

namespace Notchlet.Core;

/// Apparence de la musique dans l'île. Enregistré par son nom dans le fichier de réglages.
[JsonConverter(typeof(JsonStringEnumConverter))]
public enum MusicColorStyle
{
    /// Fond teinté de la couleur de la pochette, noir en haut.
    Gradient,
    /// Fond noir ; la couleur de la pochette ne sert qu'à l'égaliseur.
    Colored,
    /// Tout en blanc, pochette en noir et blanc.
    Monochrome,
}
