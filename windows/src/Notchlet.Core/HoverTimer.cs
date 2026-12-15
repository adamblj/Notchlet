namespace Notchlet.Core;

/// Décide quand ouvrir l'île : la souris doit rester dans la zone pendant tout le délai.
public sealed class HoverTimer
{
    DateTime? enteredAt;
    bool suspended;

    /// Ne rouvre pas tant que la souris n'est pas sortie de la zone : l'île vient d'être fermée
    /// par un clic, et la souris est encore dessus.
    public void SuspendUntilLeave()
    {
        suspended = true;
        enteredAt = null;
    }

    /// Renvoie `true` quand le délai est écoulé. Sortir de la zone remet le compteur à zéro.
    public bool Update(bool isInside, DateTime now, TimeSpan delay)
    {
        if (!isInside)
        {
            enteredAt = null;
            suspended = false;
            return false;
        }
        if (suspended) return false;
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
