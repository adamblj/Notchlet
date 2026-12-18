using System.Numerics;
using System.Runtime.InteropServices;
using System.Windows;
using System.Windows.Interop;
using System.Windows.Media;
using Windows.UI.Composition;
using Windows.UI.Composition.Desktop;

namespace Notchlet.Windows;

/// Style Verre : une fenêtre vide posée juste sous l'île, où Windows.UI.Composition dessine un flou de ce qu'il y a
/// derrière (HostBackdropBrush), découpé en rectangle arrondi. Les flous « classiques » de Windows (acrylique de
/// SetWindowCompositionAttribute, DwmEnableBlurBehindWindow) remplissent tout le rectangle de la fenêtre et ignorent
/// toute découpe : sur l'île, ils débordaient dans les coins arrondis.
sealed class GlassWindow : Window
{
    nint hwnd;
    SpriteVisual? visual;
    CompositionRoundedRectangleGeometry? shape;
    // Gardés en vie : sans eux, le flou disparaît.
    object? dispatcherQueue;
    DesktopWindowTarget? target;

    public GlassWindow()
    {
        WindowStyle = WindowStyle.None;
        AllowsTransparency = true;
        ResizeMode = ResizeMode.NoResize;
        ShowInTaskbar = false;
        ShowActivated = false;
        Topmost = true;
        Background = Brushes.Transparent;
        Width = Height = 1;
        Left = Top = -100;
        SourceInitialized += (_, _) =>
        {
            hwnd = new WindowInteropHelper(this).Handle;
            var style = NativeMethods.GetWindowLongPtr(hwnd, NativeMethods.GWL_EXSTYLE);
            // Hors d'Alt+Tab, sans focus, et les clics la traversent (l'île les reçoit au-dessus).
            style |= (nint)(NativeMethods.WS_EX_TOOLWINDOW | NativeMethods.WS_EX_NOACTIVATE | NativeMethods.WS_EX_TRANSPARENT);
            NativeMethods.SetWindowLongPtr(hwnd, NativeMethods.GWL_EXSTYLE, style);
            try { CreateBackdrop(); }
            catch (Exception e) when (e is COMException or InvalidCastException or EntryPointNotFoundException)
            {
                // Composition indisponible : pas de flou, l'île garde son voile noir.
                visual = null;
            }
        };
    }

    void CreateBackdrop()
    {
        dispatcherQueue ??= NativeMethods.EnsureDispatcherQueue();
        var compositor = new Compositor();
        NativeMethods.EnableHostBackdrop(hwnd);
        target = NativeMethods.CreateDesktopWindowTarget(compositor, hwnd);
        shape = compositor.CreateRoundedRectangleGeometry();
        visual = compositor.CreateSpriteVisual();
        visual.Brush = compositor.CreateHostBackdropBrush();
        visual.Clip = compositor.CreateGeometricClip(shape);
        target.Root = visual;
    }

    /// Couvre `bounds` (pixels de l'écran : toute la fenêtre de l'île), juste sous `island`. Une seule fois : déplacer
    /// une fenêtre à chaque image de l'animation la fait traîner derrière l'île.
    public void Cover(nint island, Int32Rect bounds)
    {
        if (hwnd == 0) return;
        NativeMethods.SetWindowPos(hwnd, island, bounds.X, bounds.Y, bounds.Width, bounds.Height, NativeMethods.SWP_NOACTIVATE);
        if (visual is not null) visual.Size = new Vector2(bounds.Width, bounds.Height);
    }

    /// Forme du verre dans la fenêtre (pixels) : seule la découpe suit l'animation de l'île.
    public void SetShape(Rect island, double radius, double opacity)
    {
        if (visual is null || shape is null) return;
        shape.Offset = new Vector2((float)island.X, (float)island.Y);
        shape.Size = new Vector2((float)island.Width, (float)island.Height);
        shape.CornerRadius = new Vector2((float)radius);
        visual.Opacity = (float)opacity;
    }
}
