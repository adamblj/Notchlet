using System.Windows;
using System.Windows.Media;

namespace Notchlet.Windows;

/// Forme de l'île : les coins du haut s'évasent vers l'extérieur
/// (pour se fondre dans le bord de l'écran), ceux du bas sont arrondis.
static class IslandShapeGeometry
{
    public static Geometry Create(double width, double height, double top, double bottom)
    {
        var geometry = new StreamGeometry();
        using (var ctx = geometry.Open())
        {
            ctx.BeginFigure(new Point(0, 0), isFilled: true, isClosed: true);
            // Coin haut-gauche (concave)
            ctx.QuadraticBezierTo(new Point(top, 0), new Point(top, top), true, true);
            ctx.LineTo(new Point(top, height - bottom), true, true);
            // Coin bas-gauche
            ctx.QuadraticBezierTo(new Point(top, height), new Point(top + bottom, height), true, true);
            ctx.LineTo(new Point(width - top - bottom, height), true, true);
            // Coin bas-droit
            ctx.QuadraticBezierTo(new Point(width - top, height), new Point(width - top, height - bottom), true, true);
            ctx.LineTo(new Point(width - top, top), true, true);
            // Coin haut-droit (concave)
            ctx.QuadraticBezierTo(new Point(width - top, 0), new Point(width, 0), true, true);
        }
        geometry.Freeze();
        return geometry;
    }
}
