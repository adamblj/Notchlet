using System.Windows;
using System.Windows.Input;
using System.Windows.Interop;
using System.Windows.Media;
using System.Windows.Media.Animation;
using System.Windows.Media.Effects;
using System.Windows.Threading;
using Microsoft.Win32;
using Notchlet.Core;

namespace Notchlet.Windows;

/// Fenêtre transparente, toujours au premier plan, qui dessine l'île en haut de l'écran principal.
public partial class IslandWindow : Window
{
    readonly IslandModel model;
    readonly Func<AppSettings> settings;
    readonly HoverTimer hoverTimer = new();
    readonly DispatcherTimer mouseTimer = new() { Interval = TimeSpan.FromMilliseconds(50) };

    readonly Spring width = new();
    readonly Spring height = new();
    readonly Spring radius = new();

    // Contenu ouvert, île fermée : un peu plus petit et flou.
    const double ContentClosedScale = 0.85;
    const double ContentClosedBlur = 12;
    readonly ScaleTransform openScale = new(ContentClosedScale, ContentClosedScale);
    readonly BlurEffect openBlur = new() { Radius = ContentClosedBlur };
    bool wasOpen;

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
        radius.SnapTo(shape.Radius);
        IslandPath.Margin = IslandFill.Margin = ContentHost.Margin = new Thickness(0, IslandModel.FloatingGap, 0, 0);
        // Le contenu se déplie depuis le haut, dans le sens où l'île s'ouvre.
        OpenLayer.RenderTransformOrigin = new Point(0.5, 0);
        OpenLayer.RenderTransform = openScale;
        BackdropBrush.EndPoint = new Point(0, IslandModel.OpenHeight);
        for (var i = 0; i < BackdropSteps; i++) BackdropBrush.GradientStops.Add(new GradientStop());
        OpenLayer.Effect = openBlur;
        ApplyFrame();

        model.Changed += OnModelChanged;
        mouseTimer.Tick += (_, _) => CheckMouse();
        // Les boutons et la barre de progression gardent leurs clics pour eux (Handled).
        MouseLeftButtonUp += (_, _) => { if (model.State == IslandState.Open) Clicked?.Invoke(); };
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

    /// Clic sur l'île ouverte, ailleurs que sur un bouton ou la barre de progression.
    public event Action? Clicked;

    /// Contenu de l'île ouverte (lecteur ou heure), choisi par l'app.
    public object? OpenContent
    {
        get => OpenLayer.Content;
        set
        {
            OpenLayer.Content = value;
            // Un autre contenu reprend la hauteur exacte de l'île : l'heure reste bien centrée.
            if (model.State == IslandState.Open) OpenLayer.Height = OpenLayerHeight;
        }
    }

    double OpenLayerHeight => model.Shape.Height - 2 * OpenLayer.Margin.Top;

    // Gris neutre d'Apple (systemGray) quand il n'y a pas de couleur à montrer.
    static readonly Color NeutralAccent = Color.FromRgb(0x8E, 0x8E, 0x93);
    // Plusieurs étapes sur une courbe adoucie aux deux bouts : on ne voit pas où le dégradé s'arrête.
    const int BackdropSteps = 8;
    // Teinte à 25 % au plus : une couleur légère, pas un aplat.
    const byte TintAlpha = 0x40;
    // Avec la musique, la couleur est fondue dans le noir aux trois quarts de la miniature :
    // 12 (contenu) + 8 (marge du lecteur) + 56 × 3/4 (miniature) = 62 depuis le haut de l'île.
    const double MusicTintEnd = 62 / IslandModel.OpenHeight;
    (MusicColorStyle? Style, Color? Accent)? shownBackdrop;

