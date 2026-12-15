using Notchlet.Core;

namespace Notchlet.Core.Tests;

public class LatestRequestTests
{
    [Fact]
    public void OnlyTheLastStartedRequestIsCurrent()
    {
        var latest = new LatestRequest();
        var first = latest.Begin();
        var second = latest.Begin();
        Assert.False(latest.IsCurrent(first));
        Assert.True(latest.IsCurrent(second));
    }

    [Fact]
    public void SingleRequest_IsCurrent()
    {
        var latest = new LatestRequest();
        Assert.True(latest.IsCurrent(latest.Begin()));
    }
}
