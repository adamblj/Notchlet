using Notchlet.Core;

namespace Notchlet.Core.Tests;

public class SiteIconTests
{
    // Image de 4×4 entièrement transparente, puis les pixels donnés rendus opaques.
    static byte[] Pixels(params (int X, int Y)[] opaque)
    {
        var bgra = new byte[4 * 4 * 4];
        foreach (var (x, y) in opaque) bgra[(y * 4 + x) * 4 + 3] = 255;
        return bgra;
    }

    [Fact]
    public void IsOpaqueTile_OnlyWhenNoCornerIsTransparent()
    {
        var full = Enumerable.Range(0, 16).Select(i => (i % 4, i / 4)).ToArray();
        Assert.True(SiteIcon.IsOpaqueTile(Pixels(full), 4, 4));
        Assert.False(SiteIcon.IsOpaqueTile(Pixels((1, 1), (2, 2)), 4, 4));
    }

    [Fact]
    public void VisibleBounds_CutsTheEmptySpaceAroundTheLogo()
    {
        // Un logo décalé en bas à droite : on ne garde que lui.
        Assert.Equal((2, 1, 2, 3), SiteIcon.VisibleBounds(Pixels((2, 1), (3, 3)), 4, 4));
        Assert.Null(SiteIcon.VisibleBounds(Pixels(), 4, 4));
    }

    [Theory]
    [InlineData("My Hero Academia - Saison 3 | Anime-Sama - Streaming et catalogage d'animes et scans.", "ansembed.net", "Anime-Sama")]
    [InlineData("Naruto | Netflix", "netflix.com", "Netflix")]
    [InlineData("Netflix", "www.netflix.com", "Netflix")]
    [InlineData("Bande-annonce", "netflix.com", "Netflix")]
    [InlineData("Épisode 4 - Saison 1", "anime-sama.fr", "Anime-sama")]
    [InlineData("Doctor Who", "bbc.co.uk", "Bbc")]
    [InlineData("Novela", "globo.com.br", "Globo")]
    public void SiteName_PrefersTheNameInThePageTitle(string title, string domain, string expected) =>
        Assert.Equal(expected, SiteIcon.SiteName(title, domain));

    [Theory]
    [InlineData("ansembed.net", true)]
    [InlineData("netflix.com", true)]
    [InlineData("The Weeknd", false)]
    [InlineData("Mr. Robot", false)]
    [InlineData("192.168.1.20", false)]
    [InlineData("", false)]
    public void LooksLikeDomain_OnlyForBareDomains(string text, bool expected) =>
        Assert.Equal(expected, SiteIcon.LooksLikeDomain(text));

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
    // Le site peut ajouter l'année ou son nom après le titre du média.
    [InlineData("Comment braquer une banque (2026) · MIAW - Google Chrome", "Comment braquer une banque", true)]
    [InlineData("Naruto | Netflix - Google Chrome", "Naruto", true)]
    [InlineData("Lo-fi radio 2 - Google Chrome", "Lo-fi radio", false)]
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
