using System.Windows;
using System.Windows.Controls;
using System.Windows.Documents;
using System.Windows.Media;
using System.Windows.Media.Animation;
using System.Windows.Media.Effects;

namespace Notchlet.Windows.Views;

/// Texte dont les caractères qui changent défilent, comme `.contentTransition(.numericText())` chez Apple
/// (le minuteur de Sami s'en sert) : le nouveau chiffre descend d'en haut, flou, et se pose ; l'ancien
/// descend et s'efface. Toujours dans ce sens, que la valeur monte ou baisse. Plusieurs chiffres qui
/// changent partent l'un après l'autre, de gauche à droite.
/// Réglages mesurés image par image sur une vidéo du minuteur de Sami.
/// Police, taille et couleur viennent du parent.
sealed class RollingText : StackPanel
{
    // Sami : `.snappy(duration: 0.2)` ; sur sa vidéo, un changement dure environ 5 images à 30 i/s.
    static readonly TimeSpan Duration = TimeSpan.FromSeconds(0.2);
    // Décalage : environ une hauteur de chiffre. Presque pas de rétrécissement, flou marqué.
    // Étiré en hauteur pendant le mouvement : le flou fait une traînée verticale, comme chez Sami.
    const double Travel = 0.6, Shrink = 0.85, Stretch = 1.3, BlurEm = 0.45, StaggerShare = 0.3;
    // Ressort `.snappy` : dépasse à peine puis se pose.
    static readonly IEasingFunction Spring = new BackEase { EasingMode = EasingMode.EaseOut, Amplitude = 0.1 };
    static readonly IEasingFunction Fade = new CubicEase { EasingMode = EasingMode.EaseOut };
    string text = "";

    public RollingText() => Orientation = Orientation.Horizontal;

    public string Text
    {
        get => text;
        set
        {
            var old = text;
            text = value;
            var animate = old.Length > 0 && SystemParameters.ClientAreaAnimation;
            while (Children.Count < value.Length) Children.Insert(0, new Grid());
            while (Children.Count > value.Length) Children.RemoveAt(0);
            // Alignés par la droite : les minutes restent en place quand une dizaine apparaît.
            var changed = Enumerable.Range(0, value.Length)
                .Where(i => { var k = value.Length - i; return k > old.Length || old[^k] != value[i]; })
                .ToList();
            var step = Duration.TotalSeconds * StaggerShare / Math.Max(changed.Count, 1);
            for (var n = 0; n < changed.Count; n++)
            {
                var i = changed[n];
                Roll((Grid)Children[i], value[i].ToString(), animate, TimeSpan.FromSeconds(n * step));
            }
        }
    }

    void Roll(Grid slot, string c, bool animate, TimeSpan delay)
    {
        var size = TextElement.GetFontSize(this);
        var shift = size * Travel; // vers le bas
        foreach (var gone in slot.Children.OfType<TextBlock>().Where(t => t.Tag is null).ToList())
        {
            gone.Tag = "leaving";
            if (!animate) { slot.Children.Remove(gone); continue; }
            Animate(gone, size, shift, leaving: true, delay).Completed += (_, _) => slot.Children.Remove(gone);
        }
        var entering = new TextBlock { Text = c, HorizontalAlignment = HorizontalAlignment.Center };
        slot.Children.Add(entering);
        if (animate) Animate(entering, size, -shift, leaving: false, delay);
    }

    /// Fait partir ou arriver un caractère : décalé de `shift`, étiré en hauteur, très flou et transparent
    /// d'un côté, normal de l'autre. Renvoie l'animation d'opacité, pour savoir quand elle finit.
    static DoubleAnimation Animate(TextBlock t, double size, double shift, bool leaving, TimeSpan delay)
    {
        var move = new TranslateTransform();
        var scale = new ScaleTransform();
        var blur = new BlurEffect { Radius = 0 };
        t.RenderTransformOrigin = new Point(0.5, 0.5);
        t.RenderTransform = new TransformGroup { Children = { scale, move } };
        t.Effect = blur;
        if (!leaving) t.Opacity = 0;

        DoubleAnimation Between(double normal, double away, IEasingFunction ease) =>
            new(leaving ? normal : away, leaving ? away : normal, Duration) { EasingFunction = ease, BeginTime = delay };
        move.BeginAnimation(TranslateTransform.YProperty, Between(0, shift, Spring));
        scale.BeginAnimation(ScaleTransform.ScaleXProperty, Between(1, Shrink, Spring));
        scale.BeginAnimation(ScaleTransform.ScaleYProperty, Between(1, Stretch, Spring));
        // Le flou reste fort pendant presque tout le trajet : il ne se dissipe qu'à l'arrivée.
        var hazy = new CubicEase { EasingMode = leaving ? EasingMode.EaseOut : EasingMode.EaseIn };
        blur.BeginAnimation(BlurEffect.RadiusProperty, Between(0, size * BlurEm, hazy));
        // Le ressort ne doit pas faire dépasser l'opacité : fondu simple.
        var fade = Between(1, 0, Fade);
        t.BeginAnimation(UIElement.OpacityProperty, fade);
        return fade;
    }
}
