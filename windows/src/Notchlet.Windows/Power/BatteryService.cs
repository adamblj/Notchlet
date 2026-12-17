using System.Media;
using System.Windows.Threading;
using Notchlet.Core;
using Windows.System.Power;

namespace Notchlet.Windows.Power;

/// Lit la batterie et déclenche les alertes activées. Sur un PC sans batterie,
/// `Level` reste null et rien ne s'affiche.
sealed class BatteryService
{
    readonly Dispatcher dispatcher;
    readonly Func<AppSettings> settings;
    readonly BatteryAlertMonitor monitor = new();

    public BatteryService(Dispatcher dispatcher, Func<AppSettings> settings)
    {
        this.dispatcher = dispatcher;
        this.settings = settings;
    }

    public int? Level { get; private set; }
    public bool IsPluggedIn { get; private set; }
    public bool IsCharging { get; private set; }

    public event Action? Changed;
    public event Action<BatteryAlert>? Alert;

    public void Start()
    {
        // Windows lève ces évènements sur d'autres threads : on revient sur celui de l'interface.
        PowerManager.BatteryStatusChanged += (_, _) => dispatcher.InvokeAsync(Update);
        PowerManager.PowerSupplyStatusChanged += (_, _) => dispatcher.InvokeAsync(Update);
        PowerManager.RemainingChargePercentChanged += (_, _) => dispatcher.InvokeAsync(Update);
        Update();
    }

    void Update()
    {
        try
        {
            var hasBattery = PowerManager.BatteryStatus != BatteryStatus.NotPresent;
            Level = hasBattery ? Math.Clamp(PowerManager.RemainingChargePercent, 0, 100) : null;
            IsPluggedIn = PowerManager.PowerSupplyStatus != PowerSupplyStatus.NotPresent;
            // Windows annonce « en charge » quelques secondes après le branchement : entre-temps il dit
            // encore « se décharge » alors que le câble est là. On compte ce cas comme en charge, pour que
            // l'icône passe au vert en même temps que le trait. Branché mais plein (Idle) reste blanc.
            var status = PowerManager.BatteryStatus;
            IsCharging = status == BatteryStatus.Charging || (IsPluggedIn && status == BatteryStatus.Discharging);
        }
        catch (Exception)
        {
            Level = null;
        }
        Changed?.Invoke();

        var current = settings();
        // Le moniteur voit chaque relevé, même si l'alerte est désactivée, pour rester à jour.
        var alert = monitor.Update(Level, IsPluggedIn, current.LowBatteryThreshold);
        switch (alert)
        {
            case BatteryAlert.Charging when current.ChargeAlertEnabled:
                Alert?.Invoke(alert);
                break;
            case BatteryAlert.Low when current.LowBatteryAlertEnabled:
                SystemSounds.Exclamation.Play();
                Alert?.Invoke(alert);
                break;
        }
    }
}
