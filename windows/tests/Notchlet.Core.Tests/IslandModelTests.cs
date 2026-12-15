using Notchlet.Core;

namespace Notchlet.Core.Tests;

public class IslandModelTests
{
    readonly FakeScheduler scheduler = new();
    readonly ActivityQueue queue;
    readonly IslandModel model;

    public IslandModelTests()
    {
        queue = new ActivityQueue(scheduler);
        model = new IslandModel(queue);
    }

    [Fact]
    public void Displayed_PrefersTransientOverBackground()
    {
        var music = new TestActivity("music");
        var alert = new TestActivity("battery.low", ClosedWing: 50);
        model.Background = music;
        Assert.Same(music, model.Displayed);
        queue.Enqueue(alert);
        Assert.Same(alert, model.Displayed);
    }

    [Fact]
    public void ClosedShape_AddsWingsOfDisplayedActivity()
    {
        model.Background = new TestActivity("music", ClosedWing: 34);
        Assert.Equal(new IslandShape(190 + 2 * 6 + 2 * 34, 32, 6, 10), model.Shape);
    }

    [Fact]
    public void ClosedShape_NoActivity_IsBarePill()
    {
        Assert.Equal(new IslandShape(190 + 2 * 6, 32, 6, 10), model.Shape);
    }

    [Fact]
    public void OpenShape_UsesOpenSize()
    {
        model.State = IslandState.Open;
        Assert.Equal(new IslandShape(345 + 2 * 9, 174, 9, 26), model.Shape);
    }

    [Fact]
    public void Changed_IsRaisedWhenQueueOrStateChanges()
    {
        var count = 0;
        model.Changed += () => count++;
        queue.Enqueue(new TestActivity("a"));
        model.State = IslandState.Open;
        model.Background = new TestActivity("music");
        Assert.Equal(3, count);
    }
}
