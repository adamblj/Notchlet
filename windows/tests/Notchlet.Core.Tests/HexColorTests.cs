using Notchlet.Core;

namespace Notchlet.Core.Tests;

public sealed class HexColorTests
{
    [Fact]
    public void Parse_ReadsRgb_AndRoundTrips()
    {
        Assert.Equal(((byte)0xFA, (byte)0xA6, (byte)0x33), HexColor.Parse("#FAA633", HexColor.DefaultAccent));
        Assert.Equal("#0A84FF", HexColor.Format(0x0A, 0x84, 0xFF));
    }

    [Theory]
    [InlineData(null)]
    [InlineData("")]
    [InlineData("#12345")]
    [InlineData("#GGGGGG")]
    public void Parse_Invalid_GivesFallback(string? hex) =>
        Assert.Equal(((byte)0x0A, (byte)0x84, (byte)0xFF), HexColor.Parse(hex, "#0A84FF"));

    [Fact]
    public void Settings_DefaultToSamisAppearance()
    {
        var s = new AppSettings();
        Assert.Equal("#FAA633", s.AccentColor);
        Assert.Equal(IslandStyle.Black, s.IslandStyle);
        Assert.Equal(0.25, s.GlassShade);
        Assert.False(s.TransparentWhenClosed);
    }
}
