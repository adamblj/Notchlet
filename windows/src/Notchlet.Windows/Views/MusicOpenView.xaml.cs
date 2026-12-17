using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Media.Animation;
using System.Windows.Media.Effects;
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
    MusicColorStyle style = MusicColorStyle.Gradient;
    (byte R, byte G, byte B)? shownAccent;
    double? draggedFraction;
    readonly SmoothProgress smoothProgress = new();
    // Le volume glisse vers sa cible comme la progression (même lissage, même délai).
    readonly SmoothProgress smoothVolume = new();
    double? draggedVolume;
    double barThickness = 4;
    double volumeThickness = 4;
    bool isPlayingShown;
    bool showsVolume;
    bool showsOutputs;

    internal MusicOpenView(MediaService media)
    {
        InitializeComponent();
        this.media = media;
        ArtworkHost.Content = artwork;
        EqualizerHost.Content = equalizer;
        LaptopIcon.Fill = HeadphonesIcon.Foreground = deviceMetal;
        media.Changed += Refresh;
        // Casque branché ou débranché, île ouverte : l'icône et la liste suivent tout de suite.
        AudioOutput.DefaultChanged += () => { if (isActive) RefreshOutput(); };
        ProgressBar.SizeChanged += (_, _) => RefreshProgress();
        // Les bouts restent ronds pendant que l'épaisseur s'anime.
        ProgressTrack.SizeChanged += (_, e) => ProgressTrack.CornerRadius = new CornerRadius(e.NewSize.Height / 2);
        ProgressFill.SizeChanged += (_, e) => ProgressFill.CornerRadius = new CornerRadius(e.NewSize.Height / 2);
        VolumeTrack.SizeChanged += (_, e) => VolumeTrack.CornerRadius = new CornerRadius(e.NewSize.Height / 2);
        VolumeFill.SizeChanged += (_, e) => VolumeFill.CornerRadius = new CornerRadius(e.NewSize.Height / 2);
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
        if (showsVolume) RefreshVolume();
    }

    /// Clic sur le bouton de volume : l'app déplie ou replie la ligne (l'île change de taille).
    public event Action? VolumeToggled;

    // Métal argenté, clair en haut et plus sombre en bas, comme éclairé par-dessus ; bleu quand c'est ouvert.
    static readonly Color SelectedBlue = Color.FromRgb(0x0A, 0x84, 0xFF);
    static readonly Color MetalTop = Color.FromRgb(0xD9, 0xD9, 0xD9), MetalBottom = Color.FromRgb(0x80, 0x80, 0x80);
    readonly LinearGradientBrush deviceMetal = new(MetalTop, MetalBottom, 90);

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
            // Comme sur Mac : ouvert, l'appareil passe du métal au bleu, sur le rond gris.
            var duration = TimeSpan.FromSeconds(0.2);
            deviceMetal.GradientStops[0].BeginAnimation(GradientStop.ColorProperty, new ColorAnimation(value ? SelectedBlue : MetalTop, duration));
            deviceMetal.GradientStops[1].BeginAnimation(GradientStop.ColorProperty,
                new ColorAnimation(value ? Color.FromArgb(0xB3, 0x0A, 0x84, 0xFF) : MetalBottom, duration));
            VolumeBadge.BeginAnimation(OpacityProperty, new DoubleAnimation(value ? 1 : 0, duration));
        }
    }

    void OnVolumeToggle(object sender, RoutedEventArgs e) => VolumeToggled?.Invoke();

    /// Clic sur le bouton ⏲ : l'app affiche la page Minuteur.
    public event Action? TimerRequested;
    void OnTimer(object sender, RoutedEventArgs e) => TimerRequested?.Invoke();

    /// Décompte en cours : le bouton ⏲ passe à l'orange.
    public bool TimerRunning
    {
        set => TimerGlyph.Stroke = value ? TimerOrange : TimerSilver;
    }

    static readonly Brush TimerOrange = new SolidColorBrush(Color.FromRgb(0xFF, 0x9F, 0x0A));
    static readonly Brush TimerSilver = new SolidColorBrush(Color.FromRgb(0xD9, 0xD9, 0xD9));

    /// Fondu d'entrée ou de sortie ; un élément effacé ne prend plus de place ni de clics.
    static void Fade(UIElement element, bool show, double seconds, Visibility gone = Visibility.Collapsed)
    {
        // Animations réduites : pas de mouvement, mais un court fondu plutôt qu'un saut.
        var fade = new DoubleAnimation(show ? 1 : 0,
            TimeSpan.FromSeconds(SystemParameters.ClientAreaAnimation ? seconds : Math.Min(seconds, 0.15)));
        if (show) element.Visibility = Visibility.Visible;
        // Revenu entre-temps (nouveau fondu d'entrée) : l'opacité n'est plus à 0, on le laisse.
        else fade.Completed += (_, _) => { if (element.Opacity == 0) element.Visibility = gone; };
        element.BeginAnimation(OpacityProperty, fade);
    }

    /// Style de couleur choisi dans les réglages : égaliseur blanc et pochette en noir et blanc en Monochrome.
    public MusicColorStyle ColorStyle
    {
        set
        {
            if (value == style) return;
            style = value;
            artwork.SetMonochrome(value == MusicColorStyle.Monochrome);
            RefreshAccent(media.Track?.Accent);
        }
    }

    /// Icône de la sortie en cours, bouton de sortie s'il y a le choix, liste à jour, et niveau.
    void RefreshOutput()
    {
        var devices = AudioOutput.Devices();
        var current = AudioOutput.DefaultDeviceId();
        var isHeadphones = devices.FirstOrDefault(d => d.Id == current)?.IsHeadphones ?? false;
        // Le bouton du lecteur montre l'appareil, comme sur Mac : l'ordinateur, ou le casque.
        LaptopIcon.Visibility = isHeadphones ? Visibility.Collapsed : Visibility.Visible;
        HeadphonesIcon.Visibility = isHeadphones ? Visibility.Visible : Visibility.Collapsed;
        OutputGlyph.Text = GlyphOf(devices.FirstOrDefault(d => d.Id == current)?.IsHeadphones ?? false);
        OutputButton.Visibility = devices.Count > 0 ? Visibility.Visible : Visibility.Collapsed;
        // Mêmes sorties qu'affichées (on vient d'en choisir une) : seule la coche bouge, les pastilles
        // restent en place avec leur lumière. Sinon la liste est refaite, sauf pendant qu'elle s'efface.
        if (OutputList.ItemsSource is List<OutputChoice> shown && shown.Select(c => c.Id).SequenceEqual(devices.Select(d => d.Id)))
            foreach (var choice in shown) choice.IsCurrent = choice.Id == current;
        else if (showsOutputs || !OutputsPanel.IsVisible)
            OutputList.ItemsSource = devices.Select(d => OutputChoice.Of(d, d.Id == current)).ToList();
        // Plus aucune sortie : plus rien à montrer. Avec une seule, la liste reste ouvrable.
        if (devices.Count == 0) ShowOutputs(false);
        // Une sortie de plus ou de moins pendant que la liste est là : le cadre et l'île suivent.
        else if (showsOutputs && OutputsPanel.Height != ListHeight)
        {
            OutputsPanel.Height = ListHeight;
            ResizeStage(ListHeight, 0.3);
            ContentHeightChanged?.Invoke(ListHeight - playerHeight);
        }
        RefreshVolume();
    }

    // Casque ou haut-parleur (Segoe Fluent Icons).
    static string GlyphOf(bool isHeadphones) => isHeadphones ? "" : "";

    /// Une sortie dans la liste : titre et carte son sur deux lignes, cochée si c'est la sortie active.
    /// La coche change sur place (IsCurrent prévient l'affichage).
    sealed class OutputChoice(string id, string name, string title, string? detail, string glyph, bool isCurrent)
        : System.ComponentModel.INotifyPropertyChanged
    {
        public string Id => id;
        public string Name => name;
        public string Title => title;
        public string? Detail => detail;
        public string Glyph => glyph;

        public bool IsCurrent
        {
            get => isCurrent;
            set
            {
                if (isCurrent == value) return;
                isCurrent = value;
                PropertyChanged?.Invoke(this, new(nameof(IsCurrent)));
            }
        }

        public event System.ComponentModel.PropertyChangedEventHandler? PropertyChanged;

        public static OutputChoice Of(AudioDevice device, bool isCurrent)
        {
            var (title, detail) = AudioOutputLabel.Split(device.Name);
            return new(device.Id, device.Name, title, detail, GlyphOf(device.IsHeadphones), isCurrent);
        }
    }

    void RefreshVolume()
    {
        smoothVolume.Update(AudioOutput.GetVolume() ?? 0, draggedVolume, DateTime.Now);
        VolumeFill.Width = VolumeBar.ActualWidth * smoothVolume.Shown;
    }

    // Le volume change pendant le glissement, pour entendre le résultat.
    void OnVolumeDown(object sender, MouseButtonEventArgs e)
    {
        if (AudioOutput.GetVolume() is null || VolumeBar.ActualWidth <= 0) return;
        VolumeBar.CaptureMouse();
        RefreshVolumeThickness();
        SetVolumeAt(e);
    }

    void OnVolumeReleased(object sender, MouseEventArgs e)
    {
        draggedVolume = null;
        RefreshVolumeThickness();
    }

    void OnVolumeHover(object sender, MouseEventArgs e) => RefreshVolumeThickness();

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

    /// Seul le haut du lecteur (pochette, titre, barre de progression) mène à la fenêtre qui joue :
    /// sous la barre, les commandes et le fond autour ne font rien.
    /// Île ouverte agrandie ou rétrécie : la hauteur en plus ou en moins se partage entre les deux
    /// espaces qui séparent les lignes, et les commandes s'écartent ou se resserrent avec la largeur.
    public void FitTo(Size2 openSize)
    {
        var gap = Math.Max(2, 12 + (openSize.Height - IslandModel.OpenHeight) / 2);
        ProgressRow.Margin = ControlsRow.Margin = new Thickness(0, gap, 0, 0);
        var spacing = Math.Clamp(36 + (openSize.Width - IslandModel.OpenWidth) / 4, 14, 60);
        PlayPauseButton.Margin = new Thickness(spacing, 0, spacing, 0);
    }

    public bool IsAboveControls => PlayerArea.IsVisible && Mouse.GetPosition(ProgressBar).Y < ProgressBar.ActualHeight;

    void SetVolumeAt(MouseEventArgs e)
    {
        var fraction = Math.Clamp(e.GetPosition(VolumeBar).X / VolumeBar.ActualWidth, 0, 1);
        draggedVolume = fraction;
        AudioOutput.SetVolume((float)fraction);
    }

    void OnOutputsToggle(object sender, RoutedEventArgs e) => ShowOutputs(!showsOutputs);

    /// Écart de hauteur entre la liste des sorties et le lecteur (0 au retour) : l'app le passe à
    /// l'île, qui grandit ou rapetisse d'autant avec son ressort.
    public event Action<double>? ContentHeightChanged;

    // Une pastille de 40 et son espace de 6 ; l'île grandit jusqu'à six (fenêtre de 420), la liste défile au-delà.
    const double RowHeight = 46;
    const int VisibleRows = 6;
    // + 2 : marge du haut de la liste (place pour une pastille qui grossit).
    double ListHeight => Math.Min(OutputList.Items.Count, VisibleRows) * RowHeight + 2;

    static bool Animated => SystemParameters.ClientAreaAnimation;
    static Duration Seconds(double seconds) => TimeSpan.FromSeconds(Animated ? seconds : 0);
    static CubicEase EaseOut => new() { EasingMode = EasingMode.EaseOut };

    /// Le lecteur glisse vers le haut en se floutant pendant que les pastilles arrivent une à une ;
    /// le cadre commun et l'île prennent la hauteur de la liste. Retour à l'inverse, plus vite.
    void ShowOutputs(bool show)
    {
        if (show == showsOutputs) return;
        if (show)
        {
            // Liste à jour avant de l'afficher ; une seule sortie restante : rien à montrer.
            RefreshOutput();
            if (OutputButton.Visibility != Visibility.Visible) return;
            // Mesurée avant que le cadre ne rétrécisse : c'est la hauteur à retrouver au retour.
            // Rouverte pendant le retour : le lecteur est encore étiré par le cadre, on garde l'ancienne mesure.
            if (!Stage.HasAnimatedProperties) playerHeight = PlayerArea.ActualHeight;
        }
        showsOutputs = show;
        // Rond blanc, icône noire : le bouton est « allumé » tant que la liste est là, comme sur iPhone.
        OutputBadge.Background = show ? Brushes.White : Brushes.Transparent;
        OutputGlyph.Foreground = show ? Brushes.Black : Brushes.White;

        SlidePlayer(away: show);
        if (show)
        {
            OutputsPanel.Height = ListHeight;
            OutputsPanel.ScrollToTop();
            ((ScaleTransform)OutputsPanel.RenderTransform).BeginAnimation(ScaleTransform.ScaleXProperty, null);
            ((ScaleTransform)OutputsPanel.RenderTransform).BeginAnimation(ScaleTransform.ScaleYProperty, null);
            Fade(OutputsPanel, true, 0);
            RevealRows();
            ResizeStage(ListHeight, 0.4);
            ContentHeightChanged?.Invoke(ListHeight - playerHeight);
        }
        else
        {
            Fade(OutputsPanel, false, 0.14);
            var shrink = new DoubleAnimation(0.96, Seconds(0.14)) { EasingFunction = EaseOut };
            ((ScaleTransform)OutputsPanel.RenderTransform).BeginAnimation(ScaleTransform.ScaleXProperty, shrink);
            ((ScaleTransform)OutputsPanel.RenderTransform).BeginAnimation(ScaleTransform.ScaleYProperty, shrink);
            ResizeStage(playerHeight, 0.28);
            ContentHeightChanged?.Invoke(0);
        }
    }

    readonly BlurEffect playerBlur = new() { Radius = 0 };
    double playerHeight;

    /// Lecteur qui s'en va (vers le haut, flou, effacé) ou qui revient (net, à sa place).
    void SlidePlayer(bool away)
    {
        var duration = Seconds(away ? 0.18 : 0.26);
        ((TranslateTransform)PlayerArea.RenderTransform).BeginAnimation(TranslateTransform.YProperty,
            new DoubleAnimation(away && Animated ? -10 : 0, duration) { EasingFunction = EaseOut });
        if (Animated)
        {
            PlayerArea.Effect = playerBlur;
            var blur = new DoubleAnimation(away ? 8 : 0, duration);
            // Revenu net : plus d'effet, le texte retrouve son lissage normal.
            if (!away) blur.Completed += (_, _) => { if (!showsOutputs) PlayerArea.Effect = null; };
            playerBlur.BeginAnimation(BlurEffect.RadiusProperty, blur);
        }
        // Animations coupées entre-temps : le lecteur ne doit pas rester flou.
        else if (!away)
        {
            PlayerArea.Effect = null;
        }
        // Caché mais pas replié : le lecteur garde sa taille pour le retour.
        Fade(PlayerArea, !away, away ? 0.18 : 0.26, Visibility.Hidden);
    }

    /// Les pastilles apparaissent l'une après l'autre en grandissant avec un petit rebond.
    void RevealRows()
    {
        if (!Animated) return;
        OutputList.UpdateLayout();
        for (var i = 0; i < OutputList.Items.Count; i++)
        {
            if (OutputList.ItemContainerGenerator.ContainerFromIndex(i) is not UIElement row) continue;
            var begin = TimeSpan.FromSeconds(0.06 + 0.045 * i);
            var scale = new ScaleTransform(0.9, 0.9);
            row.RenderTransformOrigin = new Point(0.5, 0.5);
            row.RenderTransform = scale;
            // Invisible jusqu'à son tour, sinon elle apparaîtrait avant de s'animer.
            row.Opacity = 0;
            row.BeginAnimation(OpacityProperty, new DoubleAnimation(0, 1, TimeSpan.FromSeconds(0.2)) { BeginTime = begin });
            var grow = new DoubleAnimation(0.9, 1, TimeSpan.FromSeconds(0.38))
            {
                BeginTime = begin,
                EasingFunction = new BackEase { EasingMode = EasingMode.EaseOut, Amplitude = 0.4 },
            };
            scale.BeginAnimation(ScaleTransform.ScaleXProperty, grow);
            scale.BeginAnimation(ScaleTransform.ScaleYProperty, grow);
        }
    }

    /// Hauteur du cadre commun, de sa hauteur actuelle à `to`, au rythme de l'île. Revenu au lecteur,
    /// le cadre suit de nouveau son contenu.
    void ResizeStage(double to, double seconds)
    {
        var resize = new DoubleAnimation(Stage.ActualHeight, to, Seconds(seconds)) { EasingFunction = EaseOut };
        if (!showsOutputs)
            resize.Completed += (_, _) =>
            {
                if (showsOutputs) return;
                Stage.BeginAnimation(HeightProperty, null);
                Stage.Height = double.NaN;
            };
        Stage.BeginAnimation(HeightProperty, resize);
    }

    /// Choisir une sortie en fait celle de Windows ; la liste reste là et la coche passe sur la
    /// nouvelle sortie. On revient au lecteur avec le bouton de sortie, ou en quittant l'île.
    void OnOutputChosen(object sender, RoutedEventArgs e)
    {
        if (((FrameworkElement)sender).DataContext is OutputChoice { IsCurrent: false } choice)
            AudioOutput.SetDefault(choice.Id);
    }

    void Refresh()
    {
        var track = media.Track;
        TitleText.Text = track?.Title ?? "";
        ArtistText.Text = track?.Artist ?? "";
        artwork.SetImage(track?.Artwork, track?.ArtworkIsSiteIcon ?? false);
        artwork.SetPaused(!media.IsPlaying);
        ShowPlaying(media.IsPlaying);
        RefreshSkipButtons();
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

    /// L'égaliseur et la barre de progression prennent la couleur de la pochette, comme chez Sami ;
    /// la barre du volume reste blanche : elle règle la sortie, pas le morceau.
    void RefreshAccent((byte R, byte G, byte B)? accent)
    {
        // Monochrome : tout reste blanc.
        if (style == MusicColorStyle.Monochrome) accent = null;
        if (accent == shownAccent) return;
        shownAccent = accent;
        Brush brush = Brushes.White;
        if (accent is { } c)
        {
            brush = new SolidColorBrush(Color.FromRgb(c.R, c.G, c.B));
            brush.Freeze();
        }
        equalizer.Color = brush;
        ProgressFill.Background = brush;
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

        Thicken(ProgressBar, ProgressTrack, ProgressFill, ref barThickness);
    }

    /// Même chose pour le volume : les haut-parleurs passent en blanc pendant le glissement.
    void RefreshVolumeThickness()
    {
        var dragging = VolumeBar.IsMouseCaptured;
        foreach (var icon in new[] { VolumeLowIcon, VolumeHighIcon })
            icon.Foreground = dragging ? Brushes.White : VolumeIconGray;
        Thicken(VolumeBar, VolumeTrack, VolumeFill, ref volumeThickness);
    }

    static readonly Brush VolumeIconGray = new SolidColorBrush(Color.FromRgb(0x99, 0x99, 0x99));

    /// 4 au repos, 6 au survol, 10 pendant le glissement, avec un petit ressort.
    static void Thicken(FrameworkElement bar, Border track, Border fill, ref double current)
    {
        var thickness = bar.IsMouseCaptured ? 10 : bar.IsMouseOver ? 6 : 4;
        if (thickness == current) return;
        current = thickness;
        var grow = new DoubleAnimation(thickness, TimeSpan.FromSeconds(0.35))
        {
            EasingFunction = SystemParameters.ClientAreaAnimation
                ? new BackEase { EasingMode = EasingMode.EaseOut, Amplitude = 0.35 }
                : new CubicEase { EasingMode = EasingMode.EaseOut },
        };
        track.BeginAnimation(HeightProperty, grow);
        fill.BeginAnimation(HeightProperty, grow);
    }

    /// Sans morceau précédent ou suivant (une vidéo seule), le bouton grisé devient −10 s ou +10 s,
    /// si la position est connue ; sinon il reste grisé.
    void RefreshSkipButtons()
    {
        var seekable = media.Progress is { } progress && progress.Duration > TimeSpan.Zero;
        bool backTen = !media.CanSkipPrevious && seekable, forwardTen = !media.CanSkipNext && seekable;
        PreviousButton.IsEnabled = media.CanSkipPrevious || backTen;
        NextButton.IsEnabled = media.CanSkipNext || forwardTen;
        PreviousArrows.Visibility = backTen ? Visibility.Collapsed : Visibility.Visible;
        BackTen.Visibility = backTen ? Visibility.Visible : Visibility.Collapsed;
        NextArrows.Visibility = forwardTen ? Visibility.Collapsed : Visibility.Visible;
        ForwardTen.Visibility = forwardTen ? Visibility.Visible : Visibility.Collapsed;
        AutomationProperties.SetName(PreviousButton, backTen ? "Reculer de 10 secondes" : "Précédent");
        AutomationProperties.SetName(NextButton, forwardTen ? "Avancer de 10 secondes" : "Suivant");
    }

    void SkipBy(double seconds)
    {
        if (media.Progress is not { } progress || progress.Duration <= TimeSpan.Zero) return;
        var now = DateTime.Now;
        var target = progress.SkipTarget(TimeSpan.FromSeconds(seconds), now);
        smoothProgress.Seeked(target / progress.Duration, now);
        _ = media.SeekAsync(target);
    }

    void OnPrevious(object sender, RoutedEventArgs e) { if (media.CanSkipPrevious) _ = media.PreviousAsync(); else SkipBy(-10); }
    void OnPlayPause(object sender, RoutedEventArgs e) => _ = media.PlayPauseAsync();
    void OnNext(object sender, RoutedEventArgs e) { if (media.CanSkipNext) _ = media.NextAsync(); else SkipBy(10); }
}
