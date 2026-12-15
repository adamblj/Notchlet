namespace Notchlet.Core;

/// Nom d'une sortie en deux lignes, comme le choix de sortie de l'iPhone : « Casque » en titre,
/// la carte son (entre parenthèses chez Windows) en détail.
public static class AudioOutputLabel
{
    public static (string Title, string? Detail) Split(string name)
    {
        var open = name.IndexOf(" (", StringComparison.Ordinal);
        if (open <= 0 || !name.EndsWith(')')) return (name, null);
        return (name[..open], name[(open + 2)..^1]);
    }
}
