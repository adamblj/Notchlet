using System.Text.RegularExpressions;

namespace Notchlet.Core;

/// Quand un site ne fournit pas d'image à Windows, Chrome (et les navigateurs qui en dérivent)
/// envoie son propre logo à la place. Ces règles servent à le repérer et à retrouver le site,
/// pour afficher le logo du site plutôt que celui du navigateur.
public static class SiteIcon
{
    // Identifiants d'app (AppUserModelID) des navigateurs ; celui de Firefox est un hachage fixe.
    static readonly string[] BrowserIds = ["chrome", "msedge", "brave", "opera", "vivaldi", "firefox", "308046b0af4a39cb"];

    // Séparateurs entre le titre de la page et le nom du navigateur dans le titre de la fenêtre.
    static readonly string[] TitleSeparators = [" - ", " – ", " — "];

    public static bool IsBrowser(string appId) =>
        BrowserIds.Any(id => appId.Contains(id, StringComparison.OrdinalIgnoreCase));

    /// Domaine affiché dans la barre d'adresse (« youtube.com/watch?v=… » → « youtube.com »),
    /// sans « www. ». Null pour une recherche, une page interne ou un fichier.
    public static string? DomainFromAddress(string address)
    {
        var text = address.Trim();
        if (text.Length == 0 || text.Any(char.IsWhiteSpace)) return null;
        if (!text.Contains("://")) text = "https://" + text;
        if (!Uri.TryCreate(text, UriKind.Absolute, out var uri)) return null;
        if (uri.Scheme != Uri.UriSchemeHttp && uri.Scheme != Uri.UriSchemeHttps) return null;

        var host = uri.Host;
        if (host != "localhost" && !host.Contains('.')) return null;
        return host.StartsWith("www.", StringComparison.OrdinalIgnoreCase) ? host[4..] : host;
    }

    /// Une fenêtre de navigateur s'intitule « titre de la page - Google Chrome » : c'est celle
    /// de l'onglet qui joue quand ce titre commence par celui du média.
    public static bool WindowTitleMatches(string windowTitle, string mediaTitle)
    {
        // « (765) titre » : YouTube met le nombre de notifications devant ; les espaces multiples comptent pour un.
        windowTitle = Regex.Replace(Regex.Replace(windowTitle, @"\s+", " "), @"^\(\d+\) ", "");
        mediaTitle = Regex.Replace(mediaTitle, @"\s+", " ").Trim();
        if (mediaTitle.Length == 0 || !windowTitle.StartsWith(mediaTitle, StringComparison.Ordinal)) return false;
        var rest = windowTitle[mediaTitle.Length..];
        return rest.Length == 0 || TitleSeparators.Any(rest.StartsWith);
    }

    public static string FaviconUrl(string domain) =>
        $"https://www.google.com/s2/favicons?domain={Uri.EscapeDataString(domain)}&sz=128";

    /// Le logo d'un navigateur est rond, sur fond transparent ; une vraie pochette est pleine.
    /// `bgra` : pixels de l'image, 4 octets par pixel, l'alpha en dernier.
    public static bool LooksLikeAppLogo(byte[] bgra, int width, int height)
    {
        if (width <= 0 || height <= 0 || bgra.Length < width * height * 4) return false;
        byte AlphaAt(int x, int y) => bgra[(y * width + x) * 4 + 3];
        const byte Transparent = 16;
        return AlphaAt(0, 0) < Transparent && AlphaAt(width - 1, 0) < Transparent
            && AlphaAt(0, height - 1) < Transparent && AlphaAt(width - 1, height - 1) < Transparent;
    }
}
