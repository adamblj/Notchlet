using System.Windows;
using Notchlet.Core;
using Notchlet.Windows.Activities;
using Notchlet.Windows.Media;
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
        store.Saved += s => settings = s;

        queue = new ActivityQueue(new DispatcherScheduler());
        model = new IslandModel(queue);
        island = new IslandWindow(model, () => settings);
        island.Show();

        media = new MediaService(Dispatcher);
        music = new MusicActivity(media);
        musicView = new MusicOpenView(media);
        media.Changed += UpdateContent;
        media.TrackChanged += OnTrackChanged;
        model.Changed += () => musicView.IsActive = model.State == IslandState.Open && media.Track is not null;
        UpdateContent();
        _ = media.StartAsync();

        tray = new TrayIcon(OpenSettings, Quit);
    }

    /// Activité de fond et contenu de l'île ouverte selon qu'un morceau est en cours.
    void UpdateContent()
    {
        var hasTrack = media.Track is not null;
        model.Background = hasTrack ? music : null;
        island.OpenContent = hasTrack ? musicView : null;
    }

    /// Aperçu rapide : l'île s'ouvre quelques secondes quand le morceau change.
    void OnTrackChanged()
    {
        if (settings.QuickPeekEnabled && model.State == IslandState.Closed)
            island.Peek(TimeSpan.FromSeconds(settings.QuickPeekSeconds));
    }

    void OpenSettings()
    {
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
