using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Threading;
using Notchlet.Core;
using Notchlet.Windows.Media;

namespace Notchlet.Windows.Views;

/// Île ouverte avec de la musique : pochette, titre, artiste, progression et commandes.
public partial class MusicOpenView : UserControl
{
    readonly MediaService media;
    readonly ArtworkView artwork = new(56, 10);
    readonly DispatcherTimer progressTimer = new() { Interval = TimeSpan.FromSeconds(0.5) };

    internal MusicOpenView(MediaService media)
    {
        InitializeComponent();
        this.media = media;
        ArtworkHost.Content = artwork;
        media.Changed += Refresh;
        progressTimer.Tick += (_, _) => RefreshProgress();
        ProgressBar.SizeChanged += (_, _) => RefreshProgress();
        Refresh();
    }

    /// La position ne se rafraîchit que quand l'île est ouverte.
    public bool IsActive
    {
        set
        {
            if (value) { RefreshProgress(); progressTimer.Start(); }
            else progressTimer.Stop();
        }
    }

    void Refresh()
    {
        var track = media.Track;
        TitleText.Text = track?.Title ?? "";
        ArtistText.Text = track?.Artist ?? "";
        artwork.SetImage(track?.Artwork, track?.ArtworkIsSiteIcon ?? false);
        // Pause : E769 ; lecture : E768.
        PlayPauseButton.Content = media.IsPlaying ? "" : "";
        RefreshProgress();
    }

    void RefreshProgress()
    {
        var progress = media.Progress;
        // Flux en direct ou durée inconnue : pas de barre.
        var hasDuration = progress is not null && progress.Duration > TimeSpan.Zero;
        ProgressRow.Visibility = hasDuration ? Visibility.Visible : Visibility.Hidden;
        if (!hasDuration) return;

        var now = DateTime.Now;
        ProgressFill.Width = ProgressBar.ActualWidth * progress!.Fraction(now);
        RemainingText.Text = PlaybackProgress.FormatRemaining(progress.Duration - progress.EstimatedPosition(now));
    }

    void OnProgressClicked(object sender, MouseButtonEventArgs e)
    {
        var progress = media.Progress;
        if (progress is null || progress.Duration <= TimeSpan.Zero || ProgressBar.ActualWidth <= 0) return;
        var fraction = Math.Clamp(e.GetPosition(ProgressBar).X / ProgressBar.ActualWidth, 0, 1);
        _ = media.SeekAsync(progress.Duration * fraction);
    }

    void OnPrevious(object sender, RoutedEventArgs e) => _ = media.PreviousAsync();
    void OnPlayPause(object sender, RoutedEventArgs e) => _ = media.PlayPauseAsync();
    void OnNext(object sender, RoutedEventArgs e) => _ = media.NextAsync();
}
