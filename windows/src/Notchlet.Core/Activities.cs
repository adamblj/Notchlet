namespace Notchlet.Core;

/// Ce que l'île peut afficher quand elle est fermée (musique, alerte…).
/// Ajouter une fonctionnalité revient à créer un nouveau type qui implémente cette interface.
public interface IActivity
{
    /// Identifie le genre d'activité : un changement d'`Id` déclenche l'animation de l'île.
    string Id { get; }

    /// Temps d'affichage quand l'activité passe par la file des activités brèves.
    TimeSpan DisplayDuration { get; }

    /// Largeur ajoutée de chaque côté de la pilule quand l'activité est affichée.
    double ClosedWing { get; }
}

/// Planifie une action après un délai. L'app utilise le minuteur de l'interface ;
/// les tests, un planificateur manuel.
public interface IScheduler
{
    /// Le `Dispose` du résultat annule l'action si elle n'est pas encore partie.
    IDisposable Schedule(TimeSpan delay, Action action);
}
