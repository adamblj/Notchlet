using Notchlet.Core;

namespace Notchlet.Core.Tests;

public class SmoothProgressTests
{
    static readonly DateTime T0 = new(2026, 1, 1, 12, 0, 0);

    [Fact]
    public void FirstUpdate_ShowsTheTargetAtOnce()
    {
        var bar = new SmoothProgress();
        bar.Update(0.4, null, T0);
        Assert.Equal(0.4, bar.Shown);
    }

    [Fact]
    public void Click_GlidesToTheTargetInAboutAThirdOfASecond()
    {
        var bar = new SmoothProgress();
        bar.Update(0.1, null, T0);
        bar.Update(0.1, 0.9, T0.AddSeconds(0.05));
        Assert.InRange(bar.Shown, 0.2, 0.6);
        for (var t = 0.1; t <= 0.35; t += 1.0 / 60) bar.Update(0.1, 0.9, T0.AddSeconds(t));
        Assert.InRange(bar.Shown, 0.85, 0.9);
    }

    [Fact]
    public void AfterRelease_KeepsTheSeekUntilThePlayerAppliesIt()
    {
        var bar = new SmoothProgress();
        bar.Update(0.1, null, T0);
        bar.Seeked(0.7, T0);
        // Le lecteur annonce encore l'ancienne position : la barre ne recule pas.
        Assert.Equal(0.7, bar.Update(0.1, null, T0.AddSeconds(0.5)));
        // Il a appliqué le saut : on suit de nouveau sa position.
        Assert.Equal(0.705, bar.Update(0.705, null, T0.AddSeconds(1)));
        Assert.Equal(0.2, bar.Update(0.2, null, T0.AddSeconds(1.5)));
    }

    [Fact]
    public void SeekIgnoredByThePlayer_GivesUpAfterThreeSeconds()
    {
        var bar = new SmoothProgress();
        bar.Seeked(0.7, T0);
        Assert.Equal(0.7, bar.Update(0.1, null, T0.AddSeconds(2.9)));
        Assert.Equal(0.1, bar.Update(0.1, null, T0.AddSeconds(3.1)));
    }
}
