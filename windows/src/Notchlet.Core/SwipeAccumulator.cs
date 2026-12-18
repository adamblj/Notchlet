namespace Notchlet.Core;

/// Un glissement à deux doigts : le pavé envoie des dizaines de petits crans par geste. On les additionne
/// jusqu'au seuil, puis on ignore la suite jusqu'à une pause (fin du geste et de son élan).
/// Un cran de molette (120) suffit.
public sealed class SwipeAccumulator
{
    public const int Threshold = 120;
    static readonly TimeSpan Gap = TimeSpan.FromMilliseconds(250);

    int sum;
    bool done;
    DateTime last;

    /// Renvoie +1 ou -1 (signe du cumul) une seule fois par geste, sinon 0.
    public int Add(int delta, DateTime now)
    {
        if (now - last > Gap) { sum = 0; done = false; }
        last = now;
        if (done || delta == 0) return 0;
        // Changement de sens en cours de geste : on repart de zéro.
        if (Math.Sign(sum) != Math.Sign(delta)) sum = 0;
        sum += delta;
        if (Math.Abs(sum) < Threshold) return 0;
        done = true;
        return Math.Sign(sum);
    }
}
