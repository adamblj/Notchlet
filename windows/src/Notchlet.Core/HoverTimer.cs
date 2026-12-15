namespace Notchlet.Core;

/// Décide quand ouvrir l'île : la souris doit rester dans la zone pendant tout le délai.
public sealed class HoverTimer
{
    DateTime? enteredAt;

    /// Renvoie `true` quand le délai est écoulé. Sortir de la zone remet le compteur à zéro.
    public bool Update(bool isInside, DateTime now, TimeSpan delay)
    {
        if (!isInside)
        {
            enteredAt = null;
            return false;
        }
        var start = enteredAt ?? now;
        if (now - start < delay)
        {
            enteredAt = start;
            return false;
        }
        enteredAt = null;
        return true;
    }
}
