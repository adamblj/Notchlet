using System.Globalization;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using System.Windows.Media.Animation;
using Notchlet.Core;

namespace Notchlet.Windows;

/// Réglages : chaque changement est enregistré tout de suite.
public partial class SettingsWindow : Window
{
    static readonly CultureInfo French = CultureInfo.GetCultureInfo("fr-FR");

    readonly SettingsStore store;
    // Vrai dès avant InitializeComponent : les curseurs y lèvent ValueChanged en recevant
    // leurs bornes, et il ne faut pas enregistrer ces valeurs à moitié chargées.
    bool isLoading = true;
    // Couleurs choisies au nuancier : aucune case de la fenêtre ne les garde.
    string accentHex, islandColorHex;

    internal SettingsWindow(SettingsStore store, AppSettings settings)
    {
        InitializeComponent();
        this.store = store;

        HoverDelay.Value = settings.HoverDelaySeconds;
        LaunchAtLogin.IsChecked = settings.LaunchAtLogin;
        TransparentWhenClosed.IsChecked = settings.TransparentWhenClosed;
        IslandBlack.IsChecked = settings.IslandStyle == IslandStyle.Black;
        IslandSolid.IsChecked = settings.IslandStyle == IslandStyle.Solid;
        IslandNeon.IsChecked = settings.IslandStyle == IslandStyle.Neon;
        IslandRainbow.IsChecked = settings.IslandStyle == IslandStyle.Rainbow;
        IslandGlass.IsChecked = settings.IslandStyle == IslandStyle.Glass;
        ColorFollowsArtwork.IsChecked = settings.IslandColorFollowsArtwork;
        GlassShade.Value = settings.GlassShade;
        accentHex = settings.AccentColor;
        islandColorHex = settings.IslandColor;
        TimerSound.IsChecked = settings.TimerSoundEnabled;
        TimerHalo.IsChecked = settings.TimerHaloEnabled;
        StyleColored.IsChecked = settings.MusicColorStyle == MusicColorStyle.Colored;
        StyleGradient.IsChecked = settings.MusicColorStyle == MusicColorStyle.Gradient;
        StyleMonochrome.IsChecked = settings.MusicColorStyle == MusicColorStyle.Monochrome;
        QuickPeek.IsChecked = settings.QuickPeekEnabled;
        QuickPeekSeconds.Value = settings.QuickPeekSeconds;
        ChargeAlert.IsChecked = settings.ChargeAlertEnabled;
        LowBatteryAlert.IsChecked = settings.LowBatteryAlertEnabled;
        Threshold.Value = settings.LowBatteryThreshold;
        ExpandOnHover.IsChecked = settings.ExpandOnHover;
        ShortcutNone.IsChecked = settings.IslandShortcut == IslandShortcut.None;
        ShortcutCtrlAltN.IsChecked = settings.IslandShortcut == IslandShortcut.CtrlAltN;
        ShortcutAltWinN.IsChecked = settings.IslandShortcut == IslandShortcut.AltWinN;
        ShortcutCtrlAltSpace.IsChecked = settings.IslandShortcut == IslandShortcut.CtrlAltSpace;
        PageShortcuts.IsChecked = settings.PageShortcutsEnabled;
        HideInFullscreen.IsChecked = settings.HideInFullscreen;
        FillDisplays(settings.Display);
        NaturalMovement.IsChecked = settings.NaturalMovement;
        SwipeToOpen.IsChecked = settings.SwipeToOpen;
        SwipeToSkip.IsChecked = settings.SwipeToSkip;
        IdleWidth.Value = settings.IdleWidth;
        IdleHeight.Value = settings.IdleHeight;
        MusicWidth.Value = settings.MusicWidth;
        MusicHeight.Value = settings.MusicHeight;
        OpenWidth.Value = settings.IslandWidth;
        OpenHeight.Value = settings.IslandHeight;
        isLoading = false;
        RefreshLabels();
        ShowPage(Sidebar.Children.OfType<RadioButton>().First());
    }

    void OnPage(object sender, RoutedEventArgs e) => ShowPage((RadioButton)sender);

