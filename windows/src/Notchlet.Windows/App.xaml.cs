using System.Windows;
using Notchlet.Core;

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

        tray = new TrayIcon(OpenSettings, Quit);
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
