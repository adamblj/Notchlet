using System.Globalization;
using System.Windows;
using Notchlet.Core;

namespace Notchlet.Windows;

/// Réglages : chaque changement est enregistré tout de suite.
public partial class SettingsWindow : Window
{
    static readonly CultureInfo French = CultureInfo.GetCultureInfo("fr-FR");

    readonly SettingsStore store;
    // Vrai dès avant InitializeComponent : les curseurs y lèvent ValueChanged en recevant
    // leurs bornes, et il ne faut pas enregistrer ces valeurs à moitié chargées.
    readonly bool isLoading = true;

    internal SettingsWindow(SettingsStore store, AppSettings settings)
    {
        InitializeComponent();
        this.store = store;

        HoverDelay.Value = settings.HoverDelaySeconds;
        LaunchAtLogin.IsChecked = settings.LaunchAtLogin;
        TimerSound.IsChecked = settings.TimerSoundEnabled;
        TimerHalo.IsChecked = settings.TimerHaloEnabled;
        StyleColored.IsChecked = settings.MusicColorStyle == MusicColorStyle.Colored;
        StyleGradient.IsChecked = settings.MusicColorStyle == MusicColorStyle.Gradient;
        StyleMonochrome.IsChecked = settings.MusicColorStyle == MusicColorStyle.Monochrome;
        QuickPeek.IsChecked = settings.QuickPeekEnabled;
        QuickPeekSeconds.Value = settings.QuickPeekSeconds;
        ChargeAlert.IsChecked = settings.ChargeAlertEnabled;
        LowBatteryAlert.IsChecked = settings.LowBatteryAlertEnabled;
        Threshold.Value = settings.LowBatteryThreshold;
        isLoading = false;
        RefreshLabels();
    }

    void OnChanged(object sender, RoutedEventArgs e)
    {
        if (isLoading) return;
        RefreshLabels();

        // Repart des réglages enregistrés : ceux qui ne sont pas dans cette fenêtre (zoom de l'île) restent.
        var settings = store.Load() with
        {
            HoverDelaySeconds = Math.Round(HoverDelay.Value, 1),
            LaunchAtLogin = LaunchAtLogin.IsChecked == true,
            TimerSoundEnabled = TimerSound.IsChecked == true,
            TimerHaloEnabled = TimerHalo.IsChecked == true,
            MusicColorStyle = StyleColored.IsChecked == true ? MusicColorStyle.Colored
                : StyleGradient.IsChecked == true ? MusicColorStyle.Gradient
                : StyleMonochrome.IsChecked == true ? MusicColorStyle.Monochrome
                : MusicColorStyle.Gradient,
            QuickPeekEnabled = QuickPeek.IsChecked == true,
            QuickPeekSeconds = QuickPeekSeconds.Value,
            ChargeAlertEnabled = ChargeAlert.IsChecked == true,
            LowBatteryAlertEnabled = LowBatteryAlert.IsChecked == true,
            LowBatteryThreshold = (int)Threshold.Value,
        };
        if (ReferenceEquals(sender, LaunchAtLogin)) StartupRegistration.SetEnabled(settings.LaunchAtLogin);
        store.Save(settings);
    }

    void RefreshLabels()
    {
        if (Threshold is null) return;
        HoverDelayValue.Text = Seconds(HoverDelay.Value);
        QuickPeekValue.Text = Seconds(QuickPeekSeconds.Value);
        ThresholdValue.Text = $"{Threshold.Value:0} %";
        QuickPeekSeconds.IsEnabled = QuickPeek.IsChecked == true;
        Threshold.IsEnabled = LowBatteryAlert.IsChecked == true;
    }

    static string Seconds(double value) => value.ToString("0.#", French) + " s";
}
