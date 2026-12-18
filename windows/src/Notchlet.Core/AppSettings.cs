using System.Text.Json;

namespace Notchlet.Core;

/// Réglages de l'app. Les valeurs ci-dessous s'appliquent tant que l'utilisateur n'a rien changé.
public sealed record AppSettings
{
    /// Temps de survol avant l'ouverture de l'île, en secondes.
    public double HoverDelaySeconds { get; init; } = 0.2;

    /// Largeur et hauteur de l'île ouverte, choisies en tirant un de ses coins du bas.
    public double IslandWidth { get; init; } = IslandModel.OpenWidth;
    public double IslandHeight { get; init; } = IslandModel.OpenHeight;

    /// Ouvre l'île quelques secondes quand le morceau change.
    public MusicColorStyle MusicColorStyle { get; init; } = MusicColorStyle.Gradient;

    public bool QuickPeekEnabled { get; init; } = true;
    public double QuickPeekSeconds { get; init; } = 2;

    public bool ChargeAlertEnabled { get; init; } = true;
    public bool LowBatteryAlertEnabled { get; init; } = true;
    /// Niveau de batterie, en pourcentage, sous lequel le halo passe au rouge orangé.
    public int LowBatteryThreshold { get; init; } = 20;

    /// Minuteur : son à la fin, et halo qui se vide pendant le décompte (sinon le halo reste normal).
    public bool TimerSoundEnabled { get; init; } = true;
    public bool TimerHaloEnabled { get; init; } = true;

    public bool LaunchAtLogin { get; init; }

    /// Couleur d'accent ("#RRGGBB") : boutons, curseurs et contours de l'île, minuteur.
    public string AccentColor { get; init; } = HexColor.DefaultAccent;

    /// Apparence de l'île ouverte, sa couleur (styles Couleur et Néon), et l'opacité du voile du verre.
    public IslandStyle IslandStyle { get; init; } = IslandStyle.Black;
    public string IslandColor { get; init; } = HexColor.DefaultIsland;
    public bool IslandColorFollowsArtwork { get; init; }
    public double GlassShade { get; init; } = 0.25;

    /// Au repos, sans alerte ni minuteur, le trait et son halo disparaissent.
    public bool TransparentWhenClosed { get; init; }

    /// Comportement. Survol et balayage sont les deux moyens d'ouvrir l'île : les réglages en gardent un.
    public bool ExpandOnHover { get; init; } = true;
    public IslandShortcut IslandShortcut { get; init; } = IslandShortcut.None;
    /// Ctrl+Alt+T ouvre ou ferme la page Minuteur.
    public bool PageShortcutsEnabled { get; init; }
    public bool HideInFullscreen { get; init; } = true;
    /// Nom Windows de l'écran choisi (« \\.\DISPLAY2 ») ; vide : l'écran principal.
    public string Display { get; init; } = "";

    /// Taille du trait au repos, sans puis avec la musique.
    public double IdleWidth { get; init; } = IslandModel.CompactWidth;
    public double IdleHeight { get; init; } = IslandModel.CompactHeight;
    public double MusicWidth { get; init; } = IslandModel.CompactWidthWithMusic;
    public double MusicHeight { get; init; } = IslandModel.CompactHeight;

    /// Gestes au pavé tactile (deux doigts) ou à la molette.
    public bool NaturalMovement { get; init; }
    public bool SwipeToOpen { get; init; } = true;
    public bool SwipeToSkip { get; init; } = true;
}

/// Raccourci qui ouvre ou ferme l'île : quelques combinaisons au choix, comme chez Sami.
public enum IslandShortcut { None, CtrlAltN, AltWinN, CtrlAltSpace }

/// Lit et écrit les réglages dans un fichier JSON.
public sealed class SettingsStore(string path)
{
    static readonly JsonSerializerOptions Options = new() { WriteIndented = true };

    /// Chemin par défaut : `%AppData%\Notchlet\settings.json`.
    public static string DefaultPath => Path.Combine(
        Environment.GetFolderPath(Environment.SpecialFolder.ApplicationData), "Notchlet", "settings.json");

    public event Action<AppSettings>? Saved;

    /// Un fichier absent ou illisible ne doit pas empêcher l'app de démarrer.
    public AppSettings Load()
    {
        try
        {
            if (!File.Exists(path)) return new AppSettings();
            return JsonSerializer.Deserialize<AppSettings>(File.ReadAllText(path), Options) ?? new AppSettings();
        }
        catch (Exception e) when (e is JsonException or IOException or UnauthorizedAccessException)
        {
            return new AppSettings();
        }
    }

    public void Save(AppSettings settings)
    {
        Directory.CreateDirectory(Path.GetDirectoryName(path)!);
        // Écrit à côté puis remplace : une coupure en pleine écriture ne laisse pas un fichier tronqué.
        var temp = path + ".tmp";
        File.WriteAllText(temp, JsonSerializer.Serialize(settings, Options));
        File.Move(temp, path, overwrite: true);
        Saved?.Invoke(settings);
    }
}
