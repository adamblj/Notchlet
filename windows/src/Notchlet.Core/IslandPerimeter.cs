namespace Notchlet.Core;

/// Bord de l'île (rectangle aux coins arrondis), parcouru dans le sens des aiguilles d'une montre
/// depuis le haut au milieu : sert au halo du minuteur, qui se vide à vitesse égale tout autour.
public static class IslandPerimeter
{
    /// Point du bord à `fraction` du tour (0 et 1 : haut au milieu), en unités depuis le coin haut gauche.
    public static (double X, double Y) PointAt(double width, double height, double radius, double fraction)
    {
        var r = Math.Clamp(radius, 0, Math.Min(width, height) / 2);
        double straightX = width - 2 * r, straightY = height - 2 * r, arc = Math.PI * r / 2;
        var length = 2 * straightX + 2 * straightY + 4 * arc;
        var d = (fraction - Math.Floor(fraction)) * length;

        // Moitié droite du haut, puis coin haut droit, côté droit, coin bas droit, bas, etc.
        (double, double)? Line(double x0, double y0, double dx, double dy, double size)
        {
            if (d > size) { d -= size; return null; }
            return (x0 + dx * d, y0 + dy * d);
        }
        (double, double)? Corner(double cx, double cy, double startAngle)
        {
            if (d > arc) { d -= arc; return null; }
            var a = startAngle + (r > 0 ? d / r : 0);
            return (cx + r * Math.Cos(a), cy + r * Math.Sin(a));
        }

        return Line(width / 2, 0, 1, 0, straightX / 2)
            ?? Corner(width - r, r, -Math.PI / 2)
            ?? Line(width, r, 0, 1, straightY)
            ?? Corner(width - r, height - r, 0)
            ?? Line(width - r, height, -1, 0, straightX)
            ?? Corner(r, height - r, Math.PI / 2)
            ?? Line(0, height - r, 0, -1, straightY)
            ?? Corner(r, r, Math.PI)
            ?? (r + Math.Min(d, straightX / 2), 0);
    }
}
