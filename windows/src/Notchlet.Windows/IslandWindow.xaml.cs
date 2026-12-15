using System.Windows;
using System.Windows.Interop;
using System.Windows.Media;
using System.Windows.Threading;
using Microsoft.Win32;
using Notchlet.Core;

namespace Notchlet.Windows;

/// Fenêtre transparente, toujours au premier plan, qui dessine l'île en haut de l'écran principal.
public partial class IslandWindow : Window
{
    /// Marge autour de l'île ouverte avant qu'elle se referme.
    const double OpenHoverMargin = 8;

    readonly IslandModel model;
    readonly Func<AppSettings> settings;
    readonly HoverTimer hoverTimer = new();
    readonly DispatcherTimer mouseTimer = new() { Interval = TimeSpan.FromMilliseconds(50) };

    readonly Spring width = new();
    readonly Spring height = new();
    readonly Spring topRadius = new();
    readonly Spring bottomRadius = new();

    bool isAnimating;
    TimeSpan lastFrame;
    DateTime peekEnd = DateTime.MinValue;
    DateTime nextFullscreenCheck = DateTime.MinValue;

    internal IslandWindow(IslandModel model, Func<AppSettings> settings)
    {
        InitializeComponent();
        this.model = model;
        this.settings = settings;

        var shape = model.Shape;
        width.SnapTo(shape.Width);
        height.SnapTo(shape.Height);
        topRadius.SnapTo(shape.TopRadius);
        bottomRadius.SnapTo(shape.BottomRadius);
        ApplyFrame();

        model.Changed += OnModelChanged;
        mouseTimer.Tick += (_, _) => CheckMouse();
        SourceInitialized += (_, _) => MakeToolWindow();
        Loaded += (_, _) =>
        {
            PlaceOnPrimaryScreen();
            UpdateClosedContent();
            mouseTimer.Start();
        };
        SystemEvents.DisplaySettingsChanged += OnDisplaySettingsChanged;
        Closed += (_, _) => SystemEvents.DisplaySettingsChanged -= OnDisplaySettingsChanged;
    }

    /// Contenu de l'île ouverte (lecteur ou heure), choisi par l'app.
    public object? OpenContent
    {
        get => OpenLayer.Content;
        set => OpenLayer.Content = value;
    }

    /// Ouvre l'île pendant `duration`, même sans survol (aperçu rapide).
    public void Peek(TimeSpan duration)
    {
        peekEnd = DateTime.Now + duration;
        model.State = IslandState.Open;
    }

    void OnDisplaySettingsChanged(object? sender, EventArgs e) =>
        Dispatcher.BeginInvoke(PlaceOnPrimaryScreen);

    void PlaceOnPrimaryScreen()
    {
        Left = (SystemParameters.PrimaryScreenWidth - Width) / 2;
        Top = 0;
    }

    /// Absente d'Alt+Tab, et ne prend pas le focus quand on clique dessus.
    void MakeToolWindow()
    {
        var hwnd = new WindowInteropHelper(this).Handle;
        var style = NativeMethods.GetWindowLongPtr(hwnd, NativeMethods.GWL_EXSTYLE);
        style |= (nint)(NativeMethods.WS_EX_TOOLWINDOW | NativeMethods.WS_EX_NOACTIVATE);
        NativeMethods.SetWindowLongPtr(hwnd, NativeMethods.GWL_EXSTYLE, style);
    }

    void OnModelChanged()
    {
        UpdateClosedContent();
        var shape = model.Shape;
        width.Target = shape.Width;
        height.Target = shape.Height;
        topRadius.Target = shape.TopRadius;
        bottomRadius.Target = shape.BottomRadius;
        OpenLayer.IsHitTestVisible = model.State == IslandState.Open;
        StartAnimation();
    }

    void UpdateClosedContent()
    {
        var content = model.Displayed as IClosedContent;
        ClosedLeft.Content = content?.Left;
        ClosedRight.Content = content?.Right;
    }

