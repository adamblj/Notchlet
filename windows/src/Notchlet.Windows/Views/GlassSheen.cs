using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using System.Windows.Media.Effects;
using Notchlet.Core;

namespace Notchlet.Windows.Views;

/// Reflet de verre façon Liquid Glass, posé par-dessus une pastille (un `Button`) : une lumière
/// douce suit la souris, le bord s'éclaire du côté de la souris et s'éteint à l'opposé, l'ombre
/// (élément « ShadowCaster » du modèle) glisse à l'opposé, et la pastille grossit un peu au survol,
/// s'enfonce à l'appui, puis revient avec un léger rebond. Tout passe par des ressorts.
sealed class GlassSheen : FrameworkElement
{
    const double HoverScale = 1.03, PressedScale = 0.97;

    readonly Spring x = new(0.25, 0.9), y = new(0.25, 0.9);
    readonly Spring glow = new(0.3, 1.0);
    readonly Spring scale = new(0.35, 0.55);
    readonly DropShadowEffect shadow = new() { Color = Colors.Black, BlurRadius = 16, ShadowDepth = 0, Opacity = 0 };
    Button? button;
    ScaleTransform? buttonScale;
    bool running;
    TimeSpan lastFrame;

    public GlassSheen()
    {
        IsHitTestVisible = false;
        scale.SnapTo(1);
        Loaded += (_, _) => Attach();
        Unloaded += (_, _) => Detach();
    }

    public double CornerRadius { get; set; }

    static bool Animated => SystemParameters.ClientAreaAnimation;

    void Attach()
    {
        button = FindButton();
        if (button is null) return;
        buttonScale = new ScaleTransform(1, 1);
        button.RenderTransformOrigin = new Point(0.5, 0.5);
        button.RenderTransform = buttonScale;
        if (button.Template.FindName("ShadowCaster", button) is UIElement caster) caster.Effect = shadow;
        button.MouseEnter += OnEnter;
        button.MouseMove += OnMove;
        button.MouseLeave += OnLeave;
        button.PreviewMouseLeftButtonDown += OnPress;
        button.PreviewMouseLeftButtonUp += OnPress;
    }

    void Detach()
    {
        if (button is not null)
        {
            button.MouseEnter -= OnEnter;
            button.MouseMove -= OnMove;
            button.MouseLeave -= OnLeave;
            button.PreviewMouseLeftButtonDown -= OnPress;
            button.PreviewMouseLeftButtonUp -= OnPress;
        }
        Stop();
    }

    Button? FindButton()
    {
        DependencyObject? node = this;
        while (node is not null and not Button) node = VisualTreeHelper.GetParent(node);
        return node as Button;
    }

    void OnEnter(object sender, System.Windows.Input.MouseEventArgs e)
    {
        // La lumière part de la souris, pas de l'endroit où elle s'était éteinte.
        var p = Animated ? e.GetPosition(this) : new Point(ActualWidth / 2, ActualHeight / 2);
        x.SnapTo(p.X);
        y.SnapTo(p.Y);
        Retarget(e);
    }

    void OnMove(object sender, System.Windows.Input.MouseEventArgs e) => Retarget(e);

    void OnLeave(object sender, System.Windows.Input.MouseEventArgs e)
    {
        glow.Target = 0;
        scale.Target = 1;
        Start();
    }

    void OnPress(object sender, System.Windows.Input.MouseButtonEventArgs e) => Retarget(e);

    void Retarget(System.Windows.Input.MouseEventArgs e)
    {
        if (Animated)
        {
            var p = e.GetPosition(this);
            x.Target = p.X;
            y.Target = p.Y;
        }
        glow.Target = 1;
        scale.Target = e.LeftButton == System.Windows.Input.MouseButtonState.Pressed ? PressedScale : HoverScale;
        Start();
    }

    void Start()
    {
        if (!Animated)
        {
            // Animations réduites : tout se place d'un coup, la lumière reste au centre.
            foreach (var spring in new[] { x, y, glow, scale }) spring.SnapTo(spring.Target);
            Apply();
            return;
        }
        if (running) return;
        running = true;
        lastFrame = TimeSpan.Zero;
        CompositionTarget.Rendering += OnFrame;
    }

    void Stop()
    {
        if (!running) return;
        running = false;
        CompositionTarget.Rendering -= OnFrame;
    }

    void OnFrame(object? sender, EventArgs e)
    {
        var now = ((RenderingEventArgs)e).RenderingTime;
        var dt = lastFrame == TimeSpan.Zero ? 1.0 / 60 : Math.Min((now - lastFrame).TotalSeconds, 1.0 / 30);
        lastFrame = now;
        if (dt <= 0) return;
        foreach (var spring in new[] { x, y, glow, scale }) spring.Step(dt);
        Apply();
        if (x.IsSettled && y.IsSettled && glow.IsSettled && scale.IsSettled) Stop();
    }

    void Apply()
    {
        if (buttonScale is not null) buttonScale.ScaleX = buttonScale.ScaleY = scale.Value;
        var light = Math.Clamp(glow.Value, 0, 1);
        // L'ombre part à l'opposé de la lumière (direction de WPF : degrés, 0 à droite, sens trigonométrique).
        var dx = x.Value - ActualWidth / 2;
        var dy = y.Value - ActualHeight / 2;
        shadow.Direction = Math.Atan2(dy, -dx) * 180 / Math.PI;
        shadow.ShadowDepth = 1 + 3 * light;
        shadow.Opacity = 0.55 * light;
        InvalidateVisual();
    }

    protected override void OnRender(DrawingContext dc)
    {
        var light = Math.Clamp(glow.Value, 0, 1);
        if (light < 0.01 || ActualWidth <= 0 || ActualHeight <= 0) return;
        var rect = new Rect(0, 0, ActualWidth, ActualHeight);
        var radius = Math.Min(CornerRadius, ActualHeight / 2);
        var mouse = new Point(x.Value, y.Value);

        // Tache de lumière douce sous la souris, découpée à la forme de la pastille.
        dc.PushClip(new RectangleGeometry(rect, radius, radius));
        var spot = new RadialGradientBrush(Color.FromArgb((byte)(56 * light), 255, 255, 255), Colors.Transparent)
        {
            MappingMode = BrushMappingMode.Absolute,
            Center = mouse,
            GradientOrigin = mouse,
            RadiusX = ActualHeight * 1.6,
            RadiusY = ActualHeight * 1.6,
        };
        dc.DrawRectangle(spot, null, rect);
        dc.Pop();

        // Bord éclairé côté souris, éteint à l'opposé.
        var opposite = new Point(ActualWidth - mouse.X, ActualHeight - mouse.Y);
        var rim = new LinearGradientBrush
        {
            MappingMode = BrushMappingMode.Absolute,
            StartPoint = mouse,
            EndPoint = opposite,
            GradientStops =
            {
                new GradientStop(Color.FromArgb((byte)(150 * light), 255, 255, 255), 0),
                new GradientStop(Color.FromArgb((byte)(30 * light), 255, 255, 255), 0.5),
                new GradientStop(Colors.Transparent, 1),
            },
        };
        var inset = new Rect(0.6, 0.6, ActualWidth - 1.2, ActualHeight - 1.2);
        dc.DrawRoundedRectangle(null, new Pen(rim, 1.2), inset, radius - 0.6, radius - 0.6);
    }
}
