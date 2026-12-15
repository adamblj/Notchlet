using System.Windows;
using System.Windows.Media;
using System.Windows.Threading;
using Notchlet.Core;
using Notchlet.Windows.Media;

namespace Notchlet.Windows.Views;

/// Quatre barres, comme sur Mac : l'onde du son réellement joué (la plus récente entre à
/// droite), ou un égaliseur animé si la sortie audio est illisible. En pause : quatre points.
sealed class EqualizerBars : FrameworkElement
{
    const int Count = 4;
    const double BarWidth = 3, Spacing = 2;
    // Un nouveau relevé toutes les 3 images (~0,1 s) ; les barres glissent vers lui entre-temps.
    const int FramesPerSample = 3;

    readonly AudioMeter meter = new();
    readonly DispatcherTimer timer = new() { Interval = TimeSpan.FromSeconds(1.0 / 30) };
    readonly double[] levels = new double[Count];
    readonly double[] shown = new double[Count];
    bool isPlaying;
    bool isLive;
    int frame;

    public EqualizerBars()
    {
        Width = Count * BarWidth + (Count - 1) * Spacing;
        Height = 16;
        timer.Tick += (_, _) => Tick();
        // Sortie changée depuis l'île : le niveau se lit désormais sur la nouvelle.
        AudioOutput.DefaultChanged += meter.Reset;
    }

    public Brush Color { get; set; } = Brushes.White;

    /// Vrai pendant la lecture ; l'animation ne tourne que si l'île est ouverte.
    public void Set(bool isPlaying, bool isActive)
    {
        var start = isPlaying && isActive && !timer.IsEnabled;
        this.isPlaying = isPlaying;
        timer.IsEnabled = isPlaying && isActive;
        // À chaque ouverture, on reprend la sortie audio par défaut : elle a pu changer.
        if (start) meter.Reset();
        if (!isPlaying) Array.Clear(levels);
        InvalidateVisual();
    }

    void Tick()
    {
        if (frame++ % FramesPerSample == 0)
        {
            var peak = meter.ReadPeak();
            isLive = peak is not null;
            AudioLevel.Push(levels, AudioLevel.Normalized(peak ?? 0));
        }
        for (var i = 0; i < Count; i++)
            shown[i] += (levels[i] - shown[i]) * 0.5;
        InvalidateVisual();
    }

    protected override void OnRender(DrawingContext dc)
    {
        var t = DateTime.Now.TimeOfDay.TotalSeconds;
        for (var i = 0; i < Count; i++)
        {
            var h = !isPlaying ? 3
                : isLive ? 3 + 13 * shown[i]
                : 4 + 10 * Math.Abs(Math.Sin(t * 6 + i * 1.3));
            var bar = new Rect(i * (BarWidth + Spacing), (Height - h) / 2, BarWidth, h);
            dc.DrawRoundedRectangle(Color, null, bar, BarWidth / 2, BarWidth / 2);
        }
    }
}
