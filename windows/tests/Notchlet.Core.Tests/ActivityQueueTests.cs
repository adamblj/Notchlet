using Notchlet.Core;

namespace Notchlet.Core.Tests;

public class ActivityQueueTests
{
    readonly FakeScheduler scheduler = new();
    ActivityQueue NewQueue() => new(scheduler);

    [Fact]
    public void Enqueue_First_BecomesCurrentAndSchedulesItsDuration()
    {
        var queue = NewQueue();
        var a = new TestActivity("a", Seconds: 4);
        queue.Enqueue(a);
        Assert.Same(a, queue.Current);
        Assert.Equal([TimeSpan.FromSeconds(4)], scheduler.Delays);
    }

    [Fact]
    public void Enqueue_SameId_IsIgnored()
    {
        var queue = NewQueue();
        queue.Enqueue(new TestActivity("battery.charging"));
        queue.Enqueue(new TestActivity("battery.charging"));
        Assert.Equal(1, queue.Count);
    }

    [Fact]
    public void FinishCurrent_MovesToNext()
    {
        var queue = NewQueue();
        var a = new TestActivity("a");
        var b = new TestActivity("b");
        queue.Enqueue(a);
        queue.Enqueue(b);
        scheduler.RunNext();
        Assert.Same(b, queue.Current);
        scheduler.RunNext();
        Assert.Null(queue.Current);
    }

    [Fact]
    public void ShowImmediately_ReplacesSameIdAndGoesFirst()
    {
        var queue = NewQueue();
        var a = new TestActivity("a");
        var hud1 = new TestActivity("hud");
        var hud2 = new TestActivity("hud");
        queue.Enqueue(a);
        queue.Enqueue(hud1);
        queue.ShowImmediately(hud2);
        Assert.Same(hud2, queue.Current);
        Assert.Equal(2, queue.Count);
    }

    [Fact]
    public void ShowImmediately_RestartsTimer()
    {
        var queue = NewQueue();
        queue.Enqueue(new TestActivity("a"));
        queue.ShowImmediately(new TestActivity("hud", Seconds: 1.5));
        Assert.Equal(1, scheduler.PendingCount);
        Assert.Equal(1, scheduler.DisposedCount);
    }

    [Fact]
    public void Changed_IsRaisedOnEachChange()
    {
        var queue = NewQueue();
        var count = 0;
        queue.Changed += () => count++;
        queue.Enqueue(new TestActivity("a"));
        scheduler.RunNext();
        Assert.Equal(2, count);
    }
}
