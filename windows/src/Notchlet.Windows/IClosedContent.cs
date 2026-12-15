namespace Notchlet.Windows;

/// Vues affichées de chaque côté de la pilule quand l'île est fermée.
interface IClosedContent
{
    object? Left { get; }
    object? Right { get; }
}
