using Notchlet.Core;

namespace Notchlet.Windows.Activities;

/// Activité de fond : un morceau est en cours. Au repos, l'île reste un trait,
/// un peu plus long que sans musique ; le lecteur s'affiche quand elle s'ouvre.
sealed class MusicActivity : IActivity
{
    public string Id => "music";
    public TimeSpan DisplayDuration => TimeSpan.FromSeconds(3);
    public double ClosedWing => 34;
}
