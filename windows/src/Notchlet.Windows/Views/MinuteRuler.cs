using System.Diagnostics;
using System.Globalization;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Media;

namespace Notchlet.Windows.Views;

/// Règle des minutes, comme le minuteur de l'iPhone : un trait par minute, un nombre toutes les cinq,
/// et un petit triangle fixe au milieu. On la fait glisser (elle garde son élan quand on lâche), ou
/// molette, ou clic sur une minute ; elle finit toujours sur une minute entière.
/// Tout change en fondu : jusqu'au triangle, orange vif, après, orange sombre ; pendant qu'elle bouge,
/// les traits autour du triangle s'allument (presque blanc dessous) dans une lueur, et le nombre le plus proche s'éclaire.
/// Les bords pâlissent et deviennent flous : la règle est dessinée deux fois, nette au milieu et floue sur les bords.
sealed class MinuteRuler : Grid
{
    // Une minute au moins : rien à lancer à 0 (le trait 0 reste dessiné, on ne peut pas s'y arrêter).
    public const int MinMinutes = 1, MaxMinutes = 180;
    // Écart entre deux minutes ; les nombres, toutes les cinq, tiennent largement.
    const double Spacing = 8;
    const double LabelHeight = 14, TickTop = 19, TickHeight = 20, PointerHeight = 6, TickWidth = 2.2;

    // Couleur d'accent, relue à chaque dessin : un changement de réglage se voit au prochain affichage.
    static Color Orange => App.Accent;
    static Color Dim => Color.FromArgb(0x5C, Orange.R, Orange.G, Orange.B);
    static readonly Color Lit = Color.FromRgb(0xFF, 0xF1, 0xDC);

    double offset = MinMinutes, target = MinMinutes, glideVelocity, dragVelocity, activity;
    double dragStartX, dragStartOffset, lastX;
    long lastMoveTicks;
    TimeSpan? lastFrame;
    bool dragging, moved, gliding, looping;
    int value = MinMinutes;

    /// Minutes choisies : la minute entière sous le triangle.
    public int Value
    {
        get => value;
        set { target = Math.Clamp(value, MinMinutes, MaxMinutes); gliding = false; StartLoop(); }
    }

    public event Action? ValueChanged;

    readonly Layer sharp, blurred;

    public MinuteRuler()
    {
        Height = TickTop + TickHeight + 4 + PointerHeight;
        // Fond transparent : toute la règle reçoit la souris, pas seulement ses traits.
        Background = Brushes.Transparent;
        sharp = new Layer(this) { OpacityMask = Band(Colors.Transparent, Colors.Black) };
        blurred = new Layer(this) { OpacityMask = Band(Colors.Black, Colors.Transparent), Effect = new System.Windows.Media.Effects.BlurEffect { Radius = 4 } };
        Children.Add(blurred);
        Children.Add(sharp);
        IsVisibleChanged += (_, _) => Redraw();
    }

    /// Dégradé horizontal : `edges` sur les bords, `middle` au milieu.
    static LinearGradientBrush Band(Color edges, Color middle) => new()
    {
        StartPoint = new Point(0, 0),
        EndPoint = new Point(1, 0),
        GradientStops = { new(edges, 0.1), new(middle, 0.38), new(middle, 0.62), new(edges, 0.9) },
    };

    /// Une copie de la règle ; la souris passe à travers, jusqu'à la règle.
    sealed class Layer : FrameworkElement
    {
        readonly MinuteRuler owner;

        public Layer(MinuteRuler owner)
        {
            this.owner = owner;
            IsHitTestVisible = false;
        }

        protected override void OnRender(DrawingContext dc) => owner.Draw(dc, ActualWidth);
    }

    void Redraw()
    {
        sharp.InvalidateVisual();
        blurred.InvalidateVisual();
    }

    void SetOffset(double next)
    {
        offset = next;
        var v = Math.Clamp((int)Math.Round(offset), MinMinutes, MaxMinutes);
        if (v != value) { value = v; ValueChanged?.Invoke(); }
        Redraw();
    }

    void StartLoop()
    {
        if (looping) return;
        looping = true;
        lastFrame = null;
        CompositionTarget.Rendering += OnFrame;
    }

