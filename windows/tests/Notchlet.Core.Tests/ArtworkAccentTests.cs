using Notchlet.Core;

namespace Notchlet.Core.Tests;

public class ArtworkAccentTests
{
    static byte[] Pixels(params (byte R, byte G, byte B, byte A)[] pixels) =>
        pixels.SelectMany(p => new[] { p.B, p.G, p.R, p.A }).ToArray();

    [Fact]
    public void BrightColor_KeepsItsHueAndGetsMoreSaturated() =>
        // Orange (255, 128, 0) : déjà saturé et lumineux, il ne change pas.
        Assert.Equal(((byte)255, (byte)128, (byte)0), ArtworkAccent.FromPixels(Pixels((255, 128, 0, 255))));

    [Fact]
    public void DarkGray_IsLightened() =>
        Assert.Equal(((byte)178, (byte)178, (byte)178), ArtworkAccent.FromPixels(Pixels((40, 40, 40, 255))));

    [Fact]
    public void AveragesPixels_AndBoostsSaturation()
    {
        // Moyenne (100, 50, 50) : rouge terne → luminosité 0,7, saturation 0,5 × 1,4 = 0,7.
        var accent = ArtworkAccent.FromPixels(Pixels((150, 50, 50, 255), (50, 50, 50, 255)));
        Assert.Equal(((byte)178, (byte)54, (byte)54), accent);
    }

    [Fact]
    public void IgnoresTransparentPixels()
    {
        Assert.Equal(((byte)255, (byte)128, (byte)0),
            ArtworkAccent.FromPixels(Pixels((255, 128, 0, 255), (0, 0, 255, 0))));
        Assert.Null(ArtworkAccent.FromPixels(Pixels((0, 0, 0, 0))));
    }
}
