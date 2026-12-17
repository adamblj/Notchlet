using System.Globalization;
using System.Windows;
using System.Windows.Media;

namespace Notchlet.Windows.Views;

/// Pile façon iPhone, comme sur Mac : remplie selon le niveau, verte en charge, rouge quand elle
/// est faible, avec le chiffre dedans (foncé sur la partie remplie, blanc sur le reste).
sealed class BatteryIcon : FrameworkElement
{
    public static readonly Brush Green = Frozen(Color.FromRgb(0x33, 0xD6, 0x66));
    public static readonly Brush Red = Frozen(Color.FromRgb(0xFF, 0x45, 0x3B));
    static readonly Brush Track = Frozen(Color.FromRgb(0x52, 0x52, 0x52));
    static readonly Brush DarkLabel = Frozen(Color.FromArgb(0xD1, 0x00, 0x00, 0x00));

    int level = 100;
    bool isCharging;

    public BatteryIcon(double height = 13, bool showsPercentage = true)
    {
        Height = height;
        // Corps 2,05 × h, espace 0,1 × h, bouton 0,13 × h : mêmes proportions que sur Mac.
        Width = height * 2.28;
        ShowsPercentage = showsPercentage;
    }

    public bool ShowsPercentage { get; }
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
        var bodyWidth = h * 2.05;
        var radius = h * 0.34;
        var body = new RectangleGeometry(new Rect(0, 0, bodyWidth, h), radius, radius);
        var filled = new Rect(0, 0, bodyWidth * level / 100.0, h);

        dc.PushClip(body);
        dc.DrawRectangle(Track, null, body.Rect);
        dc.DrawRectangle(isCharging ? Green : level <= LowThreshold ? Red : Brushes.White, null, filled);
        if (ShowsPercentage)
        {
            DrawLabel(dc, Brushes.White, bodyWidth);
            dc.PushClip(new RectangleGeometry(filled));
            DrawLabel(dc, DarkLabel, bodyWidth);
            dc.Pop();
        }
        dc.Pop();

        // Petit bouton à droite de la pile.
        dc.DrawRoundedRectangle(Track, null,
            new Rect(bodyWidth + h * 0.1, h * 0.32, h * 0.13, h * 0.36), h * 0.1, h * 0.1);
    }

    /// Le niveau, suivi d'un éclair en charge, centré dans le corps de la pile.
    void DrawLabel(DrawingContext dc, Brush brush, double bodyWidth)
    {
        var h = Height;
        var dip = VisualTreeHelper.GetDpi(this).PixelsPerDip;
        var digits = new FormattedText(level.ToString(CultureInfo.InvariantCulture), CultureInfo.InvariantCulture,
            FlowDirection.LeftToRight, new Typeface((FontFamily)Application.Current.FindResource("TextFont"), FontStyles.Normal,
                FontWeights.Bold, FontStretches.Normal), h * 0.74, brush, dip);
        FormattedText? bolt = null;
        if (isCharging)
            bolt = new FormattedText("", CultureInfo.InvariantCulture, FlowDirection.LeftToRight,
                new Typeface((FontFamily)Application.Current.FindResource("IconFont"), FontStyles.Normal,
                    FontWeights.Normal, FontStretches.Normal), h * 0.56, brush, dip);

        var gap = h * 0.06;
        var width = digits.Width + (bolt is null ? 0 : gap + bolt.Width);
        var x = (bodyWidth - width) / 2;
        dc.DrawText(digits, new Point(x, (h - digits.Height) / 2));
        if (bolt is not null)
            dc.DrawText(bolt, new Point(x + digits.Width + gap, (h - bolt.Height) / 2));
    }
}
