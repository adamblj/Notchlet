namespace Notchlet.Core;

public enum IslandState { Closed, Open }

/// Dimensions de la forme de l'île, en unités WPF.
public readonly record struct IslandShape(double Width, double Height, double TopRadius, double BottomRadius);

/// État de l'île : ouverte ou fermée, et activité affichée quand elle est fermée.
public sealed class IslandModel
{
    public const double ClosedWidth = 190;
    public const double ClosedHeight = 32;
    public const double OpenWidth = 345;
    public const double OpenHeight = 174;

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

    public IslandShape Shape
    {
        get
        {
            // La forme retire le rayon du haut de chaque côté : on l'ajoute à la largeur.
            if (state == IslandState.Open)
                return new(OpenWidth + 2 * OpenTopRadius, OpenHeight, OpenTopRadius, OpenBottomRadius);
            var wing = Displayed?.ClosedWing ?? 0;
            return new(ClosedWidth + 2 * ClosedTopRadius + 2 * wing, ClosedHeight,
                       ClosedTopRadius, ClosedBottomRadius);
        }
    }
}
