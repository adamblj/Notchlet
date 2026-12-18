namespace Notchlet.Core;

public enum IslandState { Closed, Open }

/// Dimensions de la forme de l'île, en unités WPF : un rectangle aux quatre coins arrondis.
public readonly record struct IslandShape(double Width, double Height, double Radius);

/// Largeur et hauteur, en unités WPF.
public readonly record struct Size2(double Width, double Height);

/// État de l'île : ouverte ou fermée, et activité affichée quand elle est fermée.
public sealed class IslandModel
{
    public const double ClosedWidth = 190;
    public const double ClosedHeight = 32;
    public const double OpenWidth = 345;
    public const double OpenHeight = 174;
    /// Ligne de volume dépliée sous les commandes de lecture : l'île ouverte grandit d'autant.
    public const double VolumeRowHeight = 34;

    /// L'île flotte, comme sur iPhone : un petit écart la sépare du haut de l'écran.
    public const double FloatingGap = 5;

    // Au repos, l'île n'est qu'une fine barre : sans barre des menus sur PC,
    // une pilule cacherait le haut des fenêtres (onglets, barres de titre).
    public const double CompactWidth = 100;
    public const double CompactWidthWithMusic = 140;
    public const double CompactHeight = 6;

    /// Marges de la zone de survol : autour de la barre, et autour de l'île ouverte.
    const double CompactHoverMargin = 20;
    const double OpenHoverMargin = 8;

    // La barre et la pilule sont des capsules ; l'île ouverte, un rectangle très arrondi.
    const double OpenRadius = 34;

    /// Taille de l'île ouverte choisie en tirant un coin : en dessous, le lecteur ne tiendrait plus.
    public const double MinOpenWidth = 270;
    public const double MaxOpenWidth = 440;
    public const double MinOpenHeight = 150;
    public const double MaxOpenHeight = 230;

    readonly ActivityQueue queue;
    IslandState state;
    IActivity? background;
    bool showsVolume;
    double contentHeightDelta;
    Size2 openSize = new(OpenWidth, OpenHeight);
    Size2 idleSize = new(CompactWidth, CompactHeight);
    Size2 musicSize = new(CompactWidthWithMusic, CompactHeight);

    public IslandModel(ActivityQueue queue)
    {
        this.queue = queue;
        queue.Changed += () => Changed?.Invoke();
    }

    public event Action? Changed;

    public IslandState State
    {
        get => state;
        set
        {
            if (state == value) return;
            state = value;
            // À la fermeture, ligne de volume et liste des sorties se replient : l'île se rouvre à sa taille normale.
            if (value == IslandState.Closed)
            {
                showsVolume = false;
                contentHeightDelta = 0;
            }
            Changed?.Invoke();
        }
    }

    /// Ligne de volume dépliée dans l'île ouverte.
    public bool ShowsVolume
    {
        get => showsVolume;
        set { if (showsVolume != value) { showsVolume = value; Changed?.Invoke(); } }
    }

    /// Écart de hauteur du contenu ouvert (ex. liste des sorties plus courte que le lecteur) :
    /// l'île grandit ou rapetisse d'autant, avec son ressort.
    public double ContentHeightDelta
    {
        get => contentHeightDelta;
        set { if (contentHeightDelta != value) { contentHeightDelta = value; Changed?.Invoke(); } }
    }

    /// Largeur et hauteur de l'île ouverte (lecteur seul, sans ligne de volume) ; l'île fermée (trait, pilule) garde sa taille.
    public Size2 OpenSize
    {
        get => openSize;
        set
        {
            value = new(Math.Clamp(value.Width, MinOpenWidth, MaxOpenWidth), Math.Clamp(value.Height, MinOpenHeight, MaxOpenHeight));
            if (openSize != value) { openSize = value; Changed?.Invoke(); }
        }
    }

    /// Taille du trait au repos, sans puis avec la musique (réglages Général).
    public Size2 IdleSize
    {
        get => idleSize;
        set { if (idleSize != value) { idleSize = value; Changed?.Invoke(); } }
    }

    public Size2 MusicSize
    {
        get => musicSize;
        set { if (musicSize != value) { musicSize = value; Changed?.Invoke(); } }
    }

    /// Activité de fond (la musique), affichée quand la file des activités brèves est vide.
    public IActivity? Background
    {
        get => background;
        set { if (!ReferenceEquals(background, value)) { background = value; Changed?.Invoke(); } }
    }

    /// Une activité brève passe avant l'activité de fond, puis celle-ci revient.
    public IActivity? Displayed => queue.Current ?? background;

    /// Fermée sans alerte en cours : l'île est réduite à un trait, même pendant la musique.
    public bool IsCompact => state == IslandState.Closed && queue.Current is null;

    public IslandShape Shape
    {
        get
        {
            if (state == IslandState.Open)
                return new(openSize.Width, openSize.Height + (showsVolume ? VolumeRowHeight : 0) + contentHeightDelta, OpenRadius);
            if (IsCompact)
            {
                var bar = background is null ? idleSize : musicSize;
                return new(bar.Width, bar.Height, bar.Height / 2);
            }
            var wing = Displayed?.ClosedWing ?? 0;
            return new(ClosedWidth + 2 * wing, ClosedHeight, ClosedHeight / 2);
        }
    }

    /// Zone où la souris garde l'île ouverte, ou l'ouvre après le délai de survol, centrée
    /// en haut de l'écran et partant du bord, écart compris. Au repos, elle s'arrête au bas
    /// de la barre : il faut pousser la souris tout en haut, un passage sur les onglets ne suffit pas.
    public Size2 HoverArea
    {
        get
        {
            var shape = Shape;
            // Contenu plus court (liste des sorties) : la zone garde l'ancien bas de l'île, où la
            // souris vient de cliquer, sinon l'île se fermerait sous elle.
            if (state == IslandState.Open)
                return new(shape.Width + 2 * OpenHoverMargin,
                    FloatingGap + shape.Height + Math.Max(0, -contentHeightDelta) + OpenHoverMargin);
            if (IsCompact)
                return new(idleSize.Width + 2 * CompactHoverMargin, FloatingGap + shape.Height);
            return new(shape.Width, FloatingGap + shape.Height);
        }
    }
}
