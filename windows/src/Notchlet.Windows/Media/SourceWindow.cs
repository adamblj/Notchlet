using System.Diagnostics;
using System.IO;
using System.Windows.Automation;
using Notchlet.Core;

namespace Notchlet.Windows.Media;

/// Met au premier plan l'app qui joue, comme un toucher sur l'île de l'iPhone ouvre l'app.
/// Dans un navigateur, affiche aussi l'onglet qui joue.
static class SourceWindow
{
    /// `appId` : identifiant d'app donné par Windows (« Chrome », « Spotify.exe », ou celui d'une app du Store).
    public static Task ShowAsync(string appId, string mediaTitle) => Task.Run(() =>
    {
        try
        {
            if (!ShowWindow(appId, mediaTitle) && appId.Contains('!'))
                // App du Store : Windows ramène sa fenêtre si elle est déjà ouverte.
                Process.Start("explorer.exe", $"shell:AppsFolder\\{appId}");
        }
        catch (Exception)
        {
            // Fenêtre fermée entre-temps, ou accessibilité indisponible : le clic ne fait rien.
        }
    });

    static bool ShowWindow(string appId, string mediaTitle)
    {
        var windows = AutomationElement.RootElement.FindAll(TreeScope.Children,
            new PropertyCondition(AutomationElement.ControlTypeProperty, ControlType.Window));
        var list = windows.Cast<AutomationElement>().ToList();

        // 1. Une fenêtre dont le titre est celui du média : l'onglet qui joue est déjà affiché.
        if (list.FirstOrDefault(w => SiteIcon.WindowTitleMatches(w.Current.Name, mediaTitle)) is { } exact)
            return BringToFront(exact);

        // 2. Navigateur : l'onglet qui joue est caché derrière un autre ; on le sélectionne.
        if (SiteIcon.IsBrowser(appId))
        {
            foreach (var window in list.Where(w => SiteIcon.IsBrowser(ProcessName(w))))
            {
                var tab = window.FindAll(TreeScope.Descendants,
                        new PropertyCondition(AutomationElement.ControlTypeProperty, ControlType.TabItem))
                    .Cast<AutomationElement>()
                    .FirstOrDefault(t => SiteIcon.WindowTitleMatches(t.Current.Name, mediaTitle));
                if (tab is null) continue;
                if (tab.TryGetCurrentPattern(SelectionItemPattern.Pattern, out var select))
                    ((SelectionItemPattern)select).Select();
                return BringToFront(window);
            }
        }

        // 3. Sinon, la fenêtre principale de l'app (« Spotify.exe » → processus « Spotify »).
        var name = Path.GetFileNameWithoutExtension(appId);
        var main = list.FirstOrDefault(w => string.Equals(ProcessName(w), name, StringComparison.OrdinalIgnoreCase));
        return main is not null && BringToFront(main);
    }

    static string ProcessName(AutomationElement window)
    {
        try { return Process.GetProcessById(window.Current.ProcessId).ProcessName; }
        catch (Exception) { return ""; }
    }

    static bool BringToFront(AutomationElement window)
    {
        var hwnd = (nint)window.Current.NativeWindowHandle;
        if (hwnd == 0) return false;
        if (NativeMethods.IsIconic(hwnd)) NativeMethods.ShowWindow(hwnd, NativeMethods.SW_RESTORE);
        // Autorisé : Notchlet vient de recevoir le clic, c'est donc lui qui a eu la dernière action.
        NativeMethods.SetForegroundWindow(hwnd);
        return true;
    }
}
