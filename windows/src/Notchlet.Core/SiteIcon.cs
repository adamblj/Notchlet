using System.Text.RegularExpressions;

namespace Notchlet.Core;

/// Quand un site ne fournit pas d'image à Windows, Chrome (et les navigateurs qui en dérivent)
/// envoie son propre logo à la place. Ces règles servent à le repérer et à retrouver le site,
/// pour afficher le logo du site plutôt que celui du navigateur.
public static class SiteIcon
{
    // Identifiants d'app (AppUserModelID) des navigateurs ; celui de Firefox est un hachage fixe.
    static readonly string[] BrowserIds = ["chrome", "msedge", "brave", "opera", "vivaldi", "firefox", "308046b0af4a39cb"];

    // Ce qui peut suivre le titre du média dans celui de la fenêtre : le nom du navigateur après
    // un tiret, ou un ajout du site (« Comment braquer une banque (2026) · MIAW »).
    static readonly string[] TitleSeparators = [" - ", " – ", " — ", " · ", " | ", " ("];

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

    // Avant-dernières parties qui ne sont pas le nom du site : « bbc.co.uk », « globo.com.br ».
    static readonly string[] SecondLevelSuffixes = ["co", "com", "net", "org", "gov", "ac", "edu"];

    /// Chrome met le domaine de la page (« netflix.com ») à la place de l'artiste quand le site n'en donne pas.
    /// La dernière partie commence par une lettre : une adresse IP (« 192.168.1.20 ») n'en est pas un.
    public static bool LooksLikeDomain(string text) =>
        Regex.IsMatch(text.Trim(), @"^([a-z0-9-]+\.)+[a-z][a-z0-9-]*$", RegexOptions.IgnoreCase);

    /// Nom du site à montrer à la place d'un domaine. Dans l'ordre : le morceau du titre de la page
    /// qui porte le nom du domaine (« Naruto | Netflix ») ; le nom après « | », qui est souvent celui
    /// du site, même quand le domaine est celui d'un lecteur intégré (« … | Anime-Sama - Streaming… »
    /// sur ansembed.net) ; sinon le domaine en mot (« netflix.com » → « Netflix »).
    public static string SiteName(string pageTitle, string domain)
    {
        var parts = domain.Trim().Split('.');
        var label = parts.Length >= 3 && SecondLevelSuffixes.Contains(parts[^2].ToLowerInvariant()) ? parts[^3]
            : parts.Length >= 2 ? parts[^2] : parts[0];
        static string Letters(string s) => new(s.Where(char.IsLetterOrDigit).Select(char.ToLowerInvariant).ToArray());

        var segments = Regex.Split(pageTitle, @" [|·–—-] ").Select(s => s.Trim());
        var named = segments.FirstOrDefault(s => s.Length > 0 && Letters(s) == Letters(label));
        if (named is not null) return named;

        var pipe = pageTitle.LastIndexOf(" | ", StringComparison.Ordinal);
        if (pipe >= 0)
        {
            var site = Regex.Split(pageTitle[(pipe + 3)..], @" [–—-] ")[0].Trim();
            if (site.Length is > 0 and <= 30) return site;
        }
        return label.Length == 0 ? domain : char.ToUpperInvariant(label[0]) + label[1..];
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

    /// Logo sans aucun coin transparent (« miaw.tv » : un carré sombre plein) : c'est déjà une
    /// tuile, on l'affiche en entier comme une pochette plutôt que posé sur un carré clair.
    public static bool IsOpaqueTile(byte[] bgra, int width, int height)
    {
        if (width <= 0 || height <= 0 || bgra.Length < width * height * 4) return false;
        byte AlphaAt(int x, int y) => bgra[(y * width + x) * 4 + 3];
        const byte Opaque = 240;
        return AlphaAt(0, 0) >= Opaque && AlphaAt(width - 1, 0) >= Opaque
            && AlphaAt(0, height - 1) >= Opaque && AlphaAt(width - 1, height - 1) >= Opaque;
    }

    /// Rectangle des pixels visibles d'un logo, pour couper le vide autour et le centrer.
    /// Null si l'image est entièrement transparente.
    public static (int X, int Y, int Width, int Height)? VisibleBounds(byte[] bgra, int width, int height)
    {
        const byte Visible = 16;
        int left = width, top = height, right = -1, bottom = -1;
        for (var y = 0; y < height; y++)
            for (var x = 0; x < width; x++)
            {
                if (bgra[(y * width + x) * 4 + 3] < Visible) continue;
                left = Math.Min(left, x); right = Math.Max(right, x);
                top = Math.Min(top, y); bottom = Math.Max(bottom, y);
            }
        return right < 0 ? null : (left, top, right - left + 1, bottom - top + 1);
    }
}