    /// Fond de l'île ouverte. `style` null : pas de musique (heure, batterie, calendrier…), noir en
    /// haut et gris léger en bas. Sinon :
    /// Dégradé → la couleur de la pochette en haut, fondue dans le noir sur la miniature ; Coloré et
    /// Monochrome → le noir de l'île, rien de plus.
    public void SetBackdrop(MusicColorStyle? style, Color? accent)
    {
        var key = (Style: style, Accent: accent);
        if (shownBackdrop == key) return;
        shownBackdrop = key;

        // Sans musique, le gris monte vers le bas ; avec la couleur du morceau, elle descend du haut.
        var fromTop = style == MusicColorStyle.Gradient;
        var tint = style switch
        {
            null => (Color: NeutralAccent, Alpha: TintAlpha),
            MusicColorStyle.Gradient => (Color: accent ?? NeutralAccent, Alpha: TintAlpha),
            _ => (Color: accent ?? NeutralAccent, Alpha: (byte)0),
        };
        // Changement de morceau ou de style : les couleurs glissent vers les nouvelles au lieu de sauter.
        var duration = TimeSpan.FromSeconds(SystemParameters.ClientAreaAnimation ? 0.6 : 0);
        for (var i = 0; i < BackdropSteps; i++)
        {
            var t = i / (double)(BackdropSteps - 1);
            var eased = t * t * (3 - 2 * t);
            var (offset, strength) = fromTop ? (t * MusicTintEnd, 1 - eased) : (t, eased);
            var stop = BackdropBrush.GradientStops[i];
            stop.BeginAnimation(GradientStop.ColorProperty, new ColorAnimation(
                Color.FromArgb((byte)Math.Round(tint.Alpha * strength), tint.Color.R, tint.Color.G, tint.Color.B), duration));
            stop.BeginAnimation(GradientStop.OffsetProperty, new DoubleAnimation(offset, duration));
        }
    }

    /// Ferme l'île tout de suite ; elle ne se rouvre qu'après que la souris en est sortie.
    public void Dismiss()
    {
        peekEnd = DateTime.MinValue;
        hoverTimer.SuspendUntilLeave();
        model.State = IslandState.Closed;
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
        SetClickThrough(model.State != IslandState.Open);
    }

    void OnModelChanged()
    {
        UpdateClosedContent();
        var shape = model.Shape;
        // L'île grandit avec un rebond et rentre sans ; aucun rebond si Windows réduit les animations.
        var (response, damping) = !SystemParameters.ClientAreaAnimation ? (0.25, 1.0)
            : shape.Height > height.Value ? (0.5, 0.7) : (0.35, 1.0);
        foreach (var spring in new[] { width, height, radius }) spring.Configure(response, damping);
        width.Target = shape.Width;
        height.Target = shape.Height;
        radius.Target = shape.Radius;
        var isOpen = model.State == IslandState.Open;
        // Le contenu ouvert suit la hauteur de l'île (ligne de volume dépliée ou non), même marge en bas qu'en haut.
        // Il grandit tout de suite mais ne rapetisse pas : la ligne repliée s'efface pendant que l'île rentre,
        // la découpe à la forme de l'île cache le reste.
        if (isOpen && (!wasOpen || OpenLayerHeight > OpenLayer.Height)) OpenLayer.Height = OpenLayerHeight;
        OpenLayer.IsHitTestVisible = isOpen;
        SetClickThrough(!isOpen);
        if (isOpen != wasOpen) AnimateOpenContent(isOpen);
        wasOpen = isOpen;
        StartAnimation();
    }

    /// Comme sur iPhone : le contenu ouvert apparaît flou, transparent et resserré vers le centre,
    /// puis se précise ; il repart de la même façon, plus vite. Durées fixes, indépendantes du
    /// ressort de la forme : son rebond ne fait pas bouger le contenu.
    void AnimateOpenContent(bool open)
    {
        var duration = TimeSpan.FromSeconds(open ? 0.3 : 0.15);
        var delay = TimeSpan.FromSeconds(open ? 0.08 : 0);
        var ease = new CubicEase { EasingMode = EasingMode.EaseOut };
        DoubleAnimation To(double value) => new(value, duration) { BeginTime = delay, EasingFunction = ease };
        // Animations réduites dans Windows : un simple fondu, sans flou ni zoom.
        var reduced = !SystemParameters.ClientAreaAnimation;
        var hiddenScale = reduced ? 1 : ContentClosedScale;

        OpenLayer.Effect = reduced ? null : openBlur;
        var fade = To(open ? 1 : 0);
        // Une fois net, plus d'effet : le texte retrouve son lissage normal.
        if (open) fade.Completed += (_, _) => { if (wasOpen) OpenLayer.Effect = null; };
        OpenLayer.BeginAnimation(OpacityProperty, fade);
        openScale.BeginAnimation(ScaleTransform.ScaleXProperty, To(open ? 1 : hiddenScale));
        openScale.BeginAnimation(ScaleTransform.ScaleYProperty, To(open ? 1 : hiddenScale));
        openBlur.BeginAnimation(BlurEffect.RadiusProperty, To(open ? 0 : ContentClosedBlur));
    }

