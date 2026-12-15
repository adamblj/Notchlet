namespace Notchlet.Core;

/// Position de la barre de progression. Elle rejoint sa cible en douceur (clic, glissement,
/// changement de morceau) au lieu d'y sauter, et garde la position demandée par un clic tant
/// que le lecteur ne l'a pas appliquée : sinon elle reculerait un instant à l'ancienne position.
public sealed class SmoothProgress
{
    // Environ 0,3 s pour rejoindre la cible (95 % en trois fois cette durée).
    const double TimeConstant = 0.1;
    // Un lecteur qui ignore le saut : on revient à sa position au bout de ce délai.
    static readonly TimeSpan SeekTimeout = TimeSpan.FromSeconds(3);
    // Écart sous lequel on considère que le lecteur a appliqué le saut.
    const double SeekTolerance = 0.01;

    (double Fraction, DateTime Until)? pendingSeek;
    DateTime? lastUpdate;

    /// Fraction remplie à afficher, entre 0 et 1.
    public double Shown { get; private set; }

    /// La position `fraction` vient d'être envoyée au lecteur.
    public void Seeked(double fraction, DateTime now) => pendingSeek = (fraction, now + SeekTimeout);

    /// Avance l'affichage. `actual` : position annoncée par le lecteur ; `dragged` : position sous
    /// la souris pendant un clic ou un glissement. Renvoie la cible, à afficher dans les temps.
    public double Update(double actual, double? dragged, DateTime now)
    {
        if (pendingSeek is { } seek && (Math.Abs(actual - seek.Fraction) < SeekTolerance || now > seek.Until))
            pendingSeek = null;
        var target = dragged ?? pendingSeek?.Fraction ?? actual;

        // Au premier appel, ou après une longue pause (île fermée), la barre se place directement.
        var dt = lastUpdate is { } last ? Math.Max((now - last).TotalSeconds, 0) : double.PositiveInfinity;
        lastUpdate = now;
        Shown += (target - Shown) * (1 - Math.Exp(-dt / TimeConstant));
        return target;
    }
}
