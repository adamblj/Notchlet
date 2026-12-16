using System.Windows.Media;

namespace Notchlet.Windows;

/// Vues affichées de chaque côté de la pilule quand l'île est fermée.
interface IClosedContent
{
    object? Left { get; }
    object? Right { get; }

    /// Couleur du halo tant que la pilule est affichée ; null : le halo garde sa couleur de repos.
    Color? Halo => null;
}
