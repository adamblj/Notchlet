using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using System.Windows.Shapes;
using Notchlet.Core;

namespace Notchlet.Windows.Activities;

/// Fin du minuteur : l'île devient une pilule quelques secondes, chronomètre et « Terminé » et halo à la couleur d'accent.
sealed class TimerDoneActivity : IActivity, IClosedContent
{

    public TimerDoneActivity()
    {
        var orange = new SolidColorBrush(App.Accent);
        Left = new Path { Style = (Style)Application.Current.FindResource("StopwatchIcon"), Stroke = orange };
        Right = new TextBlock
        {
            Text = "Terminé",
            FontSize = 12,
            FontWeight = FontWeights.SemiBold,
            Foreground = orange,
            VerticalAlignment = VerticalAlignment.Center,
        };
    }

    public string Id => "timer.done";
    public TimeSpan DisplayDuration => TimeSpan.FromSeconds(4);
    public double ClosedWing => 40;

    public object? Left { get; }
    public object? Right { get; }
    public Color? Halo { get; } = App.Accent;
}
