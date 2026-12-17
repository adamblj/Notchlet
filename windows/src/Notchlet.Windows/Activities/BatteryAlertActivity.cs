using System.Windows;
using System.Windows.Controls;
using Notchlet.Core;
using Notchlet.Windows.Views;

namespace Notchlet.Windows.Activities;

/// Activité brève : le chargeur vient d'être branché, ou la batterie est faible.
sealed class BatteryAlertActivity : IActivity, IClosedContent
{
    public BatteryAlertActivity(BatteryAlert alert, TimeSpan duration)
    {
        DisplayDuration = duration;
        var (level, isCharging) = alert switch
        {
            BatteryAlert.Charging c => (c.Level, true),
            BatteryAlert.Low l => (l.Level, false),
            _ => (0, false),
        };
        Id = isCharging ? "battery.charging" : "battery.low";
        Halo = isCharging ? ((System.Windows.Media.SolidColorBrush)BatteryIcon.Green).Color : null;

        // Le pourcentage s'affiche à droite, en couleur : la pile reste sans chiffre.
        var icon = new BatteryIcon(13, showsPercentage: false);
        // Alerte de batterie faible : la pile est rouge, quel que soit le seuil choisi dans les réglages.
        if (!isCharging) icon.LowThreshold = 100;
        icon.Set(level, isCharging);
        Left = icon;
        Right = new TextBlock
        {
            Text = $"{level}%",
            FontSize = 12,
            FontWeight = FontWeights.SemiBold,
            Foreground = isCharging ? BatteryIcon.Green : BatteryIcon.Red,
            VerticalAlignment = VerticalAlignment.Center,
        };
    }

    public string Id { get; }
    public TimeSpan DisplayDuration { get; }
    // « 100% » est plus large qu'une pochette.
    public double ClosedWing => 50;

    public object? Left { get; }
    public object? Right { get; }
    // Branchement : le halo est vert tant que la pilule est là. Batterie faible : il est déjà rouge orangé.
    public System.Windows.Media.Color? Halo { get; }
}
