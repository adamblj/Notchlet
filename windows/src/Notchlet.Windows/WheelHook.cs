using System.Runtime.InteropServices;

namespace Notchlet.Windows;

/// Voit la molette et le défilement à deux doigts partout à l'écran (crochet souris de bas niveau), sans les
/// prendre : l'île fermée laisse passer la souris, ses gestes arrivent donc aux fenêtres en dessous.
sealed class WheelHook : IDisposable
{
    const int WH_MOUSE_LL = 14, WM_MOUSEWHEEL = 0x020A, WM_MOUSEHWHEEL = 0x020E;

    [StructLayout(LayoutKind.Sequential)]
    struct MSLLHOOKSTRUCT { public NativeMethods.POINT Point; public uint MouseData; public uint Flags; public uint Time; public nint Extra; }

    // Gardé en champ : sinon le ramasse-miettes libère le délégué que Windows appelle encore.
    readonly NativeMethods.HookProc proc;
    readonly nint hook;
    readonly Action<bool, int, NativeMethods.POINT> onWheel;

    /// `onWheel(horizontal, delta, position en pixels de l'écran)`, sur le fil de l'interface.
    public WheelHook(Action<bool, int, NativeMethods.POINT> onWheel)
    {
        this.onWheel = onWheel;
        proc = OnHook;
        hook = NativeMethods.SetWindowsHookEx(WH_MOUSE_LL, proc, NativeMethods.GetModuleHandle(null), 0);
    }

    nint OnHook(int code, nint wParam, nint lParam)
    {
        if (code >= 0 && (wParam == WM_MOUSEWHEEL || wParam == WM_MOUSEHWHEEL))
        {
            var data = Marshal.PtrToStructure<MSLLHOOKSTRUCT>(lParam);
            // Windows retire le crochet s'il répond trop lentement : une erreur ne doit pas le bloquer.
            try { onWheel(wParam == WM_MOUSEHWHEEL, (short)(data.MouseData >> 16), data.Point); }
            catch (Exception e) { System.Diagnostics.Debug.WriteLine(e); }
        }
        return NativeMethods.CallNextHookEx(hook, code, wParam, lParam);
    }

    public void Dispose()
    {
        if (hook != 0) NativeMethods.UnhookWindowsHookEx(hook);
    }
}
