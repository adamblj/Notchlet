using Notchlet.Core;

namespace Notchlet.Core.Tests;

public class BatteryAlertMonitorTests
{
    readonly BatteryAlertMonitor monitor = new();
    BatteryAlert? Read(int? level, bool pluggedIn) => monitor.Update(level, pluggedIn, threshold: 20);

    [Fact]
    public void FirstReading_PluggedIn_NoAlert() => Assert.Null(Read(50, true));

    [Fact]
    public void Plugging_GivesCharging()
    {
        Read(50, false);
        Assert.Equal(new BatteryAlert.Charging(50), Read(50, true));
        Assert.Null(Read(51, true));
    }

    [Fact]
    public void CrossingThreshold_GivesLowOnce()
    {
        Assert.Null(Read(21, false));
        Assert.Equal(new BatteryAlert.Low(20), Read(20, false));
        Assert.Null(Read(19, false));
    }

    [Fact]
    public void Recharging_RearmsLowAlert()
    {
        Read(20, false);
        Read(20, true);
        Assert.Equal(new BatteryAlert.Low(18), Read(18, false));
    }

    [Fact]
    public void NoBattery_NeverAlerts()
    {
        Assert.Null(Read(null, false));
        Assert.Null(Read(null, true));
        Assert.Null(Read(null, false));
    }
}
