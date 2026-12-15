using System.Globalization;
using System.Windows;
using System.Windows.Media;

namespace Notchlet.Windows.Views;

/// Pile dessinée : remplie selon le niveau, verte en charge, rouge quand elle est faible.
sealed class BatteryIcon : FrameworkElement
{
    public static readonly Brush Green = Frozen(Color.FromRgb(0x34, 0xC7, 0x59));
    public static readonly Brush Red = Frozen(Color.FromRgb(0xFF, 0x3B, 0x30));
    static readonly Brush Outline = Frozen(Color.FromArgb(0x99, 0xFF, 0xFF, 0xFF));

    int level = 100;
    bool isCharging;

    public BatteryIcon(double height = 12)
    {
        Height = height;
        Width = height * 2.2;
    }

    public int LowThreshold { get; set; } = 20;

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
        var bodyWidth = Width - h * 0.15;
        var radius = h * 0.28;
        var body = new Rect(0.5, 0.5, bodyWidth - 1, h - 1);
        dc.DrawRoundedRectangle(null, new Pen(Outline, 1), body, radius, radius);
        // Petit bouton à droite de la pile.
        dc.DrawRoundedRectangle(Outline, null, new Rect(bodyWidth + h * 0.05, h * 0.32, h * 0.12, h * 0.36), 1, 1);

        var fill = isCharging ? Green : level <= LowThreshold ? Red : Brushes.White;
        var inner = new Rect(2, 2, Math.Max((bodyWidth - 4) * level / 100.0, 1), h - 4);
        dc.DrawRoundedRectangle(fill, null, inner, radius * 0.6, radius * 0.6);

        if (isCharging)
        {
            var bolt = new FormattedText("", CultureInfo.InvariantCulture, FlowDirection.LeftToRight,
                new Typeface((FontFamily)Application.Current.FindResource("IconFont"), FontStyles.Normal,
                    FontWeights.Normal, FontStretches.Normal),
                h * 0.75, Brushes.Black, VisualTreeHelper.GetDpi(this).PixelsPerDip);
            dc.DrawText(bolt, new Point((bodyWidth - bolt.Width) / 2, (h - bolt.Height) / 2));
        }
    }
}
