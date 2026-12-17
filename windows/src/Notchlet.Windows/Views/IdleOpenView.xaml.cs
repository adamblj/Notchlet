using System.Globalization;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Media;
using System.Windows.Threading;
using Notchlet.Core;
using Notchlet.Windows.Power;

namespace Notchlet.Windows.Views;

public partial class IdleOpenView : UserControl
{
    static readonly CultureInfo French = CultureInfo.GetCultureInfo("fr-FR");

    readonly BatteryService battery;
    readonly Func<AppSettings> settings;
    readonly BatteryIcon batteryIcon = new(15);
    readonly DispatcherTimer clock = new() { Interval = TimeSpan.FromSeconds(1) };

    internal IdleOpenView(BatteryService battery, Func<AppSettings> settings)
    {
        InitializeComponent();
        this.battery = battery;
        this.settings = settings;
        BatteryHost.Content = batteryIcon;
        battery.Changed += RefreshBattery;
        clock.Tick += (_, _) => RefreshTime();
        RefreshTime();
        RefreshBattery();
    }

    /// Clic sur le bouton ⏲ : l'app affiche la page Minuteur.
    public event Action? TimerRequested;
    void OnTimer(object sender, RoutedEventArgs e) => TimerRequested?.Invoke();

    /// L'heure ne se rafraîchit que quand l'île est ouverte.
    public bool IsActive
    {
        set
        {
            if (value) { RefreshTime(); clock.Start(); }
            else clock.Stop();
        }
    }

    void RefreshTime()
    {
        var now = DateTime.Now;
        TimeText.Text = now.ToString("HH:mm", French);
        var date = now.ToString("dddd d MMMM", French);
        DateText.Text = char.ToUpper(date[0], French) + date[1..];
    }

    /// Décompte en cours : le bouton ⏲ passe à l'orange.
    public bool TimerRunning
    {
        set => TimerGlyph.Stroke = value ? new SolidColorBrush(Color.FromRgb(0xFF, 0x9F, 0x0A)) : new SolidColorBrush(Color.FromRgb(0xD9, 0xD9, 0xD9));
    }

    void RefreshBattery()
    {
        if (battery.Level is not int level)
        {
            BatteryHost.Visibility = Visibility.Collapsed;
            return;
        }
        BatteryHost.Visibility = Visibility.Visible;
        batteryIcon.LowThreshold = settings().LowBatteryThreshold;
        batteryIcon.Set(level, battery.IsCharging);
    }
}
