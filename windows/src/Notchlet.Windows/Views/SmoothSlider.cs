using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;
using System.Windows.Media.Effects;
using Notchlet.Core;

namespace Notchlet.Windows.Views;

/// Curseur des réglages. Comme la barre de progression des médias, le bouton ne saute pas :
/// il rejoint en douceur la souris pendant le glissement (sans les crans), puis la valeur retenue
/// au relâchement. Saisi, il grossit un peu avec un ressort. Les flèches du clavier restent celles de `Slider`.
sealed class SmoothSlider : Slider
{
    const double KnobWidth = 30, KnobHeight = 20, RailHeight = 6, GrabbedScale = 1.15;
    // Temps de réponse : court sous la souris pour coller au geste, plus doux pour rejoindre un cran.
    const double DragTimeConstant = 0.025, SettleTimeConstant = 0.08;

    readonly Grid root = new() { Background = Brushes.Transparent, Height = 34 };
    readonly Border fill = new() { Height = RailHeight, CornerRadius = new CornerRadius(RailHeight / 2), HorizontalAlignment = HorizontalAlignment.Left };
    readonly Border knob = new()
    {
        Width = KnobWidth, Height = KnobHeight, CornerRadius = new CornerRadius(KnobHeight / 2), Background = Brushes.White,
        HorizontalAlignment = HorizontalAlignment.Left, RenderTransformOrigin = new Point(0.5, 0.5),
        Effect = new DropShadowEffect { ShadowDepth = 1, BlurRadius = 5, Opacity = 0.35 },
    };
    readonly TranslateTransform move = new();
    readonly ScaleTransform grow = new();

    readonly Spring scale = new(0.3, 0.7);
    double shown = double.NaN;
    double? dragged;
    bool running;
    TimeSpan lastFrame;

    public SmoothSlider()
    {
        root.Children.Add(new Border { Height = RailHeight, CornerRadius = new CornerRadius(RailHeight / 2), Background = new SolidColorBrush(Color.FromArgb(0x3D, 255, 255, 255)) });
        fill.SetResourceReference(Border.BackgroundProperty, "Accent");
        root.Children.Add(fill);
        knob.RenderTransform = new TransformGroup { Children = { grow, move } };
        root.Children.Add(knob);
        AddVisualChild(root);

        scale.SnapTo(1);
        // Le dessin vient de ce contrôle, pas d'un modèle du thème.
        OverridesDefaultStyle = true;
        Template = null;
        Cursor = Cursors.Hand;
        Loaded += (_, _) => Start();
        Unloaded += (_, _) => Stop();
        SizeChanged += (_, _) => { shown = double.NaN; Start(); };
        IsEnabledChanged += (_, _) => Opacity = IsEnabled ? 1 : 0.4;
    }

    protected override int VisualChildrenCount => 1;
    protected override Visual GetVisualChild(int index) => root;
    protected override Size MeasureOverride(Size constraint) { root.Measure(constraint); return root.DesiredSize; }
    protected override Size ArrangeOverride(Size size) { root.Arrange(new Rect(size)); return size; }

    protected override void OnValueChanged(double oldValue, double newValue)
    {
        base.OnValueChanged(oldValue, newValue);
        Start();
    }

    // En « preview » : sans le focus, `Slider` prend le focus au clic et marque le clic traité,
    // si bien que OnMouseLeftButtonDown ne verrait pas ce premier clic.
    protected override void OnPreviewMouseLeftButtonDown(MouseButtonEventArgs e)
    {
        e.Handled = true;
        Focus();
        CaptureMouse();
        DragTo(e);
    }

    protected override void OnMouseMove(MouseEventArgs e)
    {
        if (IsMouseCaptured) DragTo(e);
    }

    protected override void OnPreviewMouseLeftButtonUp(MouseButtonEventArgs e)
    {
        if (IsMouseCaptured) ReleaseMouseCapture();
    }

    protected override void OnLostMouseCapture(MouseEventArgs e)
    {
        base.OnLostMouseCapture(e);
        dragged = null;
        Start();
    }

    void DragTo(MouseEventArgs e)
    {
        var travel = Math.Max(ActualWidth - KnobWidth, 1);
        var fraction = Math.Clamp((e.GetPosition(this).X - KnobWidth / 2) / travel, 0, 1);
        dragged = fraction;
        var value = Minimum + fraction * (Maximum - Minimum);
        if (IsSnapToTickEnabled && TickFrequency > 0)
            value = Minimum + Math.Round((value - Minimum) / TickFrequency) * TickFrequency;
        Value = Math.Clamp(value, Minimum, Maximum);
        Start();
    }

    double Target => dragged ?? (Maximum > Minimum ? (Value - Minimum) / (Maximum - Minimum) : 0);

    void Start()
    {
        if (!SystemParameters.ClientAreaAnimation || double.IsNaN(shown))
        {
            // Premier affichage, ou animations réduites : le bouton se place d'un coup.
            shown = Target;
            Apply();
            if (!SystemParameters.ClientAreaAnimation) return;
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
        var target = Target;
        var timeConstant = dragged is null ? SettleTimeConstant : DragTimeConstant;
        shown += (target - shown) * (1 - Math.Exp(-dt / timeConstant));
        scale.Target = dragged is null ? 1 : GrabbedScale;
        scale.Step(dt);
        Apply();
        if (dragged is null && scale.IsSettled && Math.Abs(shown - target) < 0.0005)
        {
            shown = target;
            Apply();
            Stop();
        }
    }

    void Apply()
    {
        var x = shown * Math.Max(ActualWidth - KnobWidth, 0);
        move.X = x;
        fill.Width = x + KnobWidth / 2;
        grow.ScaleX = grow.ScaleY = scale.Value;
    }
}
