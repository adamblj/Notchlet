using System.Windows;
using System.Windows.Automation;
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
    // Coins à 14 : proches de ceux de l'île (34 moins la marge de 18), sans perdre l'allure d'une pochette.
    readonly ArtworkView artwork = new(56, 14);
    readonly EqualizerBars equalizer = new();

    bool isActive;
    (byte R, byte G, byte B)? shownAccent;
    double? draggedFraction;
    readonly SmoothProgress smoothProgress = new();
    double barThickness = 4;
    bool isPlayingShown;
    bool showsVolume;
    bool showsOutputs;

    internal MusicOpenView(MediaService media)
    {
        InitializeComponent();
        this.media = media;
        ArtworkHost.Content = artwork;
        EqualizerHost.Content = equalizer;
        media.Changed += Refresh;
        // Casque branché ou débranché, île ouverte : l'icône et la liste suivent tout de suite.
        AudioOutput.DefaultChanged += () => { if (isActive) RefreshOutput(); };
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
            // La barre est recalculée à chaque image de l'écran : elle avance en continu, pas par à-coups.
            if (value && !isActive) CompositionTarget.Rendering += OnFrame;
            else if (!value && isActive) CompositionTarget.Rendering -= OnFrame;
            // À chaque ouverture : la sortie a pu changer (casque branché…), l'icône la suit.
            if (value && !isActive) RefreshOutput();
            isActive = value;
            if (value) RefreshProgress();
            equalizer.Set(media.IsPlaying, value);
        }
    }

    void OnFrame(object? sender, EventArgs e)
    {
        RefreshProgress();
        // Suit les touches de volume du clavier, sauf pendant qu'on glisse la barre.
        if (showsVolume && !VolumeBar.IsMouseCaptured) RefreshVolume();
    }

    /// Clic sur le bouton de volume : l'app déplie ou replie la ligne (l'île change de taille).
    public event Action? VolumeToggled;

    /// Ligne de volume affichée : elle apparaît en fondu pendant que l'île grandit et s'efface pendant
    /// qu'elle rentre. Repliée, elle referme aussi la liste des sorties.
    public bool ShowsVolume
    {
        set
        {
            if (value == showsVolume) return;
            showsVolume = value;
            if (value) RefreshOutput();
            else ShowOutputs(false);
            Fade(VolumeRow, value, value ? 0.2 : 0.15);
        }
    }

    void OnVolumeToggle(object sender, RoutedEventArgs e) => VolumeToggled?.Invoke();

    /// Fondu d'entrée ou de sortie ; un élément effacé ne prend plus de place ni de clics.
    static void Fade(UIElement element, bool show, double seconds, Visibility gone = Visibility.Collapsed)
    {
        var fade = new DoubleAnimation(show ? 1 : 0, TimeSpan.FromSeconds(SystemParameters.ClientAreaAnimation ? seconds : 0));
        if (show) element.Visibility = Visibility.Visible;
        // Revenu entre-temps (nouveau fondu d'entrée) : l'opacité n'est plus à 0, on le laisse.
        else fade.Completed += (_, _) => { if (element.Opacity == 0) element.Visibility = gone; };
        element.BeginAnimation(OpacityProperty, fade);
    }

    /// Icône de la sortie en cours, bouton de sortie s'il y a le choix, liste à jour, et niveau.
    void RefreshOutput()
    {
        var devices = AudioOutput.Devices();
        var current = AudioOutput.DefaultDeviceId();
        VolumeGlyph.Text = OutputGlyph.Text = GlyphOf(devices.FirstOrDefault(d => d.Id == current)?.IsHeadphones ?? false);
        OutputButton.Visibility = devices.Count > 1 ? Visibility.Visible : Visibility.Collapsed;
        OutputList.ItemsSource = devices.Select(d => OutputChoice.Of(d, d.Id == current)).ToList();
        // Une sortie débranchée et plus qu'une seule : plus rien à choisir.
        if (devices.Count <= 1) ShowOutputs(false);
        RefreshVolume();
    }

    // Casque ou haut-parleur (Segoe Fluent Icons).
    static string GlyphOf(bool isHeadphones) => isHeadphones ? "" : "";

    /// Une sortie dans la liste : titre et carte son sur deux lignes, cochée si c'est la sortie active.
    sealed record OutputChoice(string Id, string Name, string Title, string? Detail, string Glyph, bool IsCurrent)
    {
        public static OutputChoice Of(AudioDevice device, bool isCurrent)
        {
            var (title, detail) = AudioOutputLabel.Split(device.Name);
            return new(device.Id, device.Name, title, detail, GlyphOf(device.IsHeadphones), isCurrent);
        }
    }

    void RefreshVolume() => VolumeFill.Width = VolumeBar.ActualWidth * (AudioOutput.GetVolume() ?? 0);

    // Le volume change pendant le glissement, pour entendre le résultat.
    void OnVolumeDown(object sender, MouseButtonEventArgs e)
    {
        if (AudioOutput.GetVolume() is null || VolumeBar.ActualWidth <= 0) return;
        VolumeBar.CaptureMouse();
        SetVolumeAt(e);
    }

    void OnVolumeMove(object sender, MouseEventArgs e)
    {
        if (VolumeBar.IsMouseCaptured) SetVolumeAt(e);
    }

    void OnVolumeUp(object sender, MouseButtonEventArgs e)
    {
        // Un clic sur la barre ne doit pas ouvrir l'app qui joue.
        e.Handled = true;
        VolumeBar.ReleaseMouseCapture();
    }

    // Clic à côté des commandes (ligne de volume, entre deux sorties) : il s'arrête là.
    void OnSwallowClick(object sender, MouseButtonEventArgs e) => e.Handled = true;

    void SetVolumeAt(MouseEventArgs e)
    {
        var fraction = Math.Clamp(e.GetPosition(VolumeBar).X / VolumeBar.ActualWidth, 0, 1);
        VolumeFill.Width = VolumeBar.ActualWidth * fraction;
        AudioOutput.SetVolume((float)fraction);
    }

    void OnOutputsToggle(object sender, RoutedEventArgs e) => ShowOutputs(!showsOutputs);

    /// Le lecteur laisse la place à la liste des sorties (ou l'inverse) : l'une s'efface pendant que
    /// l'autre apparaît en se dépliant un peu depuis le haut, comme le contenu de l'île.
    void ShowOutputs(bool show)
    {
        if (show == showsOutputs) return;
        if (show)
        {
            // Liste à jour avant de l'afficher ; une seule sortie restante : rien à montrer.
            RefreshOutput();
            if (OutputButton.Visibility != Visibility.Visible) return;
        }
        showsOutputs = show;
        // Rond blanc, icône noire : le bouton est « allumé » tant que la liste est là, comme sur iPhone.
        OutputBadge.Background = show ? Brushes.White : Brushes.Transparent;
        OutputGlyph.Foreground = show ? Brushes.Black : Brushes.White;

        var (shown, hidden) = show ? ((UIElement)OutputsPanel, (UIElement)PlayerArea) : (PlayerArea, OutputsPanel);
        Fade(shown, true, 0.22);
        // Le lecteur, caché mais pas replié, garde sa place : la liste se cale sur sa hauteur.
        Fade(hidden, false, 0.12, hidden == PlayerArea ? Visibility.Hidden : Visibility.Collapsed);
        var grow = new DoubleAnimation(SystemParameters.ClientAreaAnimation ? 0.94 : 1, 1, TimeSpan.FromSeconds(0.3))
        {
            EasingFunction = new CubicEase { EasingMode = EasingMode.EaseOut },
        };
        var scale = (ScaleTransform)shown.RenderTransform;
        scale.BeginAnimation(ScaleTransform.ScaleXProperty, grow);
        scale.BeginAnimation(ScaleTransform.ScaleYProperty, grow);
    }

    /// Choisir une sortie en fait celle de Windows ; on revient au lecteur, la nouvelle icône en bas.
    void OnOutputChosen(object sender, RoutedEventArgs e)
    {
        if (((FrameworkElement)sender).DataContext is not OutputChoice choice) return;
        if (!choice.IsCurrent) AudioOutput.SetDefault(choice.Id);
        ShowOutputs(false);
    }

    void Refresh()
    {
        var track = media.Track;
        TitleText.Text = track?.Title ?? "";
        ArtistText.Text = track?.Artist ?? "";
        artwork.SetImage(track?.Artwork, track?.ArtworkIsSiteIcon ?? false);
        artwork.SetPaused(!media.IsPlaying);
        ShowPlaying(media.IsPlaying);
        PreviousButton.IsEnabled = media.CanSkipPrevious;
        NextButton.IsEnabled = media.CanSkipNext;
        RefreshAccent(track?.Accent);
        equalizer.Set(media.IsPlaying, isActive);
        RefreshProgress();
    }

    /// Icône pause pendant la lecture, lecture sinon : l'une s'efface en rapetissant, l'autre apparaît.
    void ShowPlaying(bool playing)
    {
        if (playing == isPlayingShown) return;
        isPlayingShown = playing;
        AutomationProperties.SetName(PlayPauseButton, playing ? "Pause" : "Lecture");
        var duration = TimeSpan.FromSeconds(0.2);
        var ease = new CubicEase { EasingMode = EasingMode.EaseOut };
        var hiddenScale = SystemParameters.ClientAreaAnimation ? 0.5 : 1;
        foreach (var (icon, show) in new[] { (PauseIcon, playing), (PlayIcon, !playing) })
        {
            icon.BeginAnimation(OpacityProperty, new DoubleAnimation(show ? 1 : 0, duration) { EasingFunction = ease });
            var scale = (ScaleTransform)icon.RenderTransform;
            var to = new DoubleAnimation(show ? 1 : hiddenScale, duration) { EasingFunction = ease };
            scale.BeginAnimation(ScaleTransform.ScaleXProperty, to);
            scale.BeginAnimation(ScaleTransform.ScaleYProperty, to);
        }
    }

    /// L'égaliseur prend la couleur de la pochette ; la barre reste blanche : la couleur ne veut
    /// dire qu'une chose, « ce morceau ».
    void RefreshAccent((byte R, byte G, byte B)? accent)
    {
        if (accent == shownAccent) return;
        shownAccent = accent;
        Brush brush = Brushes.White;
        if (accent is { } c)
        {
            brush = new SolidColorBrush(Color.FromRgb(c.R, c.G, c.B));
            brush.Freeze();
        }
        equalizer.Color = brush;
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

        // Pendant un clic ou un glissement, la barre et les temps suivent la souris ; la barre
        // glisse vers sa cible, les temps affichent directement la position visée.
        var now = DateTime.Now;
        var fraction = smoothProgress.Update(progress.Fraction(now), draggedFraction, now);
        var position = progress.Duration * fraction;
        ProgressFill.Width = ProgressBar.ActualWidth * smoothProgress.Shown;
        ElapsedText.Text = PlaybackProgress.FormatTime(position);
        RemainingText.Text = PlaybackProgress.FormatRemaining(progress.Duration - position);
    }

    // Curseur : la position ne part au lecteur qu'au relâchement, pas à chaque mouvement.
    void OnProgressDown(object sender, MouseButtonEventArgs e)
    {
        var progress = media.Progress;
        if (progress is null || progress.Duration <= TimeSpan.Zero || ProgressBar.ActualWidth <= 0) return;
        ProgressBar.CaptureMouse();
        DragTo(e);
    }

    void OnProgressMove(object sender, MouseEventArgs e)
    {
        if (ProgressBar.IsMouseCaptured) DragTo(e);
    }

    void OnProgressUp(object sender, MouseButtonEventArgs e)
    {
        // Un clic sur la barre ne doit pas ouvrir l'app qui joue.
        e.Handled = true;
        if (!ProgressBar.IsMouseCaptured) return;
        if (draggedFraction is { } fraction && media.Progress is { } progress)
        {
            smoothProgress.Seeked(fraction, DateTime.Now);
            _ = media.SeekAsync(progress.Duration * fraction);
        }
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
        var scrubbing = ProgressBar.IsMouseCaptured;
        // Pendant le glissement, les temps passent en blanc plein : on voit qu'on agit dessus.
        foreach (var text in new[] { ElapsedText, RemainingText })
            if (scrubbing) text.Foreground = Brushes.White; else text.ClearValue(TextBlock.ForegroundProperty);

        var thickness = scrubbing ? 10 : ProgressBar.IsMouseOver ? 6 : 4;
        if (thickness == barThickness) return;
        barThickness = thickness;
        var grow = new DoubleAnimation(thickness, TimeSpan.FromSeconds(0.35))
        {
            EasingFunction = SystemParameters.ClientAreaAnimation
                ? new BackEase { EasingMode = EasingMode.EaseOut, Amplitude = 0.35 }
                : new CubicEase { EasingMode = EasingMode.EaseOut },
        };
        ProgressTrack.BeginAnimation(HeightProperty, grow);
        ProgressFill.BeginAnimation(HeightProperty, grow);
    }

    void OnPrevious(object sender, RoutedEventArgs e) => _ = media.PreviousAsync();
    void OnPlayPause(object sender, RoutedEventArgs e) => _ = media.PlayPauseAsync();
    void OnNext(object sender, RoutedEventArgs e) => _ = media.NextAsync();
}
