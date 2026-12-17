using Notchlet.Core;

namespace Notchlet.Core.Tests;

public class CountdownTests
{
    static readonly DateTime T0 = new(2026, 1, 1, 12, 0, 0);
    static TimeSpan Min(double m) => TimeSpan.FromMinutes(m);

    [Fact]
    public void Remaining_CountsDownFromTheStart()
    {
        var timer = new Countdown();
        timer.Start(Min(5), T0);
        Assert.Equal(Min(5), timer.Remaining(T0));
        Assert.Equal(Min(3), timer.Remaining(T0 + Min(2)));
        Assert.Equal(TimeSpan.Zero, timer.Remaining(T0 + Min(9)));
    }

    [Fact]
    public void Elapsed_GoesFromZeroToOne()
    {
        var timer = new Countdown();
        timer.Start(Min(4), T0);
        Assert.Equal(0, timer.Elapsed(T0));
        Assert.Equal(0.25, timer.Elapsed(T0 + Min(1)), 3);
        Assert.Equal(1, timer.Elapsed(T0 + Min(10)));
    }

    [Fact]
    public void Pause_FreezesTheTimeLeft()
    {
        var timer = new Countdown();
        timer.Start(Min(5), T0);
        timer.Pause(T0 + Min(1));
        Assert.True(timer.IsPaused);
        Assert.Equal(Min(4), timer.Remaining(T0 + Min(3)));
        timer.Resume(T0 + Min(3));
        Assert.Equal(Min(3), timer.Remaining(T0 + Min(4)));
    }

    [Fact]
    public void AddMinute_LengthensTheTimeLeftAndTheTotal()
    {
        var timer = new Countdown();
        timer.Start(Min(2), T0);
        timer.AddMinute(T0 + Min(1));
        Assert.Equal(Min(2), timer.Remaining(T0 + Min(1)));
        Assert.Equal(1 / 3.0, timer.Elapsed(T0 + Min(1)), 3);
    }

    [Fact]
    public void IsFinished_OnlyOnceTheTimeIsUp()
    {
        var timer = new Countdown();
        Assert.False(timer.IsActive);
        timer.Start(Min(1), T0);
        Assert.True(timer.IsActive);
        Assert.False(timer.IsFinished(T0 + TimeSpan.FromSeconds(59)));
        Assert.True(timer.IsFinished(T0 + Min(1)));
        timer.Stop();
        Assert.False(timer.IsActive);
        Assert.False(timer.IsFinished(T0 + Min(5)));
    }

    [Theory]
    [InlineData(65, "1:05")]
    [InlineData(600, "10:00")]
    [InlineData(3725, "1:02:05")]
    [InlineData(0.2, "0:01")]
    public void Format_RoundsUpToTheSecond(double seconds, string expected) =>
        Assert.Equal(expected, Countdown.Format(TimeSpan.FromSeconds(seconds)));
}