    /// La pilule n'a de contenu que pour une alerte : au repos, l'île n'est qu'un trait.
    void UpdateClosedContent()
    {
        var content = model.State == IslandState.Closed && !model.IsCompact ? model.Displayed as IClosedContent : null;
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
        radius.Step(dt);
        ApplyFrame();

        if (width.IsSettled && height.IsSettled && radius.IsSettled)
        {
            CompositionTarget.Rendering -= OnRendering;
            isAnimating = false;
        }
    }


    void ApplyFrame()
    {
        var w = Math.Max(width.Value, 1);
        var h = Math.Max(height.Value, 1);
        // Pendant le ressort, le rayon peut dépasser la moitié de la hauteur : on le borne.
        var r = Math.Clamp(radius.Value, 0, Math.Min(w, h) / 2);
        var shape = new RectangleGeometry(new Rect(0, 0, w, h), r, r);
        shape.Freeze();
        IslandPath.Data = shape;
        IslandPath.Width = w;
        IslandPath.Height = h;
        // Le contenu reste en place ; seule la découpe suit la forme, centrée comme elle.
        ContentHost.Height = h;
        var clip = new RectangleGeometry(new Rect((Width - w) / 2, 0, w, h), r, r);
        clip.Freeze();
        ContentHost.Clip = clip;
        // Même forme, noir transparent ; le halo garde son noir plein mais seulement hors de l'île.
        IslandFill.Data = shape;
        IslandFill.Width = w;
        IslandFill.Height = h;
        // Le halo est dans la fenêtre entière, l'île 5 plus bas (écart du haut).
        var island = new RectangleGeometry(new Rect((Width - w) / 2, IslandModel.FloatingGap, w, h), r, r);
        var halo = new CombinedGeometry(GeometryCombineMode.Exclude, new RectangleGeometry(new Rect(0, 0, Width, Height)), island);
        halo.Freeze();
        HaloHost.Clip = halo;
        // La pilule garde 10 de marge de chaque côté pour ses icônes.
        ClosedLayer.Width = Math.Max(w - 20, 0);

        // 0 fermée, 1 ouverte : le contenu fermé s'efface vite, le contenu ouvert apparaît à la fin.
        var openness = Math.Clamp((h - IslandModel.ClosedHeight) / (IslandModel.OpenHeight - IslandModel.ClosedHeight), 0, 1);
        // Le contenu de la pilule n'apparaît que quand le trait a presque pris sa hauteur.
        var pillness = Math.Clamp((h - 2 * IslandModel.CompactHeight) / (IslandModel.ClosedHeight - 2 * IslandModel.CompactHeight), 0, 1);
        ClosedLayer.Opacity = h <= IslandModel.ClosedHeight ? pillness : Math.Clamp(1 - openness * 3, 0, 1);
        // Le fond coloré n'existe que dans l'île ouverte : il apparaît à mesure qu'elle s'ouvre.
        Backdrop.Opacity = openness;
    }

    /// Fermée, l'île n'a rien de cliquable : tous les clics traversent la fenêtre, halo gris compris.
    void SetClickThrough(bool clickThrough)
    {
        var hwnd = new WindowInteropHelper(this).Handle;
        if (hwnd == 0) return;
        var style = NativeMethods.GetWindowLongPtr(hwnd, NativeMethods.GWL_EXSTYLE);
        style = clickThrough
            ? style | (nint)NativeMethods.WS_EX_TRANSPARENT
            : style & ~(nint)NativeMethods.WS_EX_TRANSPARENT;
        NativeMethods.SetWindowLongPtr(hwnd, NativeMethods.GWL_EXSTYLE, style);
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

        var isOpen = model.State == IslandState.Open;
        var area = model.HoverArea;
        // Le bas de la zone est inclus : avec une bande de 6 de haut, chaque unité compte.
        // Un menu ouvert ou un glissement en cours tient la souris : l'île reste ouverte même si elle en sort.
        // Seulement île ouverte : un glissement dans la fenêtre des réglages ne doit pas l'ouvrir.
        var inside = isOpen && Mouse.Captured is not null
                     || cursor.X >= Left + (Width - area.Width) / 2 && cursor.X <= Left + (Width + area.Width) / 2
                     && cursor.Y >= Top && cursor.Y <= Top + area.Height;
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
