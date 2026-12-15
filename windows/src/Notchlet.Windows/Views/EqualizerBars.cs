using System.Windows;
using System.Windows.Media;
using System.Windows.Threading;

namespace Notchlet.Windows.Views;

/// Petites barres animées façon égaliseur. C'est une animation : elle ne suit pas le son.
sealed class EqualizerBars : FrameworkElement
{
    const int BarCount = 4;
    const double BarWidth = 3;
    const double Spacing = 2;
    const double MaxHeight16 = 16;

    readonly DispatcherTimer timer = new() { Interval = TimeSpan.FromMilliseconds(33) };
    bool isPlaying;

    public EqualizerBars()
    {
        Width = BarCount * BarWidth + (BarCount - 1) * Spacing;
        Height = MaxHeight16;
        timer.Tick += (_, _) => InvalidateVisual();
        IsVisibleChanged += (_, _) => UpdateTimer();
    }

    public Brush Color { get; set; } = Brushes.White;

    public bool IsPlaying
    {
        get => isPlaying;
        set
        {
            isPlaying = value;
            UpdateTimer();
            InvalidateVisual();
        }
    }

    void UpdateTimer()
    {
        if (isPlaying && IsVisible) timer.Start();
        else timer.Stop();
    }

    protected override void OnRender(DrawingContext dc)
    {
        var t = DateTime.Now.TimeOfDay.TotalSeconds;
        for (var i = 0; i < BarCount; i++)
        {
            var h = isPlaying ? 4 + 10 * Math.Abs(Math.Sin(t * 6 + i * 1.3)) : 3;
            var rect = new Rect(i * (BarWidth + Spacing), (MaxHeight16 - h) / 2, BarWidth, h);
            dc.DrawRoundedRectangle(Color, null, rect, BarWidth / 2, BarWidth / 2);
        }
    }
}
