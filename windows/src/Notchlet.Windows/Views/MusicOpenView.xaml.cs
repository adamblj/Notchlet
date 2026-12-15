using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Media.Animation;
using System.Windows.Media.Imaging;
using System.Windows.Threading;
using Notchlet.Core;
using Notchlet.Windows.Media;

namespace Notchlet.Windows.Views;

/// Île ouverte avec de la musique : pochette, titre, artiste, égaliseur, progression et commandes.
public partial class MusicOpenView : UserControl
{
    readonly MediaService media;
    readonly ArtworkView artwork = new(56, 11);
    readonly EqualizerBars equalizer = new();
    readonly DispatcherTimer progressTimer = new() { Interval = TimeSpan.FromSeconds(0.5) };

    bool isActive;
    BitmapImage? accentSource;
    double? draggedFraction;
    double barThickness = 4;

    internal MusicOpenView(MediaService media)
    {
        InitializeComponent();
        this.media = media;
        ArtworkHost.Content = artwork;
        EqualizerHost.Content = equalizer;
        media.Changed += Refresh;
        progressTimer.Tick += (_, _) => RefreshProgress();
        ProgressBar.SizeChanged += (_, _) => RefreshProgress();
        // Les bouts restent ronds pendant que l'épaisseur s'anime.
        ProgressTrack.SizeChanged += (_, e) => ProgressTrack.CornerRadius = new CornerRadius(e.NewSize.Height / 2);
        ProgressFill.SizeChanged += (_, e) => ProgressFill.CornerRadius = new CornerRadius(e.NewSize.Height / 2);
        Refresh();
    }

    /// La position et l'égaliseur ne bougent que quand l'île est ouverte.
    public bool IsActive
    {
        set
        {
            isActive = value;
            if (value) { RefreshProgress(); progressTimer.Start(); }
            else progressTimer.Stop();
            equalizer.Set(media.IsPlaying, value);
        }
    }

    void Refresh()
    {
        var track = media.Track;
        TitleText.Text = track?.Title ?? "";
        ArtistText.Text = track?.Artist ?? "";
        artwork.SetImage(track?.Artwork, track?.ArtworkIsSiteIcon ?? false);
        artwork.SetPaused(!media.IsPlaying);
        PlayIcon.Visibility = media.IsPlaying ? Visibility.Collapsed : Visibility.Visible;
        PauseIcon.Visibility = media.IsPlaying ? Visibility.Visible : Visibility.Collapsed;
        RefreshAccent(track?.Artwork);
        equalizer.Set(media.IsPlaying, isActive);
        RefreshProgress();
    }

    /// L'égaliseur et la barre prennent la couleur de la pochette, calculée une fois par image.
    void RefreshAccent(BitmapImage? image)
    {
        if (image == accentSource && accentSource is not null) return;
        accentSource = image;
        var accent = image is null ? null : AccentOf(image);
        Brush brush = Brushes.White;
        if (accent is { } c)
        {
            brush = new SolidColorBrush(Color.FromRgb(c.R, c.G, c.B));
            brush.Freeze();
        }
        equalizer.Color = brush;
        ProgressFill.Background = brush;
    }

    static (byte R, byte G, byte B)? AccentOf(BitmapSource image)
    {
        try
        {
            // Une vignette de 32 × 32 suffit pour une moyenne.
            var small = new TransformedBitmap(image, new ScaleTransform(32.0 / image.PixelWidth, 32.0 / image.PixelHeight));
            var bgra = new FormatConvertedBitmap(small, PixelFormats.Bgra32, null, 0);
            var pixels = new byte[bgra.PixelWidth * bgra.PixelHeight * 4];
            bgra.CopyPixels(pixels, bgra.PixelWidth * 4, 0);
            return ArtworkAccent.FromPixels(pixels);
        }
        catch (Exception)
        {
            return null;
        }
    }

    void RefreshProgress()
    {
        var progress = media.Progress;
        // Flux en direct ou durée inconnue : barre vide et tirets, comme sur iPhone.
        if (progress is null || progress.Duration <= TimeSpan.Zero)
        {
            ProgressFill.Width = 0;
            ElapsedText.Text = "–:––";
            RemainingText.Text = "––:––";
            return;
        }

        // Pendant un glissement, la barre et les temps suivent la souris.
        var fraction = draggedFraction ?? progress.Fraction(DateTime.Now);
        var position = progress.Duration * fraction;
        ProgressFill.Width = ProgressBar.ActualWidth * fraction;
        ElapsedText.Text = PlaybackProgress.FormatTime(position);
        RemainingText.Text = PlaybackProgress.FormatRemaining(progress.Duration - position);
    }

    // Curseur : la position ne part au lecteur qu'au relâchement, pas à chaque mouvement.
    void OnProgressDown(object sender, MouseButtonEventArgs e)
    {
        var progress = media.Progress;
        if (progress is null || progress.Duration <= TimeSpan.Zero || ProgressBar.ActualWidth <= 0) return;
        var from = ProgressFill.ActualWidth;
        ProgressBar.CaptureMouse();
        DragTo(e);
        // Le remplissage glisse jusqu'au point cliqué au lieu d'y sauter.
        ProgressFill.BeginAnimation(WidthProperty, new DoubleAnimation(from, ProgressFill.Width, TimeSpan.FromSeconds(0.2))
        {
            EasingFunction = new CubicEase { EasingMode = EasingMode.EaseOut },
            FillBehavior = FillBehavior.Stop,
        });
    }

    void OnProgressMove(object sender, MouseEventArgs e)
    {
        if (ProgressBar.IsMouseCaptured) DragTo(e);
    }

    void OnProgressUp(object sender, MouseButtonEventArgs e)
    {
        if (!ProgressBar.IsMouseCaptured) return;
        if (draggedFraction is { } fraction && media.Progress is { } progress)
            _ = media.SeekAsync(progress.Duration * fraction);
        ProgressBar.ReleaseMouseCapture();
    }

    void OnProgressReleased(object sender, MouseEventArgs e)
    {
        draggedFraction = null;
        RefreshBarThickness();
        RefreshProgress();
    }

    void OnProgressHover(object sender, MouseEventArgs e) => RefreshBarThickness();

    void DragTo(MouseEventArgs e)
    {
        draggedFraction = Math.Clamp(e.GetPosition(ProgressBar).X / ProgressBar.ActualWidth, 0, 1);
        RefreshBarThickness();
        RefreshProgress();
    }

    /// La barre s'épaissit au survol, encore plus pendant le glissement, avec un petit ressort.
    void RefreshBarThickness()
    {
        var thickness = ProgressBar.IsMouseCaptured ? 10 : ProgressBar.IsMouseOver ? 6 : 4;
        if (thickness == barThickness) return;
        barThickness = thickness;
        var grow = new DoubleAnimation(thickness, TimeSpan.FromSeconds(0.35))
        {
            EasingFunction = new BackEase { EasingMode = EasingMode.EaseOut, Amplitude = 0.35 },
        };
        ProgressTrack.BeginAnimation(HeightProperty, grow);
        ProgressFill.BeginAnimation(HeightProperty, grow);
    }

    void OnPrevious(object sender, RoutedEventArgs e) => _ = media.PreviousAsync();
    void OnPlayPause(object sender, RoutedEventArgs e) => _ = media.PlayPauseAsync();
    void OnNext(object sender, RoutedEventArgs e) => _ = media.NextAsync();
}
