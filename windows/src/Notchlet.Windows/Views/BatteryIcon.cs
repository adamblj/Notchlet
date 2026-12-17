using System.Windows;
using System.Windows.Media;

namespace Notchlet.Windows.Views;

/// Pile façon iPhone, sans chiffre : contour gris, remplissage selon le niveau (blanc, rouge quand
/// elle est faible), petit bouton à droite. En charge, elle est verte avec un éclair au milieu,
/// détouré de noir comme dans la barre d'état de l'iPhone.
sealed class BatteryIcon : FrameworkElement
{
    public static readonly Brush Green = Frozen(Color.FromRgb(0x33, 0xD6, 0x66));
    public static readonly Brush Red = Frozen(Color.FromRgb(0xFF, 0x45, 0x3B));
    static readonly Brush Outline = Frozen(Color.FromArgb(0x73, 0xFF, 0xFF, 0xFF));

    // Éclair dans une case d'un sur un (x vers la droite, y vers le bas).
    static readonly Point[] Bolt =
        [new(0.62, 0), new(0.1, 0.58), new(0.46, 0.58), new(0.36, 1), new(0.9, 0.4), new(0.54, 0.4)];

    int level = 100;
    bool isCharging;

    public BatteryIcon(double height = 13)
    {
        Height = height;
        // Corps 2,05 × h, espace 0,08 × h, bouton 0,12 × h.
        Width = height * 2.25;
    }

    public int LowThreshold { get; set; } = 20;

    /// Éclair au milieu en charge (accueil) ; l'alerte de branchement montre la pile seule.
    public bool ShowsBolt { get; init; } = true;

    public void Set(int level, bool isCharging)
    {
        this.level = Math.Clamp(level, 0, 100);
        this.isCharging = isCharging;
        InvalidateVisual();
    }

    static Brush Frozen(Color color)
    {
        var brush = new SolidColorBrush(color);
        brush.Freeze();
        return brush;
    }

    protected override void OnRender(DrawingContext dc)
    {
        var h = Height;
        var bodyWidth = h * 2.05;
        var line = Math.Max(1, h * 0.08);
        var radius = h * 0.3;
        dc.DrawRoundedRectangle(null, new Pen(Outline, line),
            new Rect(line / 2, line / 2, bodyWidth - line, h - line), radius, radius);

        // Remplissage à l'intérieur du contour, avec un petit jour tout autour.
        var inset = line + h * 0.1;
        var inner = new Rect(inset, inset, bodyWidth - 2 * inset, h - 2 * inset);
        var fill = inner with { Width = Math.Max(inner.Height * 0.3, inner.Width * level / 100.0) };
        var innerRadius = radius - inset * 0.6;
        dc.DrawRoundedRectangle(isCharging ? Green : level <= LowThreshold ? Red : Brushes.White, null,
            fill, innerRadius, innerRadius);

        // Petit bouton à droite de la pile.
        dc.DrawRoundedRectangle(Outline, null,
            new Rect(bodyWidth + h * 0.08, h * 0.33, h * 0.12, h * 0.34), h * 0.06, h * 0.06);

        if (isCharging && ShowsBolt) DrawBolt(dc, bodyWidth);
    }

    void DrawBolt(DrawingContext dc, double bodyWidth)
    {
        var h = Height;
        var size = h * 0.9;
        var origin = new Point((bodyWidth - size * 0.9) / 2 - size * 0.05, (h - size) / 2);
        var figure = new PathFigure { StartPoint = At(Bolt[0]), IsClosed = true, IsFilled = true };
        foreach (var p in Bolt[1..]) figure.Segments.Add(new LineSegment(At(p), true));
        var geometry = new PathGeometry([figure]);
        // Le contour noir d'abord, puis l'éclair plein par-dessus : le détourage ne mange pas l'éclair.
        dc.DrawGeometry(null, new Pen(Brushes.Black, h * 0.16) { LineJoin = PenLineJoin.Round }, geometry);
        dc.DrawGeometry(Brushes.White, null, geometry);

        Point At(Point p) => new(origin.X + p.X * size, origin.Y + p.Y * size);
    }
}
