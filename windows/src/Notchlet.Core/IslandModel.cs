namespace Notchlet.Core;

public enum IslandState { Closed, Open }

/// Dimensions de la forme de l'île, en unités WPF.
public readonly record struct IslandShape(double Width, double Height, double TopRadius, double BottomRadius);

/// Largeur et hauteur, en unités WPF.
public readonly record struct Size2(double Width, double Height);

/// État de l'île : ouverte ou fermée, et activité affichée quand elle est fermée.
public sealed class IslandModel
{
    public const double ClosedWidth = 190;
    public const double ClosedHeight = 32;
    public const double OpenWidth = 345;
    public const double OpenHeight = 174;

    // Au repos, l'île n'est qu'un trait en haut de l'écran : sans barre des menus sur PC,
    // une pilule cacherait le haut des fenêtres (onglets, barres de titre).
    public const double CompactWidth = 100;
    public const double CompactWidthWithMusic = 140;
    public const double CompactHeight = 6;
    const double CompactBottomRadius = 3;

    /// Marges de la zone de survol : autour du trait, et autour de l'île ouverte.
    const double CompactHoverMargin = 20;
    const double OpenHoverMargin = 8;

    const double ClosedTopRadius = 6;
    const double ClosedBottomRadius = 10;
    const double OpenTopRadius = 9;
    const double OpenBottomRadius = 26;

    readonly ActivityQueue queue;
    IslandState state;
    IActivity? background;

    public IslandModel(ActivityQueue queue)
    {
        this.queue = queue;
        queue.Changed += () => Changed?.Invoke();
    }

    public event Action? Changed;

    public IslandState State
    {
        get => state;
        set { if (state != value) { state = value; Changed?.Invoke(); } }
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
            // La forme retire le rayon du haut de chaque côté : on l'ajoute à la largeur.
            if (state == IslandState.Open)
                return new(OpenWidth + 2 * OpenTopRadius, OpenHeight, OpenTopRadius, OpenBottomRadius);
            if (IsCompact)
                return new(background is null ? CompactWidth : CompactWidthWithMusic, CompactHeight, 0, CompactBottomRadius);
            var wing = Displayed?.ClosedWing ?? 0;
            return new(ClosedWidth + 2 * ClosedTopRadius + 2 * wing, ClosedHeight,
                       ClosedTopRadius, ClosedBottomRadius);
        }
    }

    /// Zone où la souris garde l'île ouverte, ou l'ouvre après le délai de survol, centrée
    /// en haut de l'écran. Au repos, c'est une bande de la hauteur du trait, collée au bord :
    /// il faut pousser la souris tout en haut, un passage sur les onglets ne suffit pas.
    public Size2 HoverArea
    {
        get
        {
            var shape = Shape;
            if (state == IslandState.Open)
                return new(shape.Width + 2 * OpenHoverMargin, shape.Height + OpenHoverMargin);
            if (IsCompact)
                return new(CompactWidth + 2 * CompactHoverMargin, CompactHeight);
            return new(shape.Width, shape.Height);
        }
    }
}
