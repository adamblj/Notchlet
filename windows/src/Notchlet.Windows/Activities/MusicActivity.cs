using Notchlet.Core;
using Notchlet.Windows.Media;
using Notchlet.Windows.Views;

namespace Notchlet.Windows.Activities;

/// Activité de fond : le morceau en cours, pochette à gauche et égaliseur à droite.
sealed class MusicActivity : IActivity, IClosedContent
{
    readonly MediaService media;
    readonly ArtworkView artwork = new(20, 4);
    readonly EqualizerBars bars = new();

    public MusicActivity(MediaService media)
    {
        this.media = media;
        media.Changed += Refresh;
        Refresh();
    }

    public string Id => "music";
    public TimeSpan DisplayDuration => TimeSpan.FromSeconds(3);
    public double ClosedWing => 34;

    public object? Left => artwork;
    public object? Right => bars;

    void Refresh()
    {
        artwork.SetImage(media.Track?.Artwork);
        bars.IsPlaying = media.IsPlaying;
    }
}
