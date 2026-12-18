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
        PlaceBelowGap();
        // Autre écran, autre échelle : Windows redimensionne la fenêtre, on la recentre ensuite.
        DpiChanged += (_, _) => { PlaceBelowGap(); Dispatcher.BeginInvoke(Reposition); };
        BackdropBrush.EndPoint = new Point(0, IslandModel.OpenHeight);
        OpenLayer.Width = model.OpenSize.Width - 2 * OpenSideInset;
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
            Reposition();
            UpdateGlass();
            UpdateClosedContent();
            mouseTimer.Start();
            wheelHook = new WheelHook(OnGlobalWheel);
        };
        SystemEvents.DisplaySettingsChanged += OnDisplaySettingsChanged;
        Closed += (_, _) =>
        {
            SystemEvents.DisplaySettingsChanged -= OnDisplaySettingsChanged;
            wheelHook?.Dispose();
        };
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

    /// Glissement à deux doigts (ou molette) sur l'île ouverte : vrai quand les doigts descendent.
    /// Un seul évènement par geste.
    public event Action<bool>? Swiped;

    /// Glissement horizontal sur l'île, ouverte ou fermée : vrai quand les doigts vont vers la gauche (morceau suivant).
    public event Action<bool>? SwipedSideways;

    readonly SwipeAccumulator verticalSwipe = new();
    readonly SwipeAccumulator closedSwipe = new();
    readonly SwipeAccumulator sidewaysSwipe = new();
    WheelHook? wheelHook;

    // « Mouvement inversé » : tous les gestes changent de sens.
    int Direction => settings().NaturalMovement ? -1 : 1;

    protected override void OnMouseWheel(MouseWheelEventArgs e)
    {
        base.OnMouseWheel(e);
        // Déjà pris par un élément de la page (la règle du minuteur).
        if (e.Handled || model.State != IslandState.Open) return;
        e.Handled = true;
        // Doigts vers le bas : Windows fait monter la page, comme une molette tournée vers le haut (Delta > 0).
        var sign = verticalSwipe.Add(e.Delta * Direction, DateTime.UtcNow);
        if (sign != 0) Swiped?.Invoke(sign > 0);
    }

    /// Molette vue partout à l'écran (WheelHook) : l'île fermée laisse passer la souris, ses gestes sont pris ici.
    /// Île ouverte, le vertical passe par OnMouseWheel (la règle du minuteur peut le garder).
    void OnGlobalWheel(bool horizontal, int delta, NativeMethods.POINT p)
    {
        if (hiddenForFullscreen || !IsUnderCursor(p.X, p.Y)) return;
        var now = DateTime.UtcNow;
        if (horizontal)
        {
            // Défilement vers la droite (Delta > 0) : les doigts vont vers la gauche.
            var sign = sidewaysSwipe.Add(delta * Direction, now);
            if (sign != 0) SwipedSideways?.Invoke(sign > 0);
            return;
        }
        if (model.State == IslandState.Open || !settings().SwipeToOpen) return;
        if (closedSwipe.Add(delta * Direction, now) > 0) model.State = IslandState.Open;
    }

    /// Ouvre l'île (raccourci clavier) jusqu'à un clic en dehors, ou jusqu'à ce que la souris y entre puis en sorte ;
    /// la referme si elle est ouverte.
    public void Toggle()
    {
        if (model.State == IslandState.Open) { Dismiss(); return; }
        peekEnd = DateTime.MaxValue;
        model.State = IslandState.Open;
    }

    /// Nouvelle page après un glissement : elle arrive du côté d'où viennent les doigts, floue et
    /// transparente, puis se précise, comme à l'ouverture de l'île.
    public void SlideInOpenContent(bool fromTop)
    {
        if (!SystemParameters.ClientAreaAnimation) return;
        var duration = TimeSpan.FromSeconds(0.3);
        var ease = new CubicEase { EasingMode = EasingMode.EaseOut };
        var move = new TranslateTransform();
        OpenLayer.RenderTransform = move;
        move.BeginAnimation(TranslateTransform.YProperty, new DoubleAnimation(fromTop ? -24 : 24, 0, duration) { EasingFunction = ease });
        OpenLayer.Effect = openBlur;
        var fade = new DoubleAnimation(0, 1, duration) { EasingFunction = ease };
        fade.Completed += (_, _) => { if (wasOpen) OpenLayer.Effect = null; };
        OpenLayer.BeginAnimation(OpacityProperty, fade);
        openBlur.BeginAnimation(BlurEffect.RadiusProperty, new DoubleAnimation(ContentClosedBlur, 0, duration) { EasingFunction = ease });
    }

    /// Marge du contenu ouvert à gauche et à droite.
    const double OpenSideInset = 18;

    /// L'utilisateur a fini de redimensionner l'île (en tirant un coin, ou double-clic pour la taille d'origine).
    public event Action<Size2>? SizeChosen;

    // Vrai pendant le geste, puis jusqu'à ce que l'île ait rejoint la taille demandée.
    bool resizing;
    bool dragging;
    Point dragStart;
    Size2 dragStartSize;
    int dragSide;
    // Taille sous la souris ; l'île la rejoint en douceur, comme la barre de progression.
    Size2 resizeTarget;
    TimeSpan? lastResizeFrame;
    // Environ 0,3 s pour rejoindre la souris (95 % en trois fois cette durée).
    const double ResizeTimeConstant = 0.1;
    static readonly TimeSpan KeepOpenAfterResize = TimeSpan.FromSeconds(3);

    void OnGripDown(object sender, MouseButtonEventArgs e)
    {
        e.Handled = true;
        PressHandle(sender, true);
        // Double-clic : retour en douceur à la taille d'origine.
        if (e.ClickCount == 2)
        {
            StartResize(new(IslandModel.OpenWidth, IslandModel.OpenHeight));
            return;
        }
        dragging = true;
        dragStart = e.GetPosition(this);
        dragStartSize = model.OpenSize;
        dragSide = ReferenceEquals(sender, GripLeft) ? -1 : 1;
        StartResize(dragStartSize);
        ((UIElement)sender).CaptureMouse();
    }

    /// L'île est centrée : tirer un coin vers l'extérieur l'élargit des deux côtés, d'où le × 2.
    /// La largeur suit le geste de côté, la hauteur le geste vers le bas, chacune de son côté.
    void OnGripMove(object sender, MouseEventArgs e)
    {
        if (!dragging) return;
        var d = e.GetPosition(this) - dragStart;
        resizeTarget = new(Math.Clamp(dragStartSize.Width + 2 * dragSide * d.X, IslandModel.MinOpenWidth, IslandModel.MaxOpenWidth),
            Math.Clamp(dragStartSize.Height + d.Y, IslandModel.MinOpenHeight, IslandModel.MaxOpenHeight));
    }

    void OnGripUp(object sender, MouseButtonEventArgs e)
    {
        e.Handled = true;
        ((UIElement)sender).ReleaseMouseCapture();
    }

    // Souris relâchée : l'île finit de rejoindre la taille, puis elle est enregistrée (OnResizeFrame).
    void OnGripReleased(object sender, MouseEventArgs e)
    {
        dragging = false;
        PressHandle(sender, false);
        OnGripHover(sender, e);
    }

    /// La poignée d'un coin apparaît au survol de ce coin et reste pendant qu'on le tire.
    void OnGripHover(object sender, MouseEventArgs e)
    {
        var grip = (UIElement)sender;
        ShowHandle(ReferenceEquals(grip, GripLeft), grip.IsMouseOver || grip.IsMouseCaptured);
    }

    // Les poignées débordent de l'île de 7 sur les côtés et en bas (voir IslandWindow.xaml).
    const double HandleOverhang = 7;

    /// Comme sur l'iPhone, la poignée grossit un peu avec un petit rebond quand on appuie, et revient en douceur.
    void PressHandle(object grip, bool pressed)
    {
        var scale = ReferenceEquals(grip, GripLeft) ? HandleLeftScale : HandleRightScale;
        ScaleHandle(scale, pressed ? 1.15 : 1, pressed ? 0.3 : 0.35, new BackEase { EasingMode = EasingMode.EaseOut, Amplitude = pressed ? 0.6 : 0.3 });
    }

    /// Au survol du coin, la poignée surgit en rebondissant (petite puis à sa taille, avec un léger dépassement,
    /// comme un ressort) ; elle repart en rapetissant et en s'effaçant.
    void ShowHandle(bool left, bool show)
    {
        var (handle, scale) = left ? (HandleLeft, HandleLeftScale) : (HandleRight, HandleRightScale);
        var i = left ? 0 : 1;
        if (handleShown[i] == show) return;
        handleShown[i] = show;
        // Repart de petit, sauf si elle était encore en train de s'effacer.
        if (show && handle.Opacity == 0) { scale.BeginAnimation(ScaleTransform.ScaleXProperty, null); scale.BeginAnimation(ScaleTransform.ScaleYProperty, null); scale.ScaleX = scale.ScaleY = 0.5; }
        handle.BeginAnimation(OpacityProperty, new DoubleAnimation(show ? 1 : 0, TimeSpan.FromSeconds(show ? 0.12 : 0.2)));
        if (show) ScaleHandle(scale, 1, 0.4, new BackEase { EasingMode = EasingMode.EaseOut, Amplitude = 0.7 });
        else ScaleHandle(scale, 0.7, 0.2, new CubicEase { EasingMode = EasingMode.EaseIn });
    }

    readonly bool[] handleShown = new bool[2];

    static void ScaleHandle(ScaleTransform scale, double to, double seconds, IEasingFunction ease)
    {
        var anim = new DoubleAnimation(to, TimeSpan.FromSeconds(seconds)) { EasingFunction = ease };
        scale.BeginAnimation(ScaleTransform.ScaleXProperty, anim);
        scale.BeginAnimation(ScaleTransform.ScaleYProperty, anim);
    }

    void StartResize(Size2 target)
    {
        resizeTarget = target;
        if (resizing) return;
        resizing = true;
        lastResizeFrame = null;
        CompositionTarget.Rendering += OnResizeFrame;
    }

    void OnResizeFrame(object? sender, EventArgs e)
    {
        var now = ((RenderingEventArgs)e).RenderingTime;
        var dt = lastResizeFrame is { } last ? (now - last).TotalSeconds : 0;
        lastResizeFrame = now;
        var k = 1 - Math.Exp(-dt / ResizeTimeConstant);
        var size = model.OpenSize;
        var next = new Size2(size.Width + (resizeTarget.Width - size.Width) * k, size.Height + (resizeTarget.Height - size.Height) * k);
        var arrived = Math.Abs(resizeTarget.Width - next.Width) < 0.5 && Math.Abs(resizeTarget.Height - next.Height) < 0.5;
        if (!dragging && arrived)
        {
            model.OpenSize = resizeTarget;
            CompositionTarget.Rendering -= OnResizeFrame;
            resizing = false;
            // La souris est souvent restée hors de l'île : elle reste ouverte un moment. Si la souris y
            // revient, elle se ferme ensuite comme d'habitude, en la quittant.
            peekEnd = DateTime.Now + KeepOpenAfterResize;
            SizeChosen?.Invoke(model.OpenSize);
            return;
        }
        model.OpenSize = next;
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
        // Style Couleur : la couleur choisie monte du bas, pleine ; Verre : rien, le flou se voit.
        var fromTop = style == MusicColorStyle.Gradient && islandStyle is not IslandStyle.Solid;
        var tint = islandStyle switch
        {
            IslandStyle.Solid => (Color: islandColor, Alpha: (byte)0xFF),
            IslandStyle.Glass => (Color: NeutralAccent, Alpha: (byte)0),
            _ => style switch
            {
                null => (Color: NeutralAccent, Alpha: TintAlpha),
                MusicColorStyle.Gradient => (Color: accent ?? NeutralAccent, Alpha: TintAlpha),
                _ => (Color: accent ?? NeutralAccent, Alpha: (byte)0),
            },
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

    IslandStyle islandStyle = IslandStyle.Black;
    Color islandColor;
    double glassShade = 0.25;
    bool transparentWhenClosed;
    // Multicolore : le dégradé tourne sur lui-même, un tour en 4 secondes, comme chez Sami.
    readonly RotateTransform rainbowTurn = new() { CenterX = 0.5, CenterY = 0.5 };
    static readonly Color[] RainbowColors = [Colors.Red, Colors.Orange, Colors.Yellow, Color.FromRgb(0x30, 0xD1, 0x58),
        Colors.Cyan, Color.FromRgb(0x0A, 0x84, 0xFF), Color.FromRgb(0xBF, 0x5A, 0xF2), Color.FromRgb(0xFF, 0x37, 0x5F), Colors.Red];
    bool glassOn;

    /// Apparence de l'île ouverte (réglage Général) et fond transparent au repos.
    public void SetAppearance(IslandStyle style, Color color, double shade, bool transparent)
    {
        glassShade = shade;
        transparentWhenClosed = transparent;
        if (style != islandStyle || color != islandColor)
        {
            islandStyle = style;
            islandColor = color;
            Brush? border = style switch
            {
                IslandStyle.Neon => new SolidColorBrush(color),
                IslandStyle.Rainbow => RainbowBrush(),
                _ => null,
            };
            StyleGlow.Stroke = StyleBorder.Stroke = border;
            StyleGlow.Visibility = StyleBorder.Visibility = border is null ? Visibility.Collapsed : Visibility.Visible;
            // Le fond suit le nouveau style.
            if (shownBackdrop is { } shown) { shownBackdrop = null; SetBackdrop(shown.Style, shown.Accent); }
        }
        UpdateRainbowSpin();
        UpdateGlass();
        ApplyFrame();
    }

    Brush RainbowBrush()
    {
        var brush = new LinearGradientBrush { StartPoint = new Point(0, 0), EndPoint = new Point(1, 1), RelativeTransform = rainbowTurn };
        for (var i = 0; i < RainbowColors.Length; i++) brush.GradientStops.Add(new GradientStop(RainbowColors[i], i / (RainbowColors.Length - 1.0)));
        return brush;
    }

    /// L'arc-en-ciel ne tourne que dans l'île ouverte, et reste fixe si Windows réduit les animations. Il ne se met à
    /// tourner qu'une fois l'île arrêtée : redessiner son halo à chaque image pendant l'ouverture fait sauter des images
    /// à Windows, et le rebond de l'île passait entre elles.
    void UpdateRainbowSpin()
    {
        var spin = islandStyle == IslandStyle.Rainbow && model.State == IslandState.Open && SystemParameters.ClientAreaAnimation;
        if (spin == rainbowTurn.HasAnimatedProperties || spin && isAnimating) return;
        rainbowTurn.BeginAnimation(RotateTransform.AngleProperty,
            spin ? new DoubleAnimation(0, 360, TimeSpan.FromSeconds(4)) { RepeatBehavior = RepeatBehavior.Forever } : null);
    }

    GlassWindow? glass;
    // 0 : verre caché sous le noir de l'île ; 1 : verre visible (voir OnRendering).
    double glassClarity;

    /// Verre : flou de ce qu'il y a derrière l'île (fenêtre à part, voir GlassWindow). Il reste là tant que le style est
    /// choisi, même île fermée (caché par son noir) : il n'apparaît pas en retard au début de l'ouverture.
    void UpdateGlass()
    {
        var on = islandStyle == IslandStyle.Glass && IsLoaded;
        if (on == glassOn) return;
        glassOn = on;
        if (!on) { glass?.Hide(); glassClarity = 0; return; }
        glass ??= new GlassWindow();
        glass.Show();
        CoverWithGlass();
        StartAnimation();
    }

    /// Le verre couvre toute la fenêtre de l'île, en pixels de l'écran.
    void CoverWithGlass()
    {
        if (!glassOn || glass is null) return;
        var hwnd = new WindowInteropHelper(this).Handle;
        if (!NativeMethods.GetWindowRect(hwnd, out var r)) return;
        glass.Cover(hwnd, new Int32Rect(r.Left, r.Top, r.Right - r.Left, r.Bottom - r.Top));
    }

    /// Écart sous le haut de l'écran, arrondi au pixel : 5 points font 6,25 pixels à 125 %, et le haut et le bas de
    /// l'île tombaient entre deux pixels (un liseré sombre entre l'île et le halo, absent sur les côtés).
    double Gap
    {
        get
        {
            var scale = VisualTreeHelper.GetDpi(this).DpiScaleY;
            return Math.Round(IslandModel.FloatingGap * scale) / scale;
        }
    }

    void PlaceBelowGap()
    {
        IslandPath.Margin = IslandFill.Margin = StyleBorder.Margin = ContentHost.Margin = Handles.Margin = new Thickness(0, Gap, 0, 0);
        // Bord Néon / Multicolore : un nombre pair de pixels, à cheval sur le bord (2 points font 2,5 pixels à 125 %,
        // et le demi-pixel dessinait une rangée sombre).
        var scale = VisualTreeHelper.GetDpi(this).DpiScaleY;
        StyleBorder.StrokeThickness = Math.Max(1, Math.Round(scale)) * 2 / scale;
    }

    double lastBody = 1;
    (double W, double H, double R) lastShape;

    /// Opacité du noir de l'île et du verre (voir OnRendering), sur la dernière forme dessinée.
    void ApplyGlassFade()
    {
        // Courbe adoucie aux deux bouts : le noir commence et finit de s'éclaircir en douceur.
        var clarity = glassClarity * glassClarity * (3 - 2 * glassClarity);
        // Verre : le noir de l'île s'éclaircit jusqu'au voile choisi (0,95 : le noir de IslandFill).
        IslandFill.Opacity = lastBody * (islandStyle == IslandStyle.Glass ? 1 + (glassShade / 0.95 - 1) * clarity : 1);
        // Le verre apparaît d'un coup, encore caché sous le noir : un fondu du verre laisserait voir le fond net à travers.
        if (glassOn) ShapeGlass(lastShape.W, lastShape.H, lastShape.R, hiddenForFullscreen || glassClarity == 0 ? 0 : lastBody);
    }

    /// La découpe du verre suit la forme de l'île, à chaque image.
    void ShapeGlass(double w, double h, double r, double opacity)
    {
        var dpi = VisualTreeHelper.GetDpi(this);
        glass?.SetShape(new Rect((Width - w) / 2 * dpi.DpiScaleX, Gap * dpi.DpiScaleY, w * dpi.DpiScaleX, h * dpi.DpiScaleY),
            r * dpi.DpiScaleX, opacity);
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
    // Le contour de l'île ouverte prend la même couleur que le halo, au même rythme.
    void FadeHalo(Color to)
    {
        var fade = new ColorAnimation(to, TimeSpan.FromSeconds(0.7)) { EasingFunction = new SineEase { EasingMode = EasingMode.EaseInOut } };
        Halo.BeginAnimation(DropShadowEffect.ColorProperty, fade);
        OutlineBrush.BeginAnimation(SolidColorBrush.ColorProperty, fade);
    }

    /// Ferme l'île tout de suite ; elle ne se rouvre qu'après que la souris en est sortie.
    /// Tant que c'est vrai, l'île ouverte ne se ferme pas quand la souris la quitte, seulement sur un clic en dehors.
    public bool StaysOpen { get; set; }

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
        Dispatcher.BeginInvoke(Reposition);

    /// En haut au milieu de l'écran choisi (réglage Écran), sinon de l'écran principal. Placée en pixels de l'écran :
    /// avec des écrans à des échelles différentes, les unités WPF ne disent pas sur lequel on tombe.
    public void Reposition()
    {
        var hwnd = new WindowInteropHelper(this).Handle;
        if (hwnd == 0) return;
        var screens = System.Windows.Forms.Screen.AllScreens;
        var screen = screens.FirstOrDefault(s => s.DeviceName == settings().Display) ?? System.Windows.Forms.Screen.PrimaryScreen ?? screens[0];
        var bounds = screen.Bounds;
        var scale = NativeMethods.MonitorScale(bounds.X + bounds.Width / 2, bounds.Y + bounds.Height / 2);
        int w = (int)Math.Round(Width * scale), h = (int)Math.Round(Height * scale);
        var x = bounds.X + (bounds.Width - w) / 2;
        if (NativeMethods.GetWindowRect(hwnd, out var r) && r.Left == x && r.Top == bounds.Y && r.Right - r.Left == w) return;
        NativeMethods.SetWindowPos(hwnd, 0, x, bounds.Y, w, h, NativeMethods.SWP_NOZORDER | NativeMethods.SWP_NOACTIVATE);
        CoverWithGlass();
    }

    /// Le point (en pixels de l'écran) est dans la zone de survol de l'île.
    bool IsUnderCursor(int x, int y)
    {
        var hwnd = new WindowInteropHelper(this).Handle;
        if (hwnd == 0 || !NativeMethods.GetWindowRect(hwnd, out var r)) return false;
        var scale = VisualTreeHelper.GetDpi(this).DpiScaleX;
        double dx = (x - r.Left) / scale, dy = (y - r.Top) / scale;
        var area = model.HoverArea;
        // Le bas de la zone est inclus : avec une bande de 6 de haut, chaque unité compte.
        return dx >= (Width - area.Width) / 2 && dx <= (Width + area.Width) / 2 && dy >= 0 && dy <= area.Height;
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
        // Pendant qu'on tire un coin, la taille est déjà lissée (OnResizeFrame) : pas de ressort en plus.
        if (resizing) { width.SnapTo(shape.Width); height.SnapTo(shape.Height); radius.SnapTo(shape.Radius); }
        OpenLayer.Width = model.OpenSize.Width - 2 * OpenSideInset;
        Grips.Width = shape.Width;
        Grips.Height = shape.Height;
        Handles.Width = shape.Width + 2 * HandleOverhang;
        Handles.Height = shape.Height + HandleOverhang;
        // Les poignées rentrent un peu, pour rester dans les coins arrondis.
        GripLeft.Margin = GripRight.Margin = new Thickness(shape.Radius * 0.2);
        var isOpen = model.State == IslandState.Open;
        // Le contenu ouvert suit la hauteur de l'île (ligne de volume dépliée ou non), même marge en bas qu'en haut.
        // Il grandit tout de suite mais ne rapetisse pas : la ligne repliée s'efface pendant que l'île rentre,
        // la découpe à la forme de l'île cache le reste.
        if (isOpen && (!wasOpen || resizing || OpenLayerHeight > OpenLayer.Height)) OpenLayer.Height = OpenLayerHeight;
        OpenLayer.IsHitTestVisible = isOpen;
        Grips.IsHitTestVisible = isOpen;
        if (!isOpen) { ShowHandle(true, false); ShowHandle(false, false); }
        SetClickThrough(!isOpen);
        if (isOpen != wasOpen) AnimateOpenContent(isOpen);
        wasOpen = isOpen;
        UpdateGlass();
        StartAnimation();
        UpdateRainbowSpin();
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

        var wasSettled = width.IsSettled && height.IsSettled && radius.IsSettled;
        var (lastW, lastH) = (width.Value, height.Value);
        width.Step(dt);
        height.Step(dt);
        radius.Step(dt);
        // Verre : le flou se met à jour avant le dessin de l'île, il déborderait pendant qu'elle bouge. Il s'éclaircit
        // donc en 0,3 s une fois l'île arrêtée, ouverte, et redevient noir en 0,1 s dès qu'elle bouge.
        // « Arrêtée » : à 1,5 près de sa taille et presque immobile (sinon on la figerait en plein rebond, quand elle
        // repasse par sa taille) ; la fin du rebond est sautée, pour que le fondu ne redessine pas l'île.
        var nearlyStill = Math.Abs(width.Target - width.Value) < 1.5 && Math.Abs(height.Target - height.Value) < 1.5
            && Math.Abs(width.Value - lastW) < 0.15 && Math.Abs(height.Value - lastH) < 0.15;
        var clear = glassOn && nearlyStill && !resizing && model.State == IslandState.Open ? 1 : 0;
        if (clear == 1) { width.SnapTo(width.Target); height.SnapTo(height.Target); radius.SnapTo(radius.Target); }
        var settled = width.IsSettled && height.IsSettled && radius.IsSettled;
        glassClarity = clear > glassClarity ? Math.Min(1, glassClarity + dt / 0.3) : Math.Max(0, glassClarity - dt / 0.1);
        // Ressort arrêté : on ne redessine l'île que si sa taille a bougé (coin tiré), sinon seul le fondu du verre change.
        ApplyFrame(onlyIfMoved: wasSettled && settled);

        if (settled && glassClarity == clear)
        {
            CompositionTarget.Rendering -= OnRendering;
            isAnimating = false;
            UpdateRainbowSpin();
        }
    }


    // Contour discret : un trait, pas une lumière.
    const double OutlineOpacity = 0.35;

    void ApplyFrame(bool onlyIfMoved = false)
    {
        // Pixels entiers de l'écran (largeur paire : l'île reste centrée sur un pixel) : sinon, à la fin du rebond, le
        // bord tombe entre deux pixels et dessine une ligne floue qui disparaît quand le ressort s'arrête.
        // On arrondit l'écart à la taille finale, pas la taille : la lente fin du ressort (moins d'un demi-pixel) ne
        // fait plus passer le bord d'une ligne à l'autre une fois le rebond fini.
        var dpi = VisualTreeHelper.GetDpi(this);
        static double Snap(Spring s, double scale, double step) =>
            (Math.Round(s.Target * scale / step) + Math.Round((s.Value - s.Target) * scale / step)) * step / scale;
        var w = Math.Max(Snap(width, dpi.DpiScaleX, 2), 1);
        var h = Math.Max(Snap(height, dpi.DpiScaleY, 1), 1);
        // Pendant le ressort, le rayon peut dépasser la moitié de la hauteur : on le borne.
        var r = Math.Clamp(radius.Value, 0, Math.Min(w, h) / 2);
        // Même forme qu'à l'image précédente : seule l'opacité du noir change (redessiner l'île et son halo saccade).
        if (onlyIfMoved && lastShape == (w, h, r)) { ApplyGlassFade(); return; }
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
        var island = new RectangleGeometry(new Rect((Width - w) / 2, Gap, w, h), r, r);
        var halo = new CombinedGeometry(GeometryCombineMode.Exclude, new RectangleGeometry(new Rect(0, 0, Width, Height)), island);
        halo.Freeze();
        HaloHost.Clip = halo;

        // 0 fermée, 1 ouverte : le contenu fermé s'efface vite, le contenu ouvert apparaît à la fin.
        var openness = Math.Clamp((h - IslandModel.ClosedHeight) / (model.OpenSize.Height - IslandModel.ClosedHeight), 0, 1);
        // Le contenu de la pilule n'apparaît que quand le trait a presque pris sa hauteur.
        var pillness = Math.Clamp((h - 2 * IslandModel.CompactHeight) / (IslandModel.ClosedHeight - 2 * IslandModel.CompactHeight), 0, 1);
        ClosedLayer.Opacity = h <= IslandModel.ClosedHeight ? pillness : Math.Clamp(1 - openness * 3, 0, 1);
        // Le fond coloré n'existe que dans l'île ouverte : il apparaît à mesure qu'elle s'ouvre.
        Backdrop.Opacity = openness;
        // Fond transparent au repos : le trait et son halo n'apparaissent qu'en s'ouvrant, sauf pour une alerte ou un minuteur.
        var body = transparentWhenClosed && model.Displayed is not IClosedContent && timerElapsed is null ? openness : 1;
        lastBody = body;
        lastShape = (w, h, r);
        ApplyGlassFade();
        // Le halo n'entoure que l'île fermée ; ouverte, il laisse la place à un fin contour, tracé à
        // l'intérieur du bord (la découpe du contenu couperait sa moitié extérieure).
        Halo.Opacity = (1 - openness) * body;
        TimerHaloPath.Opacity = 1 - openness;
        TimerOutline.Opacity = openness * OutlineOpacity;
        // Couleur, Néon et Multicolore ont leur propre bord ou fond : pas de contour gris par-dessus.
        Outline.Opacity = islandStyle is IslandStyle.Solid or IslandStyle.Neon or IslandStyle.Rainbow ? 0 : openness * OutlineOpacity;
        // Néon et Multicolore : bord net et halo de couleur, qui apparaissent avec l'île ouverte.
        StyleBorder.Opacity = StyleGlow.Opacity = openness;
        if (openness > 0)
        {
            var outline = new RectangleGeometry(new Rect(1, 1, w - 2, h - 2), Math.Max(r - 1, 0), Math.Max(r - 1, 0));
            outline.Freeze();
            Outline.Data = outline;
            StyleBorder.Data = shape;
            Outline.Width = TimerOutline.Width = StyleBorder.Width = w;
            Outline.Height = TimerOutline.Height = StyleBorder.Height = h;
            if (StyleGlow.Visibility == Visibility.Visible) StyleGlow.Data = island;
        }
        // Plein écran : le verre disparaît avec l'île.
        UpdateTimerSweep(w, h, r);
    }

    double? timerElapsed;

    /// Part écoulée du minuteur (0 à 1) : le halo et le contour passent de l'orange au gris, dans le sens des
    /// aiguilles d'une montre depuis le haut au milieu. null : pas de minuteur, le halo reste d'une couleur.
    public double? TimerElapsed
    {
        set
        {
            if (value == timerElapsed) return;
            timerElapsed = value;
            ApplyFrame();
        }
    }

    void UpdateTimerSweep(double w, double h, double r)
    {
        TimerHaloPath.Visibility = TimerOutline.Visibility = timerElapsed is null ? Visibility.Collapsed : Visibility.Visible;
        if (timerElapsed is not { } elapsed) return;
        // Sur le trait (6 de haut), un halo épais déborderait de l'autre côté, sous le noir, là où le minuteur est
        // déjà passé : le trait orange s'affine et se floute moins à mesure que l'île est basse.
        var tall = Math.Clamp((h - IslandModel.CompactHeight) / (IslandModel.ClosedHeight - IslandModel.CompactHeight), 0, 1);
        TimerHaloPath.StrokeThickness = 2.5 + 5.5 * tall;
        TimerHaloBlur.Radius = 5 + 7 * tall;
        // Le halo est dans la fenêtre entière (l'île centrée, 5 plus bas) ; le contour, dans l'île, 1 en retrait.
        TimerHaloPath.Data = AlongEdge(w, h, r, elapsed, (Width - w) / 2, Gap);
        TimerOutline.Data = AlongEdge(w - 2, h - 2, Math.Max(r - 1, 0), elapsed, 1, 1);
    }

    /// Trait le long du bord de l'île, de `from` (part du tour depuis le haut au milieu) jusqu'au haut au milieu.
    static Geometry AlongEdge(double w, double h, double r, double from, double x, double y)
    {
        var geometry = new StreamGeometry();
        if (from < 1)
        {
            using var context = geometry.Open();
            var steps = Math.Max(2, (int)Math.Ceiling((1 - from) * 240));
            Point At(int i) { var p = IslandPerimeter.PointAt(w, h, r, from + (1 - from) * i / steps); return new(x + p.X, y + p.Y); }
            context.BeginFigure(At(0), false, false);
            var points = new List<Point>(steps);
            for (var i = 1; i <= steps; i++) points.Add(At(i));
            context.PolyLineTo(points, true, true);
        }
        geometry.Freeze();
        return geometry;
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
        var hide = settings().HideInFullscreen && FullscreenPolicy.ShouldHideIsland((UserNotificationState)state);
        if (hide == hiddenForFullscreen) return;
        hiddenForFullscreen = hide;
        ApplyFrame();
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

        var isOpen = model.State == IslandState.Open;
        // Un menu ouvert ou un glissement en cours tient la souris : l'île reste ouverte même si elle en sort.
        // Seulement île ouverte : un glissement dans la fenêtre des réglages ne doit pas l'ouvrir.
        // Pendant un redimensionnement aussi, jusqu'à ce que l'île ait fini de suivre la souris.
        var inside = isOpen && (Mouse.Captured is not null || resizing) || IsUnderCursor(p.X, p.Y);
        var now = DateTime.Now;
        // Île tenue ouverte (choix d'un minuteur, ou ouverte au clavier) : un clic en dehors la ferme.
        if (isOpen && (StaysOpen || peekEnd == DateTime.MaxValue))
        {
            const int LeftButton = 0x01;
            if (!inside && (NativeMethods.GetAsyncKeyState(LeftButton) & 0x8000) != 0) { Dismiss(); return; }
            if (StaysOpen) return;
        }

        if (isOpen)
        {
            if (inside) peekEnd = DateTime.MinValue;
            else if (now >= peekEnd) model.State = IslandState.Closed;
        }
        // « Ouvrir au survol » désactivé : seuls le balayage et le raccourci ouvrent l'île.
        else if (hoverTimer.Update(inside && settings().ExpandOnHover, now, TimeSpan.FromSeconds(settings().HoverDelaySeconds)))
        {
            model.State = IslandState.Open;
        }
    }
}
