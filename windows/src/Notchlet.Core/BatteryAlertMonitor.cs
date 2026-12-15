namespace Notchlet.Core;

public abstract record BatteryAlert
{
    public sealed record Charging(int Level) : BatteryAlert;
    public sealed record Low(int Level) : BatteryAlert;
}

/// Décide quand alerter, à partir des relevés successifs de la batterie.
public sealed class BatteryAlertMonitor
{
    bool? wasPluggedIn;
    bool lowAlertShown;

    /// `level` vaut null sans batterie (PC de bureau) : jamais d'alerte, l'état ne bouge pas.
    public BatteryAlert? Update(int? level, bool isPluggedIn, int threshold)
    {
        if (level is not int value) return null;
        var previous = wasPluggedIn;
        wasPluggedIn = isPluggedIn;

        if (isPluggedIn)
        {
            lowAlertShown = false;
            // Au tout premier relevé, `previous` vaut null : lancer l'app n'est pas un branchement.
            return previous == false ? new BatteryAlert.Charging(value) : null;
        }
        if (value > threshold)
        {
            lowAlertShown = false;
            return null;
        }
        if (lowAlertShown) return null;
        lowAlertShown = true;
        return new BatteryAlert.Low(value);
    }
}
