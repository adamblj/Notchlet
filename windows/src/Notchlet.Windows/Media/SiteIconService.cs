using System.IO;
using System.Net.Http;
using System.Windows.Automation;
using System.Windows.Media;
using System.Windows.Media.Imaging;
using Notchlet.Core;

namespace Notchlet.Windows.Media;

/// Retrouve le site qui joue dans un navigateur et télécharge son logo.
/// Windows ne donne pas l'adresse du site : on la lit dans la barre d'adresse de la fenêtre
/// dont le titre correspond au média (c'est l'onglet affiché dans cette fenêtre).
sealed class SiteIconService
{
    static readonly HttpClient Http = CreateHttp();

    static HttpClient CreateHttp()
    {
        var http = new HttpClient { Timeout = TimeSpan.FromSeconds(5) };
        // Certains sites refusent les requêtes sans nom de client.
        http.DefaultRequestHeaders.UserAgent.ParseAdd("Mozilla/5.0 Notchlet");
        return http;
    }

    // Logo déjà téléchargé pour chaque domaine (null : pas de logo trouvé).
    readonly Dictionary<string, BitmapImage?> cache = new(StringComparer.OrdinalIgnoreCase);

    /// Domaine et logo du site qui joue `mediaTitle`, ou (null, null) s'il est introuvable.
    public async Task<(string? Domain, BitmapImage? Icon)> FindAsync(string mediaTitle)
    {
        // L'automatisation de l'interface peut prendre un moment : hors du thread de l'interface.
        var domain = await Task.Run(() => FindDomain(mediaTitle));
        if (domain is null) return (null, null);
        return (domain, await LoadIconAsync(domain));
    }

    static string? FindDomain(string mediaTitle)
    {
        try
        {
            var windows = AutomationElement.RootElement.FindAll(TreeScope.Children, Condition.TrueCondition);
            foreach (AutomationElement window in windows)
            {
                if (!SiteIcon.WindowTitleMatches(window.Current.Name, mediaTitle)) continue;

                // Le premier champ de texte modifiable d'une fenêtre de navigateur est sa barre d'adresse.
                var addressBar = window.FindFirst(TreeScope.Descendants, new AndCondition(
                    new PropertyCondition(AutomationElement.ControlTypeProperty, ControlType.Edit),
                    new PropertyCondition(AutomationElement.IsValuePatternAvailableProperty, true)));
                if (addressBar?.GetCurrentPattern(ValuePattern.Pattern) is ValuePattern value
                    && SiteIcon.DomainFromAddress(value.Current.Value) is { } domain)
                    return domain;
            }
        }
        catch (Exception)
        {
            // Fenêtre fermée pendant la recherche, ou accessibilité indisponible.
        }
        return null;
    }

    async Task<BitmapImage?> LoadIconAsync(string domain)
    {
        if (cache.TryGetValue(domain, out var cached)) return cached;
        BitmapImage? icon = null;
        // Google n'a pas le logo des sites peu connus : on le demande alors au site lui-même.
        string[] urls = [SiteIcon.FaviconUrl(domain), $"https://{domain}/apple-touch-icon.png", $"https://{domain}/favicon.ico"];
        foreach (var url in urls)
        {
            try
            {
                var bytes = await Http.GetByteArrayAsync(url);
                icon = new BitmapImage();
                icon.BeginInit();
                icon.CacheOption = BitmapCacheOption.OnLoad;
                icon.StreamSource = new MemoryStream(bytes);
                icon.EndInit();
                icon.Freeze();
                break;
            }
            catch (Exception)
            {
                // Pas de réseau, pas de logo à cette adresse, ou une page au lieu d'une image : adresse suivante.
                icon = null;
            }
        }
        cache[domain] = icon;
        return icon;
    }

    /// Vrai si l'image ressemble au logo rond d'un navigateur (coins transparents).
    public static bool LooksLikeAppLogo(BitmapSource image)
    {
        try
        {
            var bgra = new FormatConvertedBitmap(image, PixelFormats.Bgra32, null, 0);
            var width = bgra.PixelWidth;
            var height = bgra.PixelHeight;
            var pixels = new byte[width * height * 4];
            bgra.CopyPixels(pixels, width * 4, 0);
            return SiteIcon.LooksLikeAppLogo(pixels, width, height);
        }
        catch (Exception)
        {
            return false;
        }
    }
}
