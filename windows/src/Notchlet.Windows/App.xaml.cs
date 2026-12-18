using System.Windows;
using Notchlet.Core;
using Notchlet.Windows.Activities;
using Notchlet.Windows.Media;
using Notchlet.Windows.Power;
using Notchlet.Windows.Views;

namespace Notchlet.Windows;

public partial class App : Application
{
    Mutex? singleInstance;
    TrayIcon? tray;
    HotKeys hotKeys = null!;
    SettingsStore store = null!;
    AppSettings settings = new();
    ActivityQueue queue = null!;
    IslandModel model = null!;
    IslandWindow island = null!;
    MediaService media = null!;
    MusicActivity music = null!;
    MusicOpenView musicView = null!;
    BatteryService battery = null!;
    IdleOpenView idleView = null!;
    readonly Countdown countdown = new();
    TimerOpenView timerView = null!;
    readonly System.Windows.Threading.DispatcherTimer timerTick = new() { Interval = TimeSpan.FromSeconds(0.1) };
    // Page Minuteur demandée par le bouton ⏲, tant que l'île reste ouverte.
    bool showsTimerPage;
    // Menu (heure, batterie) choisi d'un glissement à deux doigts pendant qu'un morceau joue.
    bool showsMenuPage;
    // Île refermée sur une de ces pages : la prochaine ouverture revient à la page normale.
    bool leavePage;
    SettingsWindow? settingsWindow;

    // Comme sur Mac : l'alerte reste 3 secondes.
    static readonly TimeSpan BatteryAlertDuration = TimeSpan.FromSeconds(3);
    static readonly System.Windows.Media.Color LowBatteryHalo = System.Windows.Media.Color.FromRgb(0xFF, 0x5A, 0x2D);

    protected override void OnStartup(StartupEventArgs e)
    {
        base.OnStartup(e);

        // Une seule île à la fois, même si on relance l'app.
        singleInstance = new Mutex(true, "Notchlet.Windows.SingleInstance", out var isFirst);
        if (!isFirst)
        {
            Shutdown();
            return;
        }

        store = new SettingsStore(SettingsStore.DefaultPath);
        settings = store.Load();
        ApplyAppearance();
        store.Saved += s =>
        {
            settings = s;
            if (island is null) return;
            UpdateBackdrop();
            ApplyBehavior();
            // Alerte de batterie faible désactivée pendant que le halo est rouge : il redevient gris tout de suite.
            if (!s.LowBatteryAlertEnabled) island.HaloRest = island.HaloGray;
            OnTimerTick();
            UpdateContent();
        };
        // L'app a pu être déplacée depuis l'activation : on remet le bon chemin.
        if (settings.LaunchAtLogin) StartupRegistration.SetEnabled(true);

        queue = new ActivityQueue(new DispatcherScheduler());
        model = new IslandModel(queue);
        island = new IslandWindow(model, () => settings);
        hotKeys = new HotKeys();
        hotKeys.IslandPressed += island.Toggle;
        hotKeys.TimerPressed += () =>
        {
            if (model.State == IslandState.Open && showsTimerPage) { island.Dismiss(); return; }
            // D'abord ouvrir : une page choisie île fermée serait oubliée à l'ouverture (voir UpdateActiveViews).
            if (model.State != IslandState.Open) island.Toggle();
            ShowTimerPage();
        };
        ApplyBehavior();
        island.Show();

        battery = new BatteryService(Dispatcher, () => settings);
        idleView = new IdleOpenView(battery, () => settings);
        // L'île devient une pilule quelques secondes (batterie et pourcentage), et le halo change de
        // couleur : vert le temps de la pilule au branchement ; rouge orangé, jusqu'au branchement, si la batterie est faible.
        battery.Alert += alert =>
        {
            queue.Enqueue(new BatteryAlertActivity(alert, BatteryAlertDuration));
            if (alert is BatteryAlert.Low) island.HaloRest = LowBatteryHalo;
        };
        // Branché (même sans alerte de branchement) : le halo redevient gris.
        battery.Changed += () => { if (battery.IsPluggedIn) island.HaloRest = island.HaloGray; };
        battery.Start();

        media = new MediaService(Dispatcher);
        AudioOutput.StartWatching(Dispatcher);
        music = new MusicActivity();
        musicView = new MusicOpenView(media);
        media.Changed += UpdateContent;
        media.TrackChanged += OnTrackChanged;
        model.Changed += UpdateActiveViews;
        musicView.VolumeToggled += () => model.ShowsVolume = !model.ShowsVolume;
        musicView.ContentHeightChanged += delta => model.ContentHeightDelta = delta;
        // Le lecteur se répartit dans la taille de l'île ouverte.
        model.Changed += () => musicView.FitTo(model.OpenSize);
        // Coin de l'île tiré pendant que les réglages sont ouverts : leurs curseurs de taille suivent.
        model.Changed += () => settingsWindow?.ShowOpenSize(model.OpenSize);
        musicView.FitTo(model.OpenSize);
        // Taille choisie en tirant un coin de l'île ouverte : gardée pour la prochaine fois.
        island.SizeChosen += size => store.Save(settings with { IslandWidth = size.Width, IslandHeight = size.Height });
        // Comme sur iPhone : un clic sur le lecteur ouvre l'app (ou l'onglet) qui joue, et l'île se referme.
        island.Clicked += () =>
        {
            if (!ReferenceEquals(island.OpenContent, musicView) || !musicView.IsAboveControls || media.Track is not { } track) return;
            _ = SourceWindow.ShowAsync(track.SourceAppId, track.Title);
            island.Dismiss();
        };
        // Minuteur : page ouverte par le bouton ⏲ du menu ; le halo se vide pendant le décompte.
        timerView = new TimerOpenView(countdown);
        idleView.TimerRequested += ShowTimerPage;
        // Minuteur lancé : l'île se referme tout de suite, il ne reste que le trait et son halo orange.
        timerView.Started += island.Dismiss;
        countdown.Changed += () => { timerTick.IsEnabled = countdown.IsActive; UpdateContent(); OnTimerTick(); };
        timerTick.Tick += (_, _) => OnTimerTick();
        // Deux doigts vers le bas : du lecteur au menu ; vers le haut : retour au lecteur.
        // Vers le haut, déjà sur le lecteur (ou sans musique) : l'île se referme, si « Balayer pour ouvrir ou fermer ».
        island.Swiped += down =>
        {
            if (!showsTimerPage && media.Track is not null && down != showsMenuPage)
            {
                showsMenuPage = down;
                UpdateContent();
                island.SlideInOpenContent(fromTop: down);
            }
            else if (!down && settings.SwipeToOpen) island.Dismiss();
        };
        // De côté, sur le trait ou sur le lecteur : morceau suivant (doigts vers la gauche) ou précédent.
        island.SwipedSideways += next =>
        {
            if (!settings.SwipeToSkip || media.Track is null) return;
            if (model.State == IslandState.Open && !ReferenceEquals(island.OpenContent, musicView)) return;
            _ = next ? media.NextAsync() : media.PreviousAsync();
        };
        UpdateContent();
        _ = media.StartAsync();

        tray = new TrayIcon(OpenSettings, Quit);
    }