    /// Une image : la règle rejoint sa cible en douceur (plus vite sous la souris), l'élan ralentit puis
    /// s'arrête sur la minute la plus proche, et la lumière s'allume ou s'éteint en fondu.
    void OnFrame(object? sender, EventArgs e)
    {
        var now = ((RenderingEventArgs)e).RenderingTime;
        var dt = lastFrame is { } last ? (now - last).TotalSeconds : 1 / 60.0;
        lastFrame = now;
        if (dt <= 0) return;
        dt = Math.Min(dt, 0.05);

        if (gliding)
        {
            target += glideVelocity * dt;
            glideVelocity *= Math.Exp(-3.5 * dt);
            if (target <= MinMinutes || target >= MaxMinutes || Math.Abs(glideVelocity) < 4)
            {
                gliding = false;
                target = Math.Clamp(Math.Round(target), MinMinutes, MaxMinutes);
            }
        }
        var follow = 1 - Math.Exp(-(dragging ? 30 : 14) * dt);
        var moving = dragging || gliding || Math.Abs(target - offset) > 0.002;
        SetOffset(moving ? offset + (target - offset) * follow : target);
        activity += ((moving ? 1 : 0) - activity) * (1 - Math.Exp(-(moving ? 12 : 4) * dt));

        if (!moving && activity < 0.01)
        {
            activity = 0;
            looping = false;
            CompositionTarget.Rendering -= OnFrame;
            Redraw();
        }
    }

    protected override void OnMouseLeftButtonDown(MouseButtonEventArgs e)
    {
        dragging = CaptureMouse();
        moved = gliding = false;
        target = offset;
        dragStartX = lastX = e.GetPosition(this).X;
        dragStartOffset = offset;
        dragVelocity = 0;
        lastMoveTicks = Stopwatch.GetTimestamp();
        StartLoop();
        e.Handled = true;
    }

    protected override void OnMouseMove(MouseEventArgs e)
    {
        if (!dragging) return;
        var x = e.GetPosition(this).X;
        if (Math.Abs(x - dragStartX) > 3) moved = true;
        if (!moved) return;
        // Tirer vers la gauche fait venir les minutes suivantes, comme sur iPhone.
        target = Math.Clamp(dragStartOffset - (x - dragStartX) / Spacing, MinMinutes, MaxMinutes);
        var ticks = Stopwatch.GetTimestamp();
        var seconds = (ticks - lastMoveTicks) / (double)Stopwatch.Frequency;
        if (seconds > 0) dragVelocity = dragVelocity * 0.6 + (-(x - lastX) / Spacing / seconds) * 0.4;
        lastX = x;
        lastMoveTicks = ticks;
    }

    protected override void OnMouseLeftButtonUp(MouseButtonEventArgs e)
    {
        if (!dragging) return;
        dragging = false;
        ReleaseMouseCapture();
        if (!moved)
        {
            // Un simple clic va à la minute cliquée.
            target = Math.Clamp(Math.Round(offset + (e.GetPosition(this).X - ActualWidth / 2) / Spacing), MinMinutes, MaxMinutes);
        }
        else
        {
            // Lâchée en mouvement, elle garde son élan ; immobile, elle s'arrête sur la minute la plus proche.
            var still = (Stopwatch.GetTimestamp() - lastMoveTicks) / (double)Stopwatch.Frequency > 0.08;
            glideVelocity = still ? 0 : Math.Clamp(dragVelocity, -150, 150);
            gliding = Math.Abs(glideVelocity) > 8;
            if (!gliding) target = Math.Clamp(Math.Round(target), MinMinutes, MaxMinutes);
        }
        StartLoop();
        e.Handled = true;
    }

    protected override void OnLostMouseCapture(MouseEventArgs e)
    {
        if (!dragging) return;
        dragging = false;
        target = Math.Clamp(Math.Round(target), MinMinutes, MaxMinutes);
        StartLoop();
    }

    protected override void OnMouseWheel(MouseWheelEventArgs e)
    {
        gliding = false;
        target = Math.Clamp(Math.Round(target) + (e.Delta > 0 ? 1 : -1), MinMinutes, MaxMinutes);
        StartLoop();
        e.Handled = true;
    }

