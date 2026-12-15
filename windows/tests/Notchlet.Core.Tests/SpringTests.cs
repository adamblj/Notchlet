using Notchlet.Core;

namespace Notchlet.Core.Tests;

public class SpringTests
{
    [Fact]
    public void Spring_SettlesOnTarget()
    {
        var spring = new Spring { Target = 100 };
        for (var i = 0; i < 120; i++) spring.Step(1.0 / 60);
        Assert.True(spring.IsSettled);
        Assert.Equal(100, spring.Value);
    }

    [Fact]
    public void Spring_OvershootsSlightly()
    {
        var spring = new Spring { Target = 100 };
        var max = 0.0;
        for (var i = 0; i < 120; i++) { spring.Step(1.0 / 60); max = Math.Max(max, spring.Value); }
        Assert.InRange(max, 100.01, 110);
    }

    [Fact]
    public void Spring_CriticallyDamped_NeverOvershoots()
    {
        var spring = new Spring { Target = 100 };
        spring.Configure(0.35, 1.0);
        Assert.InRange(Peak(spring), 0, 100);
        Assert.True(spring.IsSettled);
    }

    [Fact]
    public void Spring_LowerDamping_BouncesMore()
    {
        var bouncy = new Spring { Target = 100 };
        bouncy.Configure(0.5, 0.7);
        Assert.InRange(Peak(bouncy), 103, 107);
    }

    static double Peak(Spring spring)
    {
        var max = 0.0;
        for (var i = 0; i < 120; i++) { spring.Step(1.0 / 60); max = Math.Max(max, spring.Value); }
        return max;
    }

    [Fact]
    public void Spring_SnapTo_JumpsWithoutAnimation()
    {
        var spring = new Spring();
        spring.SnapTo(42);
        Assert.True(spring.IsSettled);
        Assert.Equal(42, spring.Value);
    }
}