    /// Couleur d'accent en cours (ressource « Accent »), pour ce qui est dessiné par le code.
    internal static System.Windows.Media.Color Accent =>
        ((System.Windows.Media.SolidColorBrush)Current.Resources["Accent"]).Color;

    internal static System.Windows.Media.Color ToColor(string? hex, string fallback)
    {
        var (r, g, b) = HexColor.Parse(hex, fallback);
        return System.Windows.Media.Color.FromRgb(r, g, b);
    }

    /// Couleur d'accent et apparence de l'île, au démarrage et à chaque changement de réglage.
    void ApplyAppearance()
    {
        var accent = ToColor(settings.AccentColor, HexColor.DefaultAccent);
        // Nouvelles brosses : les DynamicResource se mettent à jour d'eux-mêmes.
        Resources["Accent"] = new System.Windows.Media.SolidColorBrush(accent);
        Resources["AccentSoft"] = new System.Windows.Media.SolidColorBrush(System.Windows.Media.Color.FromArgb(0x40, accent.R, accent.G, accent.B));
        var artwork = media?.Track?.Accent is { } c ? System.Windows.Media.Color.FromRgb(c.R, c.G, c.B) : (System.Windows.Media.Color?)null;
        // « Prendre la couleur de la pochette » : sans pochette, la couleur choisie reste.
        var color = settings.IslandColorFollowsArtwork && artwork is { } a ? a : ToColor(settings.IslandColor, HexColor.DefaultIsland);
        island?.SetAppearance(settings.IslandStyle, color, settings.GlassShade, settings.TransparentWhenClosed);
    }

    /// Tailles, écran et raccourcis clavier, au démarrage et à chaque changement de réglage.
    void ApplyBehavior()
    {
        model.OpenSize = new(settings.IslandWidth, settings.IslandHeight);
        model.IdleSize = new(settings.IdleWidth, settings.IdleHeight);
        model.MusicSize = new(settings.MusicWidth, settings.MusicHeight);
        island.Reposition();
        hotKeys.Apply(settings.IslandShortcut, settings.PageShortcutsEnabled);
    }

