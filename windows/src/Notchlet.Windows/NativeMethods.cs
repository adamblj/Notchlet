using System.Runtime.InteropServices;

namespace Notchlet.Windows;

static partial class NativeMethods
{
    public const int GWL_EXSTYLE = -20;
    public const long WS_EX_TOOLWINDOW = 0x00000080;
    public const long WS_EX_NOACTIVATE = 0x08000000;
    public const long WS_EX_TRANSPARENT = 0x00000020;

    [StructLayout(LayoutKind.Sequential)]
    public struct POINT { public int X; public int Y; }

    [LibraryImport("user32.dll")]
    [return: MarshalAs(UnmanagedType.Bool)]
    public static partial bool GetCursorPos(out POINT point);

    /// Bit 0x8000 : la touche (ou le bouton de souris) est enfoncée en ce moment.
    [LibraryImport("user32.dll")]
    public static partial short GetAsyncKeyState(int key);

    /// Renvoie 0 (S_OK) en cas de succès.
    [LibraryImport("shell32.dll")]
    public static partial int SHQueryUserNotificationState(out int state);

    [LibraryImport("user32.dll", EntryPoint = "GetWindowLongPtrW")]
    public static partial nint GetWindowLongPtr(nint hwnd, int index);

    [LibraryImport("user32.dll", EntryPoint = "SetWindowLongPtrW")]
    public static partial nint SetWindowLongPtr(nint hwnd, int index, nint value);

    // --- Verre (GlassWindow) : Windows.UI.Composition dans une fenêtre Win32. ---

    [StructLayout(LayoutKind.Sequential)]
    struct DispatcherQueueOptions { public int Size; public int ThreadType; public int ApartmentType; }

    [DllImport("CoreMessaging.dll")]
    static extern int CreateDispatcherQueueController(DispatcherQueueOptions options, out nint controller);

    /// La composition exige une DispatcherQueue sur le fil de l'interface ; on en crée une s'il n'y en a pas.
    /// Le contrôleur renvoyé doit rester en vie.
    public static object? EnsureDispatcherQueue()
    {
        if (global::Windows.System.DispatcherQueue.GetForCurrentThread() is not null) return null;
        const int DQTYPE_THREAD_CURRENT = 2, DQTAT_COM_NONE = 0;
        var options = new DispatcherQueueOptions { Size = Marshal.SizeOf<DispatcherQueueOptions>(), ThreadType = DQTYPE_THREAD_CURRENT, ApartmentType = DQTAT_COM_NONE };
        Marshal.ThrowExceptionForHR(CreateDispatcherQueueController(options, out var controller));
        return controller;
    }

    [DllImport("dwmapi.dll")]
    static extern int DwmSetWindowAttribute(nint hwnd, int attribute, ref int value, int size);

    /// Sans cet attribut, HostBackdropBrush ne montre rien de ce qu'il y a derrière la fenêtre.
    public static void EnableHostBackdrop(nint hwnd)
    {
        const int DWMWA_USE_HOSTBACKDROPBRUSH = 17;
        var on = 1;
        DwmSetWindowAttribute(hwnd, DWMWA_USE_HOSTBACKDROPBRUSH, ref on, sizeof(int));
    }

    static readonly Guid ICompositorDesktopInterop = new("29E691FA-4567-4DCA-B319-D0F207EB6807");

    /// ICompositorDesktopInterop::CreateDesktopWindowTarget : la composition dessine dans `hwnd`, sous son contenu WPF.
    public static unsafe global::Windows.UI.Composition.Desktop.DesktopWindowTarget CreateDesktopWindowTarget(
        global::Windows.UI.Composition.Compositor compositor, nint hwnd)
    {
        var unknown = ((WinRT.IWinRTObject)compositor).NativeObject.ThisPtr;
        var iid = ICompositorDesktopInterop;
        Marshal.ThrowExceptionForHR(Marshal.QueryInterface(unknown, ref iid, out var interop));
        try
        {
            // Méthode 3 de la table (après QueryInterface, AddRef, Release).
            var create = (delegate* unmanaged[Stdcall]<nint, nint, int, nint*, int>)(*(void***)interop)[3];
            nint target;
            Marshal.ThrowExceptionForHR(create(interop, hwnd, 0, &target));
            try { return global::Windows.UI.Composition.Desktop.DesktopWindowTarget.FromAbi(target); }
            finally { Marshal.Release(target); }
        }
        finally { Marshal.Release(interop); }
    }

    public const uint SWP_NOACTIVATE = 0x0010;

    /// `insertAfter` : la fenêtre se place juste sous celle-ci.
    [LibraryImport("user32.dll")]
    [return: MarshalAs(UnmanagedType.Bool)]
    public static partial bool SetWindowPos(nint hwnd, nint insertAfter, int x, int y, int width, int height, uint flags);

    public const int SW_RESTORE = 9;

    [LibraryImport("user32.dll")]
    [return: MarshalAs(UnmanagedType.Bool)]
    public static partial bool IsIconic(nint hwnd);

    [LibraryImport("user32.dll")]
    [return: MarshalAs(UnmanagedType.Bool)]
    public static partial bool ShowWindow(nint hwnd, int command);

    [LibraryImport("user32.dll")]
    [return: MarshalAs(UnmanagedType.Bool)]
    public static partial bool SetForegroundWindow(nint hwnd);
}