    /// Dessine la règle (appelé par ses deux copies, nette et floue).
    void Draw(DrawingContext dc, double width)
    {
        // Rectangle invisible sur toute la largeur : le dégradé net / flou se cale sur ce qui est dessiné ; sans lui,
        // près de 0 (rien à gauche), il glisserait et flouterait le milieu.
        dc.DrawRectangle(Brushes.Transparent, null, new Rect(0, 0, width, ActualHeight));
        var center = width / 2;
        var dip = VisualTreeHelper.GetDpi(this).PixelsPerDip;
        var typeface = new Typeface((FontFamily)FindResource("TextFont"), FontStyles.Normal, FontWeights.SemiBold, FontStretches.Normal);

        // Lueur ronde et douce sous le triangle, tant que la règle bouge.
        if (activity > 0.01)
        {
            var haze = new RadialGradientBrush(Color.FromArgb((byte)(0x55 * activity), 0xFF, 0xD9, 0xA8), Colors.Transparent);
            dc.DrawEllipse(haze, null, new Point(center, TickTop + TickHeight / 2), Spacing * 2.6, TickHeight);
        }

        var first = Math.Max(0, (int)Math.Floor(offset - center / Spacing) - 1);
        var last = Math.Min(MaxMinutes, (int)Math.Ceiling(offset + center / Spacing) + 1);
        for (var m = first; m <= last; m++)
        {
            var x = center + (m - offset) * Spacing;
            // Bords : les traits pâlissent (le flou vient de la copie floue).
            var edge = Math.Clamp((center - Math.Abs(x - center)) / (center * 0.75), 0, 1);
            if (edge <= 0) continue;
            // Le passage du vif au sombre se fait en fondu, sur une minute.
            var chosen = Math.Clamp(offset - m + 0.5, 0, 1);
            // Les traits proches du triangle s'allument, de plus en plus fort vers lui : presque blanc dessous,
            // à moitié pour ses voisins, un peu pour les suivants.
            var near = Math.Pow(Math.Max(0, 1 - Math.Abs(m - offset) / 2.4), 1.5) * activity;
            // La minute choisie reste allumée en blanc, plus épaisse, comme chez Sami.
            var isValue = m == value;
            var color = Fade(isValue ? Colors.White : Mix(Mix(Dim, Orange, chosen), Lit, near * 0.9), edge);
            var pen = new Pen(new SolidColorBrush(color), isValue ? TickWidth + 1 : TickWidth) { StartLineCap = PenLineCap.Round, EndLineCap = PenLineCap.Round };
            dc.DrawLine(pen, new Point(x, TickTop), new Point(x, TickTop + TickHeight));

            if (m % 5 != 0) continue;
            var labelNear = Math.Max(0, 1 - Math.Abs(m - offset) / 3) * activity;
            // Le nombre proche du curseur s'éclaire en couleur d'accent, jamais en blanc.
            var labelColor = Fade(Mix(Dim, Orange, Math.Max(chosen, labelNear)), edge);
            var label = new FormattedText(m.ToString(CultureInfo.InvariantCulture), CultureInfo.InvariantCulture,
                FlowDirection.LeftToRight, typeface, 11, new SolidColorBrush(labelColor), dip);
            dc.DrawText(label, new Point(x - label.Width / 2, LabelHeight - label.Height));
        }
        // Triangle fixe sous la règle, au milieu, pointes arrondies.
        var bottom = TickTop + TickHeight + 4 + PointerHeight;
        var pointer = new StreamGeometry();
        using (var context = pointer.Open())
        {
            context.BeginFigure(new Point(center, bottom - PointerHeight), true, true);
            context.LineTo(new Point(center + 4.5, bottom), true, true);
            context.LineTo(new Point(center - 4.5, bottom), true, true);
        }
        pointer.Freeze();
        var bright = new SolidColorBrush(Orange);
        dc.DrawGeometry(bright, new Pen(bright, 2) { LineJoin = PenLineJoin.Round }, pointer);
    }

    static Color Mix(Color a, Color b, double t) => Color.FromArgb(
        (byte)(a.A + (b.A - a.A) * t), (byte)(a.R + (b.R - a.R) * t), (byte)(a.G + (b.G - a.G) * t), (byte)(a.B + (b.B - a.B) * t));

    static Color Fade(Color c, double opacity) => Color.FromArgb((byte)(c.A * opacity), c.R, c.G, c.B);
}
