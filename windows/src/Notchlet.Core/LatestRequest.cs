namespace Notchlet.Core;

/// Quand plusieurs chargements se chevauchent, seul le dernier lancé a le droit de s'appliquer :
/// un résultat plus ancien qui arrive après ne doit pas l'écraser.
public sealed class LatestRequest
{
    int current;

    public int Begin() => ++current;

    public bool IsCurrent(int ticket) => ticket == current;
}
