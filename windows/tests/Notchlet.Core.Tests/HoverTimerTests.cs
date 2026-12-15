using Notchlet.Core;

namespace Notchlet.Core.Tests;

public class HoverTimerTests
{
    static readonly DateTime T0 = new(2026, 1, 1, 12, 0, 0);
    static readonly TimeSpan Delay = TimeSpan.FromSeconds(0.2);

    [Fact]
    public void FiresOnlyAfterDelay()
    {
        var timer = new HoverTimer();
        Assert.False(timer.Update(true, T0, Delay));
        Assert.False(timer.Update(true, T0.AddSeconds(0.1), Delay));
        Assert.True(timer.Update(true, T0.AddSeconds(0.2), Delay));
    }

    [Fact]
    public void LeavingResets()
    {
        var timer = new HoverTimer();
        timer.Update(true, T0, Delay);
        Assert.False(timer.Update(false, T0.AddSeconds(0.1), Delay));
        Assert.False(timer.Update(true, T0.AddSeconds(0.25), Delay));
        Assert.True(timer.Update(true, T0.AddSeconds(0.45), Delay));
    }

    [Fact]
    public void Suspended_WaitsForTheMouseToLeave()
    {
        var timer = new HoverTimer();
        timer.SuspendUntilLeave();
        Assert.False(timer.Update(true, T0, Delay));
        Assert.False(timer.Update(true, T0.AddSeconds(5), Delay));
        Assert.False(timer.Update(false, T0.AddSeconds(6), Delay));
        Assert.False(timer.Update(true, T0.AddSeconds(7), Delay));
        Assert.True(timer.Update(true, T0.AddSeconds(7.2), Delay));
    }

    [Fact]
    public void ZeroDelay_FiresImmediately()
    {
        Assert.True(new HoverTimer().Update(true, T0, TimeSpan.Zero));
    }
}