    /// Une rubrique de la barre latérale : son Uid nomme la page, son Tag le titre, son icône sert d'en-tête.
    void ShowPage(RadioButton item)
    {
        foreach (StackPanel page in PageHost.Children)
            page.Visibility = page.Name == item.Uid ? Visibility.Visible : Visibility.Collapsed;
        var icon = (Border)item.Content;
        HeaderIcon.Background = icon.Background;
        HeaderGlyph.Text = ((TextBlock)icon.Child).Text;
        HeaderTitle.Text = (string)item.Tag;
        PageScroll.ScrollToTop();
    }

    IslandStyle ChosenIslandStyle =>
        IslandSolid.IsChecked == true ? IslandStyle.Solid
        : IslandNeon.IsChecked == true ? IslandStyle.Neon
        : IslandRainbow.IsChecked == true ? IslandStyle.Rainbow
        : IslandGlass.IsChecked == true ? IslandStyle.Glass
        : IslandStyle.Black;

    void OnChanged(object sender, RoutedEventArgs e)
    {
        if (isLoading) return;
        if (sender is CheckBox toggle) AnimateToggle(toggle);
        RefreshLabels();

        // Repart des réglages enregistrés : ceux qui ne sont pas dans cette fenêtre (zoom de l'île) restent.
        var settings = store.Load() with
        {
            HoverDelaySeconds = Math.Round(HoverDelay.Value, 1),
            LaunchAtLogin = LaunchAtLogin.IsChecked == true,
            TransparentWhenClosed = TransparentWhenClosed.IsChecked == true,
            IslandStyle = ChosenIslandStyle,
            IslandColor = islandColorHex,
            IslandColorFollowsArtwork = ColorFollowsArtwork.IsChecked == true,
            GlassShade = Math.Round(GlassShade.Value, 2),
            AccentColor = accentHex,
            TimerSoundEnabled = TimerSound.IsChecked == true,
            TimerHaloEnabled = TimerHalo.IsChecked == true,
            MusicColorStyle = StyleColored.IsChecked == true ? MusicColorStyle.Colored
                : StyleGradient.IsChecked == true ? MusicColorStyle.Gradient
                : StyleMonochrome.IsChecked == true ? MusicColorStyle.Monochrome
                : MusicColorStyle.Gradient,
            QuickPeekEnabled = QuickPeek.IsChecked == true,
            QuickPeekSeconds = QuickPeekSeconds.Value,
            ChargeAlertEnabled = ChargeAlert.IsChecked == true,
            LowBatteryAlertEnabled = LowBatteryAlert.IsChecked == true,
            LowBatteryThreshold = (int)Threshold.Value,
            ExpandOnHover = ExpandOnHover.IsChecked == true,
            IslandShortcut = ShortcutCtrlAltN.IsChecked == true ? IslandShortcut.CtrlAltN
                : ShortcutAltWinN.IsChecked == true ? IslandShortcut.AltWinN
                : ShortcutCtrlAltSpace.IsChecked == true ? IslandShortcut.CtrlAltSpace
                : IslandShortcut.None,
            PageShortcutsEnabled = PageShortcuts.IsChecked == true,
            HideInFullscreen = HideInFullscreen.IsChecked == true,
            Display = DisplayTiles.Children.OfType<RadioButton>().FirstOrDefault(t => t.IsChecked == true)?.Tag as string ?? "",
            NaturalMovement = NaturalMovement.IsChecked == true,
            SwipeToOpen = SwipeToOpen.IsChecked == true,
            SwipeToSkip = SwipeToSkip.IsChecked == true,
            IdleWidth = IdleWidth.Value,
            IdleHeight = IdleHeight.Value,
            MusicWidth = MusicWidth.Value,
            MusicHeight = MusicHeight.Value,
        };
        // La taille de l'île ouverte se règle aussi en tirant un coin : on ne l'écrit que si ses curseurs ont bougé.
        if (ReferenceEquals(sender, OpenWidth) || ReferenceEquals(sender, OpenHeight))
            settings = settings with { IslandWidth = OpenWidth.Value, IslandHeight = OpenHeight.Value };
        if (ReferenceEquals(sender, LaunchAtLogin)) StartupRegistration.SetEnabled(settings.LaunchAtLogin);
        store.Save(settings);
    }

    // Le XAML relie les événements d'un contrôle de cette assemblée par réflexion, sans accepter un
    // gestionnaire plus général : les curseurs ont donc le leur.
    void OnSliderChanged(object sender, RoutedPropertyChangedEventArgs<double> e) => OnChanged(sender, e);

