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
    public void BoostsSaturation_OfADullColor()
    {
        // Rouge terne (100, 50, 50) → luminosité 0,7, saturation 0,5 × 1,4 = 0,7.
        var accent = ArtworkAccent.FromPixels(Pixels((100, 50, 50, 255)));
        Assert.Equal(((byte)178, (byte)54, (byte)54), accent);
    }

    [Fact]
    public void PicksTheMostPresentColor_NotTheAverage()
    {
        // Deux pixels rouges, un bleu : le rouge l'emporte (une moyenne donnerait du violet),
        // et il est ravivé jusqu'au rouge pur.
        var accent = ArtworkAccent.FromPixels(Pixels((220, 20, 20, 255), (220, 20, 20, 255), (20, 20, 220, 255)));
        Assert.Equal(((byte)220, (byte)0, (byte)0), accent);
    }

    [Fact]
    public void IgnoresBlackAndWhiteBackgrounds()
    {
        // Pochette surtout noire et blanche avec un peu de vert : c'est le vert qui compte.
        var accent = ArtworkAccent.FromPixels(Pixels(
            (0, 0, 0, 255), (0, 0, 0, 255), (255, 255, 255, 255), (255, 255, 255, 255), (30, 200, 60, 255)));
        Assert.Equal(((byte)0, (byte)200, (byte)35), accent);
        Assert.Null(ArtworkAccent.FromPixels(Pixels((0, 0, 0, 255), (255, 255, 255, 255))));
    }

    [Fact]
    public void IgnoresTransparentPixels()
    {
        Assert.Equal(((byte)255, (byte)128, (byte)0),
            ArtworkAccent.FromPixels(Pixels((255, 128, 0, 255), (0, 0, 255, 0))));
        Assert.Null(ArtworkAccent.FromPixels(Pixels((0, 0, 0, 0))));
    }
}
