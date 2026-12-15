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
    public void Idle_IsCompactCapsule()
    {
        Assert.True(model.IsCompact);
        Assert.Equal(new IslandShape(100, 6, 3), model.Shape);
    }

    [Fact]
    public void Music_KeepsCompactCapsuleButLonger()
    {
        model.Background = new TestActivity("music");
        Assert.True(model.IsCompact);
        Assert.Equal(new IslandShape(140, 6, 3), model.Shape);
    }

    [Fact]
    public void TransientActivity_ShowsPillWithWings()
    {
        queue.Enqueue(new TestActivity("battery.low", ClosedWing: 50));
        Assert.False(model.IsCompact);
        Assert.Equal(new IslandShape(190 + 2 * 50, 32, 16), model.Shape);
    }

    [Fact]
    public void TransientEnds_BackToCompactLine()
    {
        queue.Enqueue(new TestActivity("battery.low", ClosedWing: 50));
        scheduler.RunNext();
        Assert.True(model.IsCompact);
    }

    [Fact]
    public void Open_IsNeverCompact()
    {
        model.State = IslandState.Open;
        Assert.False(model.IsCompact);
    }

    [Fact]
    public void HoverArea_Compact_IsAThinStripFromTheTopEdge()
    {
        // Seule une souris poussée tout en haut de l'écran ouvre l'île, pas un passage sur les onglets.
        Assert.Equal(new Size2(100 + 2 * 20, 5 + 6), model.HoverArea);
    }

    [Fact]
    public void HoverArea_Pill_IsTheShapeAndTheGap()
    {
        queue.Enqueue(new TestActivity("battery.low", ClosedWing: 50));
        Assert.Equal(new Size2(190 + 100, 5 + 32), model.HoverArea);
    }

    [Fact]
    public void HoverArea_Open_AddsMargin()
    {
        model.State = IslandState.Open;
        Assert.Equal(new Size2(345 + 2 * 8, 5 + 174 + 8), model.HoverArea);
    }

    [Fact]
    public void OpenShape_UsesOpenSize()
    {
        model.State = IslandState.Open;
        Assert.Equal(new IslandShape(345, 174, 34), model.Shape);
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