    void StartAnimation()
    {
        if (isAnimating) return;
        isAnimating = true;
        lastFrame = TimeSpan.Zero;
        CompositionTarget.Rendering += OnRendering;
    }

    void OnRendering(object? sender, EventArgs e)
    {
        var now = ((RenderingEventArgs)e).RenderingTime;
        // Le premier pas, ou un pas après une pause, reste court pour éviter un saut.
        var dt = lastFrame == TimeSpan.Zero ? 1.0 / 60 : Math.Min((now - lastFrame).TotalSeconds, 1.0 / 30);
        lastFrame = now;
        if (dt <= 0) return;

        width.Step(dt);
        height.Step(dt);
        topRadius.Step(dt);
        bottomRadius.Step(dt);
        ApplyFrame();

        if (width.IsSettled && height.IsSettled && topRadius.IsSettled && bottomRadius.IsSettled)
        {
            CompositionTarget.Rendering -= OnRendering;
            isAnimating = false;
        }
    }

    void ApplyFrame()
    {
        var w = Math.Max(width.Value, 1);
        var h = Math.Max(height.Value, 1);
        var t = Math.Max(topRadius.Value, 0);
        IslandPath.Data = IslandShapeGeometry.Create(w, h, t, Math.Max(bottomRadius.Value, 0));
        IslandPath.Width = w;
        IslandPath.Height = h;
        ContentHost.Width = Math.Max(w - 2 * t, 1);
        ContentHost.Height = h;

        // 0 fermée, 1 ouverte : le contenu fermé s'efface vite, le contenu ouvert apparaît à la fin.
        var openness = Math.Clamp((h - IslandModel.ClosedHeight) / (IslandModel.OpenHeight - IslandModel.ClosedHeight), 0, 1);
        ClosedLayer.Opacity = Math.Clamp(1 - openness * 3, 0, 1);
        OpenLayer.Opacity = Math.Clamp((openness - 0.5) * 2, 0, 1);
    }

    /// Cache l'île pendant une vidéo, un jeu ou une présentation en plein écran.
    void CheckFullscreen()
    {
        var now = DateTime.Now;
        if (now < nextFullscreenCheck) return;
        nextFullscreenCheck = now.AddSeconds(1);

        if (NativeMethods.SHQueryUserNotificationState(out var state) != 0) return;
        var hide = FullscreenPolicy.ShouldHideIsland((UserNotificationState)state);
        if (hide && Visibility == Visibility.Visible)
        {
            Visibility = Visibility.Hidden;
            peekEnd = DateTime.MinValue;
            model.State = IslandState.Closed;
        }
        else if (!hide && Visibility != Visibility.Visible)
        {
            Visibility = Visibility.Visible;
        }
    }

    void CheckMouse()
    {
        if (!IsLoaded) return;
        CheckFullscreen();
        if (Visibility != Visibility.Visible || !NativeMethods.GetCursorPos(out var p)) return;
        var source = PresentationSource.FromVisual(this);
        if (source?.CompositionTarget is null) return;
        var cursor = source.CompositionTarget.TransformFromDevice.Transform(new Point(p.X, p.Y));

        var shape = model.Shape;
        var isOpen = model.State == IslandState.Open;
        var margin = isOpen ? OpenHoverMargin : 0;
        var zone = new Rect(Left + (Width - shape.Width) / 2 - margin, Top, shape.Width + 2 * margin, shape.Height + margin);
        var inside = zone.Contains(cursor);
        var now = DateTime.Now;

        if (isOpen)
        {
            if (inside) peekEnd = DateTime.MinValue;
            else if (now >= peekEnd) model.State = IslandState.Closed;
        }
        else if (hoverTimer.Update(inside, now, TimeSpan.FromSeconds(settings().HoverDelaySeconds)))
        {
            model.State = IslandState.Open;
        }
    }
}
