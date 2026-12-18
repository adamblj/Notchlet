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
    public void BarSize_FollowsTheIdleAndMusicSettings()
    {
        model.IdleSize = new(80, 8);
        model.MusicSize = new(170, 4);
        Assert.Equal(new IslandShape(80, 8, 4), model.Shape);
        Assert.Equal(IslandModel.FloatingGap + 8, model.HoverArea.Height);
        model.Background = new TestActivity("music");
        Assert.Equal(new IslandShape(170, 4, 2), model.Shape);
    }

    [Fact]
    public void ShowsVolume_MakesTheOpenIslandTaller()
    {
        model.State = IslandState.Open;
        var hover = model.HoverArea.Height;
        model.ShowsVolume = true;
        Assert.Equal(IslandModel.OpenHeight + IslandModel.VolumeRowHeight, model.Shape.Height);
        Assert.Equal(hover + IslandModel.VolumeRowHeight, model.HoverArea.Height);
    }

    [Fact]
    public void ShowsVolume_ResetsWhenClosed()
    {
        model.State = IslandState.Open;
        model.ShowsVolume = true;
        model.State = IslandState.Closed;
        Assert.False(model.ShowsVolume);
        model.State = IslandState.Open;
        Assert.Equal(IslandModel.OpenHeight, model.Shape.Height);
    }

    [Fact]
    public void ShowsVolume_RaisesChangedOnlyWhenItChanges()
    {
        model.State = IslandState.Open;
        var changes = 0;
        model.Changed += () => changes++;
        model.ShowsVolume = true;
        model.ShowsVolume = true;
        Assert.Equal(1, changes);
    }

    [Fact]
    public void ContentHeightDelta_ChangesTheOpenHeight()
    {
        model.State = IslandState.Open;
        model.ShowsVolume = true;
        model.ContentHeightDelta = -42;
        Assert.Equal(IslandModel.OpenHeight + IslandModel.VolumeRowHeight - 42, model.Shape.Height);
    }

    [Fact]
    public void ContentHeightDelta_ResetsWhenClosed()
    {
        model.State = IslandState.Open;
        model.ContentHeightDelta = -42;
        model.State = IslandState.Closed;
        model.State = IslandState.Open;
        Assert.Equal(0, model.ContentHeightDelta);
        Assert.Equal(IslandModel.OpenHeight, model.Shape.Height);
    }

    // L'île rapetisse vers la liste des sorties, mais la souris restée sur l'ancien bas de l'île
    // (là où était le bouton cliqué) ne doit pas la fermer.
    [Fact]
    public void ContentHeightDelta_DoesNotShrinkTheHoverArea()
    {
        model.State = IslandState.Open;
        model.ShowsVolume = true;
        var hover = model.HoverArea.Height;
        model.ContentHeightDelta = -42;
        Assert.Equal(hover, model.HoverArea.Height);
    }

    [Fact]
    public void ContentHeightDelta_RaisesChangedOnlyWhenItChanges()
    {
        model.State = IslandState.Open;
        var changes = 0;
        model.Changed += () => changes++;
        model.ContentHeightDelta = -42;
        model.ContentHeightDelta = -42;
        Assert.Equal(1, changes);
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

    [Fact]
    public void OpenSize_SetsWidthAndHeightSeparately()
    {
        model.OpenSize = new(420, 200);
        model.State = IslandState.Open;
        Assert.Equal(420, model.Shape.Width);
        Assert.Equal(200, model.Shape.Height);
    }

    [Fact]
    public void OpenSize_LeavesTheClosedIslandAlone()
    {
        var closed = model.Shape;
        model.OpenSize = new(420, 200);
        Assert.Equal(closed, model.Shape);
    }

    [Fact]
    public void OpenSize_StaysWhereTheContentFits()
    {
        model.OpenSize = new(1000, 1000);
        Assert.Equal(new Size2(IslandModel.MaxOpenWidth, IslandModel.MaxOpenHeight), model.OpenSize);
        model.OpenSize = new(10, 10);
        Assert.Equal(new Size2(IslandModel.MinOpenWidth, IslandModel.MinOpenHeight), model.OpenSize);
    }

    [Fact]
    public void OpenSize_StartsAtTheOriginalSize()
    {
        Assert.Equal(new Size2(IslandModel.OpenWidth, IslandModel.OpenHeight), model.OpenSize);
    }
}
