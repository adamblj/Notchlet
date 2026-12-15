using Notchlet.Core;

namespace Notchlet.Core.Tests;

public class SiteIconTests
{
    [Theory]
    [InlineData("Chrome")]
    [InlineData("Chrome.UserData.Profile1")]
    [InlineData("MSEdge")]
    [InlineData("Brave")]
    [InlineData("308046B0AF4A39CB")] // Firefox
    [InlineData("Opera")]
    [InlineData("Vivaldi")]
    public void Browsers_AreRecognized(string appId) => Assert.True(SiteIcon.IsBrowser(appId));

    [Theory]
    [InlineData("Spotify.exe")]
    [InlineData("SpotifyAB.SpotifyMusic_zpdnekdrzrea0!Spotify")]
    [InlineData("")]
    public void OtherApps_AreNotBrowsers(string appId) => Assert.False(SiteIcon.IsBrowser(appId));

    [Theory]
    [InlineData("youtube.com/watch?v=abc", "youtube.com")]
    [InlineData("https://www.deezer.com/fr/", "deezer.com")]
    [InlineData("www.twitch.tv", "twitch.tv")]
    [InlineData("music.youtube.com", "music.youtube.com")]
    [InlineData("http://localhost:3000/page", "localhost")]
    [InlineData("  soundcloud.com/artist  ", "soundcloud.com")]
    public void DomainFromAddress_ExtractsTheHost(string address, string expected) =>
        Assert.Equal(expected, SiteIcon.DomainFromAddress(address));

    [Theory]
    [InlineData("")]
    [InlineData("recherche avec des espaces")]
    [InlineData("chrome://settings")]
    [InlineData("file:///C:/musique.mp3")]
    [InlineData("motseul")]
    public void DomainFromAddress_RejectsNonWebAddresses(string address) =>
        Assert.Null(SiteIcon.DomainFromAddress(address));

    [Theory]
    [InlineData("Lo-fi radio - Google Chrome", "Lo-fi radio", true)]
    [InlineData("Lo-fi radio – Personnel – Microsoft Edge", "Lo-fi radio", true)]
    [InlineData("Lo-fi radio — Mozilla Firefox", "Lo-fi radio", true)]
    [InlineData("Autre page - Google Chrome", "Lo-fi radio", false)]
    [InlineData("Lo-fi radio", "", false)]
    // YouTube met le nombre de notifications devant, et Windows peut garder des espaces en trop.
    [InlineData("(765) Quoi de neuf scooby doo intro française - YouTube - Google Chrome", "Quoi de neuf scooby doo   intro française", true)]
    [InlineData("(3) Lo-fi radio", "Lo-fi radio", true)]
    public void WindowTitleMatches_WhenItStartsWithTheMediaTitle(string window, string media, bool expected) =>
        Assert.Equal(expected, SiteIcon.WindowTitleMatches(window, media));

    [Fact]
    public void FaviconUrl_AsksForALargeIcon() =>
        Assert.Equal("https://www.google.com/s2/favicons?domain=deezer.com&sz=128", SiteIcon.FaviconUrl("deezer.com"));

    // Image 4 × 4 en BGRA : alpha en position 3 de chaque pixel.
    static byte[] Image(byte cornerAlpha, byte centerAlpha = 255)
    {
        var pixels = new byte[4 * 4 * 4];
        for (var i = 0; i < 16; i++) pixels[i * 4 + 3] = centerAlpha;
        foreach (var (x, y) in new[] { (0, 0), (3, 0), (0, 3), (3, 3) }) pixels[(y * 4 + x) * 4 + 3] = cornerAlpha;
        return pixels;
    }

    [Fact]
    public void RoundLogo_WithTransparentCorners_LooksLikeAppLogo() =>
        Assert.True(SiteIcon.LooksLikeAppLogo(Image(cornerAlpha: 0), 4, 4));

    [Fact]
    public void OpaqueArtwork_IsNotALogo() =>
        Assert.False(SiteIcon.LooksLikeAppLogo(Image(cornerAlpha: 255), 4, 4));

    [Fact]
    public void TooSmallBuffer_IsNotALogo() =>
        Assert.False(SiteIcon.LooksLikeAppLogo(new byte[8], 4, 4));
}
