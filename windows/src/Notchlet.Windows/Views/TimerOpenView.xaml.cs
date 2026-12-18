using System.Windows;
using System.Windows.Automation;
using System.Windows.Controls;
using System.Windows.Threading;
using Notchlet.Core;

namespace Notchlet.Windows.Views;

/// Page Minuteur de l'île ouverte : choix d'une durée sur une règle, puis décompte avec pause, +1 min et arrêt.
public partial class TimerOpenView : UserControl
{
    readonly Countdown countdown;
    readonly DispatcherTimer tick = new() { Interval = TimeSpan.FromSeconds(0.2) };
    bool isActive;

    internal TimerOpenView(Countdown countdown)
    {
        InitializeComponent();
        this.countdown = countdown;
        Ruler.ValueChanged += ShowChosen;
        ShowChosen();
        countdown.Changed += Refresh;
        tick.Tick += (_, _) => RefreshTime();
        Refresh();
    }


    /// « Lancer le minuteur » : l'app referme l'île.
    public event Action? Started;

    /// Le décompte ne se rafraîchit que quand la page est affichée.
    public bool IsActive
    {
        set { isActive = value; Refresh(); }
    }

    void Refresh()
    {
        var running = countdown.IsActive;
        ChoicePanel.Visibility = running ? Visibility.Collapsed : Visibility.Visible;
        RunningPanel.Visibility = running ? Visibility.Visible : Visibility.Collapsed;
        PauseIcon.Visibility = countdown.IsPaused ? Visibility.Collapsed : Visibility.Visible;
        PlayIcon.Visibility = countdown.IsPaused ? Visibility.Visible : Visibility.Collapsed;
        AutomationProperties.SetName(PauseButton, countdown.IsPaused ? "Reprendre" : "Pause");
        RefreshTime();
        tick.IsEnabled = isActive && running;
    }

    void RefreshTime() => RemainingText.Text = Countdown.Format(countdown.Remaining(DateTime.Now));

    void ShowChosen()
    {
        ChosenText.Text = Countdown.Format(TimeSpan.FromMinutes(Ruler.Value));
    }

    void OnStart(object sender, RoutedEventArgs e)
    {
        countdown.Start(TimeSpan.FromMinutes(Ruler.Value), DateTime.Now);
        Started?.Invoke();
    }

    void OnPauseResume(object sender, RoutedEventArgs e)
    {
        if (countdown.IsPaused) countdown.Resume(DateTime.Now);
        else countdown.Pause(DateTime.Now);
    }

    void OnAddMinute(object sender, RoutedEventArgs e) => countdown.AddMinute(DateTime.Now);
    void OnStop(object sender, RoutedEventArgs e) => countdown.Stop();
}