    /// Le gabarit a déjà posé le bouton à sa nouvelle place : il repart de l'ancienne avec un petit ressort,
    /// et la couleur d'accent apparaît ou s'efface en fondu.
    static void AnimateToggle(CheckBox toggle)
    {
        if (toggle.Template.FindName("Knob", toggle) is not Grid knob || toggle.Template.FindName("On", toggle) is not Border on) return;
        var isOn = toggle.IsChecked == true;
        // Le gabarit partage une transformation figée : chaque interrupteur reçoit la sienne, animable.
        if (knob.RenderTransform.IsFrozen) knob.RenderTransform = knob.RenderTransform.Clone();
        var move = (TranslateTransform)((TransformGroup)knob.RenderTransform).Children[1];
        var spring = new BackEase { EasingMode = EasingMode.EaseOut, Amplitude = 0.35 };
        move.BeginAnimation(TranslateTransform.XProperty,
            new DoubleAnimation(isOn ? -18 : 18, 0, TimeSpan.FromSeconds(0.32)) { EasingFunction = spring, FillBehavior = FillBehavior.Stop });
        on.BeginAnimation(OpacityProperty,
            new DoubleAnimation(isOn ? 0 : 1, isOn ? 1 : 0, TimeSpan.FromSeconds(0.22)) { FillBehavior = FillBehavior.Stop });
    }

    /// « Automatique », puis un choix par écran branché (Tag : nom Windows de l'écran). Un écran choisi puis débranché
    /// reste proposé, comme chez Sami : l'île y reviendra quand il sera rebranché.
    void FillDisplays(string chosen)
    {
        var screens = System.Windows.Forms.Screen.AllScreens;
        RadioButton Tile(string label, string tag) => new()
        {
            Style = (Style)FindResource("Segment"), Content = label, Tag = tag, IsChecked = tag == chosen,
        };
        DisplayTiles.Children.Add(Tile("Automatique", ""));
        for (var i = 0; i < screens.Length; i++)
            DisplayTiles.Children.Add(Tile(screens[i].Primary ? $"Écran {i + 1} (principal)" : $"Écran {i + 1}", screens[i].DeviceName));
        if (chosen != "" && screens.All(s => s.DeviceName != chosen)) DisplayTiles.Children.Add(Tile("Écran débranché", chosen));
        foreach (RadioButton tile in DisplayTiles.Children) tile.Click += OnChanged;
        DisplayTiles.Columns = Math.Min(4, DisplayTiles.Children.Count);
    }

    /// L'île ouverte change de taille (coin tiré) : ses curseurs suivent en direct, sans rien enregistrer
    /// (l'île enregistre elle-même la taille à la fin du geste).
    internal void ShowOpenSize(Size2 size)
    {
        isLoading = true;
        OpenWidth.Value = Math.Round(size.Width);
        OpenHeight.Value = Math.Round(size.Height);
        isLoading = false;
        RefreshLabels();
    }

    void OnResetIdle(object sender, RoutedEventArgs e)
    {
        IdleWidth.Value = IslandModel.CompactWidth;
        IdleHeight.Value = IslandModel.CompactHeight;
    }

    void OnResetMusic(object sender, RoutedEventArgs e)
    {
        MusicWidth.Value = IslandModel.CompactWidthWithMusic;
        MusicHeight.Value = IslandModel.CompactHeight;
    }

    void OnResetOpen(object sender, RoutedEventArgs e)
    {
        OpenWidth.Value = IslandModel.OpenWidth;
        OpenHeight.Value = IslandModel.OpenHeight;
    }

    /// Tuile d'un préréglage : son nom (Tag) donne sa couleur.
    void OnAccentPreset(object sender, RoutedEventArgs e)
    {
        var name = (string)((RadioButton)sender).Tag;
        accentHex = HexColor.AccentPresets.First(p => p.Name == name).Hex;
        OnChanged(sender, e);
    }

    /// « Autre » et la pastille ouvrent le nuancier, qui part de la couleur actuelle.
    void OnPickAccent(object sender, RoutedEventArgs e)
    {
        if (PickColor(accentHex, HexColor.DefaultAccent) is { } hex) accentHex = hex;
        OnChanged(sender, e);
    }

    void OnPickIslandColor(object sender, RoutedEventArgs e)
    {
        if (PickColor(islandColorHex, HexColor.DefaultIsland) is not { } hex) return;
        islandColorHex = hex;
        OnChanged(sender, e);
    }