    /// Activité de fond et contenu de l'île ouverte selon qu'un morceau est en cours.
    void UpdateContent()
    {
        var hasTrack = media.Track is not null;
        // La ligne de volume appartient au lecteur : sans morceau, l'île reprend sa taille normale.
        if (!hasTrack) model.ShowsVolume = false;
        // Pendant un minuteur, l'île fermée reste un trait : seul son halo, orange, fait le tour.
        model.Background = hasTrack ? music : null;
        // La page Minuteur ne s'ouvre que par le bouton ⏲ (pour mettre en pause, ajouter une minute ou arrêter).
        var timerPage = showsTimerPage;
        if (timerPage || showsMenuPage) model.ShowsVolume = false;
        island.OpenContent = timerPage ? timerView : hasTrack && !showsMenuPage ? musicView : idleView;
        // Choix d'un minuteur : l'île reste ouverte jusqu'au lancement ou à un clic en dehors.
        island.StaysOpen = timerPage && !countdown.IsActive;
        idleView.TimerRunning = countdown.IsActive;
        UpdateBackdrop();
        UpdateActiveViews();
    }

    /// Fond de l'île selon le style de couleur : pochette floutée, dégradé de sa couleur la plus
    /// présente, ou noir. Sans musique : gris léger en bas.
    void UpdateBackdrop()
    {
        ApplyAppearance();
        musicView.ColorStyle = settings.MusicColorStyle;
        // Pages du minuteur : fond tout noir (le style « Colorée » n'ajoute aucune teinte au fond).
        if (ReferenceEquals(island.OpenContent, timerView))
        {
            island.SetBackdrop(MusicColorStyle.Colored, null);
            return;
        }
        if (media.Track is not { } track)
        {
            island.SetBackdrop(null, null);
            return;
        }
        var accent = track.Accent is { } c ? System.Windows.Media.Color.FromRgb(c.R, c.G, c.B) : (System.Windows.Media.Color?)null;
        island.SetBackdrop(settings.MusicColorStyle, accent);
    }

    /// Seule la vue affichée se rafraîchit, et seulement quand l'île est ouverte.
    void UpdateActiveViews()
    {
        var isOpen = model.State == IslandState.Open;
        musicView.IsActive = isOpen && ReferenceEquals(island.OpenContent, musicView);
        musicView.ShowsVolume = model.ShowsVolume;
        idleView.IsActive = isOpen && ReferenceEquals(island.OpenContent, idleView);
        timerView.IsActive = isOpen && ReferenceEquals(island.OpenContent, timerView);
        // Île refermée : la prochaine ouverture revient à la page normale. On ne change de page qu'à cette
        // ouverture, sinon le lecteur apparaîtrait pendant que l'île se referme.
        if (!isOpen && (showsTimerPage || showsMenuPage)) leavePage = true;
        if (isOpen && leavePage)
        {
            leavePage = showsTimerPage = showsMenuPage = false;
            UpdateContent();
        }
    }

    void ShowTimerPage()
    {
        showsTimerPage = true;
        UpdateContent();
    }

    /// Halo qui se vide, et fin du décompte : pilule « Terminé », son, retour à la page normale.
    void OnTimerTick()
    {
        var now = DateTime.Now;
        if (countdown.IsFinished(now))
        {
            countdown.Stop();
            showsTimerPage = false;
            queue.Enqueue(new TimerDoneActivity());
            if (settings.TimerSoundEnabled) PlayTimerSound();
            return;
        }
        island.TimerElapsed = countdown.IsActive && settings.TimerHaloEnabled ? countdown.Elapsed(now) : null;
    }

    /// L'alarme de Windows, sinon le son « astérisque ».
    static void PlayTimerSound()
    {
        var alarm = System.IO.Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.Windows), "Media", "Alarm01.wav");
        if (System.IO.File.Exists(alarm)) new System.Media.SoundPlayer(alarm).Play();
        else System.Media.SystemSounds.Asterisk.Play();
    }

    /// Aperçu rapide : l'île s'ouvre quelques secondes quand le morceau change.
    void OnTrackChanged()
    {
        if (settings.QuickPeekEnabled && model.State == IslandState.Closed)
            island.Peek(TimeSpan.FromSeconds(settings.QuickPeekSeconds));
    }

    void OpenSettings()
    {
        if (settingsWindow is null)
        {
            settingsWindow = new SettingsWindow(store, settings);
            settingsWindow.Closed += (_, _) => settingsWindow = null;
            settingsWindow.Show();
        }
        settingsWindow.Activate();
    }

    void Quit()
    {
        tray?.Dispose();
        Shutdown();
    }

    protected override void OnExit(ExitEventArgs e)
    {
        tray?.Dispose();
        hotKeys?.Dispose();
        singleInstance?.Dispose();
        base.OnExit(e);
    }
}
