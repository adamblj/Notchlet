using System.Windows.Interop;
using Notchlet.Core;

namespace Notchlet.Windows;

/// Raccourcis clavier globaux (RegisterHotKey), reçus par une fenêtre invisible. Aucune permission demandée.
sealed class HotKeys : IDisposable
{
    const int IslandId = 1, TimerId = 2;
    const int WM_HOTKEY = 0x0312;
    const uint MOD_ALT = 0x1, MOD_CONTROL = 0x2, MOD_WIN = 0x8, MOD_NOREPEAT = 0x4000;
    const uint VK_SPACE = 0x20, VK_N = 0x4E, VK_T = 0x54;

    // Fenêtre « message seulement » (HWND_MESSAGE) : jamais affichée.
    readonly HwndSource window = new(new HwndSourceParameters("NotchletHotKeys") { ParentWindow = -3 });

    public HotKeys() => window.AddHook(OnMessage);

    public event Action? IslandPressed;
    public event Action? TimerPressed;

    /// Enregistre les raccourcis choisis. Une combinaison déjà prise par une autre app reste sans effet.
    public void Apply(IslandShortcut island, bool pages)
    {
        NativeMethods.UnregisterHotKey(window.Handle, IslandId);
        NativeMethods.UnregisterHotKey(window.Handle, TimerId);
        var keys = island switch
        {
            IslandShortcut.CtrlAltN => (MOD_CONTROL | MOD_ALT, VK_N),
            IslandShortcut.AltWinN => (MOD_ALT | MOD_WIN, VK_N),
            IslandShortcut.CtrlAltSpace => (MOD_CONTROL | MOD_ALT, VK_SPACE),
            _ => ((uint, uint)?)null,
        };
        if (keys is var (mods, vk)) NativeMethods.RegisterHotKey(window.Handle, IslandId, mods | MOD_NOREPEAT, vk);
        if (pages) NativeMethods.RegisterHotKey(window.Handle, TimerId, MOD_CONTROL | MOD_ALT | MOD_NOREPEAT, VK_T);
    }

    nint OnMessage(nint hwnd, int msg, nint wParam, nint lParam, ref bool handled)
    {
        if (msg != WM_HOTKEY) return 0;
        handled = true;
        if (wParam == IslandId) IslandPressed?.Invoke();
        else if (wParam == TimerId) TimerPressed?.Invoke();
        return 0;
    }

    public void Dispose() => window.Dispose();
}
