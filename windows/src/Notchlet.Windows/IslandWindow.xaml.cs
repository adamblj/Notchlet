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

    // Contenu ouvert, île fermée : flou.
    const double ContentClosedBlur = 12;
    readonly BlurEffect openBlur = new() { Radius = ContentClosedBlur };
    bool wasOpen;

    bool isAnimating;
    TimeSpan lastFrame;
    DateTime peekEnd = DateTime.MinValue;
    DateTime nextFullscreenCheck = DateTime.MinValue;
    bool hiddenForFullscreen;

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
        OpenLayer.LayoutTransform = openZoom;
        ApplyOpenScale();
        for (var i = 0; i < BackdropSteps; i++) BackdropBrush.GradientStops.Add(new GradientStop());
        OpenLayer.Effect = openBlur;
        // Contenu de la pilule : absent tant qu'il n'y a pas d'alerte.
        ClosedLeft.Opacity = ClosedRight.Opacity = 0;
        HaloGray = haloRest = Halo.Color;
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

    // Hauteur du contenu avant zoom : le zoom (LayoutTransform) l'agrandit ensuite avec le reste.
    double OpenLayerHeight => model.Shape.Height / model.OpenScale - 2 * OpenInset;

    /// Marge du contenu ouvert, en haut comme en bas, avant zoom.
    const double OpenInset = 12;
    readonly ScaleTransform openZoom = new();

    /// L'utilisateur a fini de zoomer l'île (en tirant un coin, ou double-clic pour revenir à 1).
    public event Action<double>? ScaleChosen;

    /// Le contenu ouvert, ses marges et le dégradé du fond suivent le zoom de l'île.
    void ApplyOpenScale()
    {
        var s = model.OpenScale;
        openZoom.ScaleX = openZoom.ScaleY = s;
        OpenLayer.Margin = new Thickness(0, OpenInset * s, 0, 0);
        BackdropBrush.EndPoint = new Point(0, IslandModel.OpenHeight * s);
    }

    bool resizing;
    Point dragStart;
    double dragStartScale;
    double dragBaseHeight;
    int dragSide;

    void OnGripDown(object sender, MouseButtonEventArgs e)
    {
        e.Handled = true;
        if (e.ClickCount == 2)
        {
            model.OpenScale = 1;
            ScaleChosen?.Invoke(1);
            return;
        }
        resizing = true;
        dragStart = e.GetPosition(this);
        dragStartScale = model.OpenScale;
        dragBaseHeight = model.Shape.Height / model.OpenScale;
        dragSide = ReferenceEquals(sender, GripLeft) ? -1 : 1;
        ((UIElement)sender).CaptureMouse();
    }

    /// L'île est centrée : tirer un coin vers l'extérieur l'élargit des deux côtés, d'où le × 2.
    /// Largeur et hauteur comptent autant ; le zoom reste le même pour les deux.
    void OnGripMove(object sender, MouseEventArgs e)
    {
        if (!resizing) return;
        var d = e.GetPosition(this) - dragStart;
        model.OpenScale = dragStartScale + (2 * dragSide * d.X / IslandModel.OpenWidth + d.Y / dragBaseHeight) / 2;
    }

    void OnGripUp(object sender, MouseButtonEventArgs e)
    {
        e.Handled = true;
        ((UIElement)sender).ReleaseMouseCapture();
    }

    void OnGripReleased(object sender, MouseEventArgs e)
    {
        if (!resizing) return;
        resizing = false;
        ScaleChosen?.Invoke(model.OpenScale);
    }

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

    Color haloRest;

    /// Couleur du halo au repos : gris, ou rouge orangé tant que la batterie est faible.
    /// Pendant une pilule qui a sa propre couleur (branchement : vert), le repos attend la fin de la pilule.
    public Color HaloRest
    {
        set
        {
            if (value == haloRest) return;
            haloRest = value;
            if (alertHalo is null) FadeHalo(value);
        }
    }

    /// Le gris de départ du halo (celui du XAML).
    public Color HaloGray { get; private set; }

    /// Le halo glisse vers sa nouvelle couleur en 0,7 s, à l'aller comme au retour.
    void FadeHalo(Color to) =>
        Halo.BeginAnimation(DropShadowEffect.ColorProperty, new ColorAnimation(to, TimeSpan.FromSeconds(0.7))
        {
            EasingFunction = new SineEase { EasingMode = EasingMode.EaseInOut },
        });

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
        UpdateAlertHalo();
        var shape = model.Shape;
        // L'île grandit avec un rebond et rentre sans ; aucun rebond si Windows réduit les animations.
        // Entre le trait et la pilule d'une alerte : le ressort doux de Sami, dans les deux sens.
        var staysClosed = !wasOpen && model.State == IslandState.Closed;
        var (response, damping) = !SystemParameters.ClientAreaAnimation ? (0.25, 1.0)
            : staysClosed ? (0.42, 0.78)
            : shape.Height > height.Value ? (0.5, 0.7) : (0.35, 1.0);
        foreach (var spring in new[] { width, height, radius }) spring.Configure(response, damping);
        width.Target = shape.Width;
        height.Target = shape.Height;
        radius.Target = shape.Radius;
        // Pendant qu'on tire un coin, l'île suit la souris sans ressort.
        if (resizing) { width.SnapTo(shape.Width); height.SnapTo(shape.Height); radius.SnapTo(shape.Radius); }
        ApplyOpenScale();
        Grips.Width = shape.Width;
        Grips.Height = shape.Height;
        // Plus l'île est grande, plus ses coins sont arrondis : les poignées rentrent d'autant pour rester dans l'île.
        GripLeft.Margin = GripRight.Margin = new Thickness(shape.Radius * 0.2);
        var isOpen = model.State == IslandState.Open;
        // Le contenu ouvert suit la hauteur de l'île (ligne de volume dépliée ou non), même marge en bas qu'en haut.
        // Il grandit tout de suite mais ne rapetisse pas : la ligne repliée s'efface pendant que l'île rentre,
        // la découpe à la forme de l'île cache le reste.
        if (isOpen && (!wasOpen || OpenLayerHeight > OpenLayer.Height)) OpenLayer.Height = OpenLayerHeight;
        OpenLayer.IsHitTestVisible = isOpen;
        Grips.IsHitTestVisible = isOpen;
        SetClickThrough(!isOpen);
        if (isOpen != wasOpen) AnimateOpenContent(isOpen);
        wasOpen = isOpen;
        StartAnimation();
    }

    /// Comme sur iPhone : le contenu ouvert apparaît flou et transparent, puis se précise. Il est
    /// posé à sa place finale dès le début (ni zoom ni glissement) ; il repart de la même façon,
    /// plus vite. Durées fixes, indépendantes du ressort de la forme : son rebond ne fait pas bouger le contenu.
    void AnimateOpenContent(bool open)
    {
        var duration = TimeSpan.FromSeconds(open ? 0.3 : 0.15);
        var delay = TimeSpan.FromSeconds(open ? 0.08 : 0);
        var ease = new CubicEase { EasingMode = EasingMode.EaseOut };
        DoubleAnimation To(double value) => new(value, duration) { BeginTime = delay, EasingFunction = ease };
        // Animations réduites dans Windows : un simple fondu, sans flou.
        var reduced = !SystemParameters.ClientAreaAnimation;

        OpenLayer.Effect = reduced ? null : openBlur;
        var fade = To(open ? 1 : 0);
        // Une fois net, plus d'effet : le texte retrouve son lissage normal.
        if (open) fade.Completed += (_, _) => { if (wasOpen) OpenLayer.Effect = null; };
        OpenLayer.BeginAnimation(OpacityProperty, fade);
        openBlur.BeginAnimation(BlurEffect.RadiusProperty, To(open ? 0 : ContentClosedBlur));
    }

    IClosedContent? shownClosed;
    Color? alertHalo;

    /// Le halo prend la couleur de l'alerte en cours (branchement : vert) tant qu'elle dure, que l'île
    /// soit un trait, une pilule ou ouverte sur le lecteur ; il revient ensuite à sa couleur de repos.
    void UpdateAlertHalo()
    {
        var halo = (model.Displayed as IClosedContent)?.Halo;
        if (halo == alertHalo) return;
        alertHalo = halo;
        FadeHalo(halo ?? haloRest);
    }

    /// La pilule n'a de contenu que pour une alerte : au repos, l'île n'est qu'un trait.
    /// Le contenu est posé tout de suite à sa place finale (largeur de la pilule formée), sans
    /// glisser ni grossir : la découpe de l'île le révèle, et il arrive en fondu. Il repart en
    /// fondu, plus vite, pendant qu'elle rentre.
    void UpdateClosedContent()
    {
        var content = model.State == IslandState.Closed && !model.IsCompact ? model.Displayed as IClosedContent : null;
        if (ReferenceEquals(content, shownClosed)) return;
        shownClosed = content;
        var animate = SystemParameters.ClientAreaAnimation;

        if (content is not null)
        {
            // La pilule garde 10 de marge de chaque côté pour ses icônes.
            ClosedLayer.Width = Math.Max(model.Shape.Width - 20, 0);
            ClosedLeft.Content = content.Left;
            ClosedRight.Content = content.Right;
            FadeClosedContent(1, TimeSpan.FromSeconds(animate ? 0.35 : 0.15), TimeSpan.FromSeconds(animate ? 0.1 : 0));
            return;
        }
        var fade = FadeClosedContent(0, TimeSpan.FromSeconds(animate ? 0.18 : 0.1), TimeSpan.Zero);
        // Retiré seulement une fois effacé, si aucune autre alerte n'est arrivée entre-temps.
        fade.Completed += (_, _) =>
        {
            if (shownClosed is not null) return;
            ClosedLeft.Content = null;
            ClosedRight.Content = null;
        };
    }

    DoubleAnimation FadeClosedContent(double opacity, TimeSpan duration, TimeSpan delay)
    {
        DoubleAnimation To() => new(opacity, duration) { BeginTime = delay, EasingFunction = new CubicEase { EasingMode = EasingMode.EaseOut } };
        var fade = To();
        ClosedLeft.BeginAnimation(OpacityProperty, fade);
        ClosedRight.BeginAnimation(OpacityProperty, To());
        return fade;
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

        // 0 fermée, 1 ouverte : le contenu fermé s'efface vite, le contenu ouvert apparaît à la fin.
        var openness = Math.Clamp((h - IslandModel.ClosedHeight) / (IslandModel.OpenHeight * model.OpenScale - IslandModel.ClosedHeight), 0, 1);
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
        if (hide == hiddenForFullscreen) return;
        hiddenForFullscreen = hide;
        if (hide)
        {
            peekEnd = DateTime.MinValue;
            model.State = IslandState.Closed;
        }
        else Visibility = Visibility.Visible;

        // L'île (le trait) s'efface et revient en fondu ; cachée seulement une fois le fondu fini.
        var fade = new DoubleAnimation(hide ? 0 : 1, TimeSpan.FromSeconds(SystemParameters.ClientAreaAnimation ? 0.4 : 0.15))
        {
            EasingFunction = new SineEase { EasingMode = EasingMode.EaseInOut },
        };
        if (hide) fade.Completed += (_, _) => { if (hiddenForFullscreen) Visibility = Visibility.Hidden; };
        BeginAnimation(OpacityProperty, fade);
    }

    void CheckMouse()
    {
        if (!IsLoaded) return;
        CheckFullscreen();
        if (hiddenForFullscreen || !NativeMethods.GetCursorPos(out var p)) return;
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
