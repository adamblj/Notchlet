using Notchlet.Core;

namespace Notchlet.Core.Tests;

public class IslandPerimeterTests
{
    static void Near((double X, double Y) expected, (double X, double Y) actual)
    {
        Assert.Equal(expected.X, actual.X, 3);
        Assert.Equal(expected.Y, actual.Y, 3);
    }

    [Fact]
    public void StartsAtTopCenter_AndEndsThere()
    {
        Near((95, 0), IslandPerimeter.PointAt(190, 32, 16, 0));
        Near((95, 0), IslandPerimeter.PointAt(190, 32, 16, 1));
    }

    [Fact]
    public void HalfwayIsBottomCenter() =>
        Near((95, 32), IslandPerimeter.PointAt(190, 32, 16, 0.5));

    [Fact]
    public void GoesClockwise_RightSideFirst()
    {
        // Un cercle (carré de rayon moitié) : un quart du tour est le milieu du côté droit.
        Near((40, 20), IslandPerimeter.PointAt(40, 40, 20, 0.25));
        Near((0, 20), IslandPerimeter.PointAt(40, 40, 20, 0.75));
    }

    [Fact]
    public void MovesAtEvenSpeedAlongStraightEdges()
    {
        // Rectangle sans arrondi 100 × 50 : 300 de tour, 50 du haut au coin droit.
        Near((100, 0), IslandPerimeter.PointAt(100, 50, 0, 50 / 300.0));
        Near((100, 25), IslandPerimeter.PointAt(100, 50, 0, 75 / 300.0));
    }
}
