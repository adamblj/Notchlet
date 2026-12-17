using Notchlet.Core;

namespace Notchlet.Core.Tests;

public class PlaybackProgressTests
{
    static readonly DateTime T0 = new(2026, 1, 1, 12, 0, 0);
    static PlaybackProgress At(double position, double duration, bool playing) =>
        new(TimeSpan.FromSeconds(position), TimeSpan.FromSeconds(duration), playing, T0);

    [Fact]
    public void EstimatedPosition_AdvancesWhilePlaying()
    {
        Assert.Equal(TimeSpan.FromSeconds(13), At(10, 200, true).EstimatedPosition(T0.AddSeconds(3)));
        Assert.Equal(TimeSpan.FromSeconds(10), At(10, 200, false).EstimatedPosition(T0.AddSeconds(3)));
    }

    [Fact]
    public void EstimatedPosition_ClampsToDuration() =>
        Assert.Equal(TimeSpan.FromSeconds(200), At(199, 200, true).EstimatedPosition(T0.AddSeconds(30)));

    [Fact]
    public void Fraction_IsPositionOverDuration() =>
        Assert.Equal(0.25, At(50, 200, false).Fraction(T0), 3);

    [Fact]
    public void Fraction_ZeroDuration_IsZero() =>
        Assert.Equal(0, At(50, 0, true).Fraction(T0.AddSeconds(5)));

    [Fact]
    public void SkipTarget_MovesFromTheEstimatedPosition()
    {
        Assert.Equal(TimeSpan.FromSeconds(23), At(10, 200, true).SkipTarget(TimeSpan.FromSeconds(10), T0.AddSeconds(3)));
        Assert.Equal(TimeSpan.FromSeconds(40), At(50, 200, false).SkipTarget(TimeSpan.FromSeconds(-10), T0));
    }

    [Fact]
    public void SkipTarget_StaysWithinTheTrack()
    {
        Assert.Equal(TimeSpan.Zero, At(4, 200, false).SkipTarget(TimeSpan.FromSeconds(-10), T0));
        Assert.Equal(TimeSpan.FromSeconds(200), At(195, 200, false).SkipTarget(TimeSpan.FromSeconds(10), T0));
    }

    [Fact]
    public void FormatRemaining_Formats()
    {
        Assert.Equal("-1:05", PlaybackProgress.FormatRemaining(TimeSpan.FromSeconds(65)));
        Assert.Equal("-1:02:03", PlaybackProgress.FormatRemaining(TimeSpan.FromSeconds(3723)));
        Assert.Equal("-0:00", PlaybackProgress.FormatRemaining(TimeSpan.FromSeconds(-2)));
    }

    [Fact]
    public void FormatTime_HasNoSign()
    {
        Assert.Equal("0:42", PlaybackProgress.FormatTime(TimeSpan.FromSeconds(42)));
        Assert.Equal("1:02:03", PlaybackProgress.FormatTime(TimeSpan.FromSeconds(3723)));
    }
}
