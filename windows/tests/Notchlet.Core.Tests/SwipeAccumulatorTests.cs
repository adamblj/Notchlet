using Notchlet.Core;

namespace Notchlet.Core.Tests;

public class SwipeAccumulatorTests
{
    static readonly DateTime T0 = new(2026, 1, 1);

    [Fact]
    public void SmallSteps_FireOncePerGesture()
    {
        var swipe = new SwipeAccumulator();
        var fired = Enumerable.Range(0, 20).Select(i => swipe.Add(-30, T0.AddMilliseconds(i * 10))).ToList();
        Assert.Equal(1, fired.Count(f => f != 0));
        Assert.Equal(-1, fired.First(f => f != 0));
    }

    [Fact]
    public void Pause_StartsANewGesture()
    {
        var swipe = new SwipeAccumulator();
        Assert.Equal(1, swipe.Add(120, T0));
        Assert.Equal(0, swipe.Add(120, T0.AddMilliseconds(100)));
        Assert.Equal(1, swipe.Add(120, T0.AddMilliseconds(500)));
    }

    [Fact]
    public void DirectionChange_RestartsTheSum()
    {
        var swipe = new SwipeAccumulator();
        Assert.Equal(0, swipe.Add(100, T0));
        Assert.Equal(0, swipe.Add(-100, T0.AddMilliseconds(10)));
        Assert.Equal(-1, swipe.Add(-40, T0.AddMilliseconds(20)));
    }
}