    /// Nuancier de Windows ; null si on l'a fermé sans choisir.
    static string? PickColor(string hex, string fallback)
    {
        var (r, g, b) = HexColor.Parse(hex, fallback);
        using var dialog = new System.Windows.Forms.ColorDialog { Color = System.Drawing.Color.FromArgb(r, g, b), FullOpen = true };
        if (dialog.ShowDialog() != System.Windows.Forms.DialogResult.OK) return null;
        return HexColor.Format(dialog.Color.R, dialog.Color.G, dialog.Color.B);
    }

    void RefreshLabels()
    {
        if (Threshold is null) return;
        HoverDelayValue.Text = Seconds(HoverDelay.Value);
        QuickPeekValue.Text = Seconds(QuickPeekSeconds.Value);
        ThresholdValue.Text = $"{Threshold.Value:0} %";
        GlassShadeValue.Text = $"{GlassShade.Value * 100:0} %";
        QuickPeekSeconds.IsEnabled = QuickPeek.IsChecked == true;
        Threshold.IsEnabled = LowBatteryAlert.IsChecked == true;

        // Survol et balayage sont les seuls moyens d'ouvrir l'île à la souris : on garde l'un des deux, comme chez Sami.
        var hover = ExpandOnHover.IsChecked == true;
        var swipe = SwipeToOpen.IsChecked == true;
        ExpandOnHover.IsEnabled = !(hover && !swipe);
        SwipeToOpen.IsEnabled = !(swipe && !hover);
        HoverDelayRow.Visibility = hover ? Visibility.Visible : Visibility.Collapsed;
        ShowSize(IdleWidth, IdleHeight, IdleWidthValue, IdleHeightValue, IdleReset, IdleDefault, IslandModel.CompactWidth, IslandModel.CompactHeight);
        ShowSize(MusicWidth, MusicHeight, MusicWidthValue, MusicHeightValue, MusicReset, MusicDefault, IslandModel.CompactWidthWithMusic, IslandModel.CompactHeight);
        ShowSize(OpenWidth, OpenHeight, OpenWidthValue, OpenHeightValue, OpenReset, OpenDefault, IslandModel.OpenWidth, IslandModel.OpenHeight);

        // Comme chez Sami : la couleur pour Couleur et Néon, l'opacité pour Verre.
        var style = ChosenIslandStyle;
        IslandColorRows.Visibility = style is IslandStyle.Solid or IslandStyle.Neon ? Visibility.Visible : Visibility.Collapsed;
        GlassRow.Visibility = style == IslandStyle.Glass ? Visibility.Visible : Visibility.Collapsed;
        IslandColorButton.IsEnabled = ColorFollowsArtwork.IsChecked != true;
        var island = App.ToColor(islandColorHex, HexColor.DefaultIsland);
        IslandColorButton.Background = new SolidColorBrush(island);
        SolidPreviewStop.Color = NeonPreviewGlow.Color = island;
        NeonPreview.BorderBrush = new SolidColorBrush(island);

        // La tuile du préréglage choisi, sinon « Autre ».
        var accent = App.ToColor(accentHex, HexColor.DefaultAccent);
        AccentButton.Background = AccentCustomDot.Fill = new SolidColorBrush(accent);
        var preset = HexColor.AccentPresets.FirstOrDefault(p => string.Equals(p.Hex, accentHex, StringComparison.OrdinalIgnoreCase)).Name ?? "Autre";
        foreach (RadioButton tile in AccentTiles.Children) tile.IsChecked = (string)tile.Tag == preset;
    }

    /// Valeurs des curseurs de taille, et « Rétablir » seulement quand la taille n'est plus celle par défaut.
    static void ShowSize(Slider width, Slider height, TextBlock widthValue, TextBlock heightValue, FrameworkElement reset,
        TextBlock defaultText, double defaultWidth, double defaultHeight)
    {
        widthValue.Text = $"{width.Value:0} pt";
        heightValue.Text = $"{height.Value:0} pt";
        reset.Visibility = width.Value != defaultWidth || height.Value != defaultHeight ? Visibility.Visible : Visibility.Collapsed;
        defaultText.Text = $"Par défaut : {defaultWidth:0} × {defaultHeight:0} pt";
    }

    static string Seconds(double value) => value.ToString("0.#", French) + " s";
}
