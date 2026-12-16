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
    SettingsWindow? settingsWindow;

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
        store.Saved += s =>
        {
            settings = s;
            if (island is not null) UpdateBackdrop();
        };
        // L'app a pu être déplacée depuis l'activation : on remet le bon chemin.
        if (settings.LaunchAtLogin) StartupRegistration.SetEnabled(true);

        queue = new ActivityQueue(new DispatcherScheduler());
        model = new IslandModel(queue);
        island = new IslandWindow(model, () => settings);
        island.Show();

        battery = new BatteryService(Dispatcher, () => settings);
        idleView = new IdleOpenView(battery, () => settings);
        battery.Alert += alert => queue.Enqueue(
            new BatteryAlertActivity(alert, TimeSpan.FromSeconds(settings.BatteryAlertSeconds)));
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
        // Comme sur iPhone : un clic sur le lecteur ouvre l'app (ou l'onglet) qui joue, et l'île se referme.
        island.Clicked += () =>
        {
            if (!ReferenceEquals(island.OpenContent, musicView) || media.Track is not { } track) return;
            _ = SourceWindow.ShowAsync(track.SourceAppId, track.Title);
            island.Dismiss();
        };
        UpdateContent();
        _ = media.StartAsync();

        tray = new TrayIcon(OpenSettings, Quit);
    }

    /// Activité de fond et contenu de l'île ouverte selon qu'un morceau est en cours.
    void UpdateContent()
    {
        var hasTrack = media.Track is not null;
        // La ligne de volume appartient au lecteur : sans morceau, l'île reprend sa taille normale.
        if (!hasTrack) model.ShowsVolume = false;
        model.Background = hasTrack ? music : null;
        island.OpenContent = hasTrack ? musicView : idleView;
        UpdateBackdrop();
        UpdateActiveViews();
    }

    /// Fond de l'île selon le style de couleur : pochette floutée, dégradé de sa couleur la plus
    /// présente, ou noir. Sans musique : gris léger en bas.
    void UpdateBackdrop()
    {
        musicView.ColorStyle = settings.MusicColorStyle;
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
        singleInstance?.Dispose();
        base.OnExit(e);
    }
}
