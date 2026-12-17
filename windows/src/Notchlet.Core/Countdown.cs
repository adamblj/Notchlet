namespace Notchlet.Core;

/// Minuteur : un décompte qu'on peut mettre en pause, allonger d'une minute ou arrêter.
/// L'heure est passée en paramètre, pour les tests.
public sealed class Countdown
{
    TimeSpan total;
    TimeSpan left;
    // Heure de la dernière reprise ; null en pause ou à l'arrêt.
    DateTime? runningSince;

    public bool IsActive { get; private set; }
    public bool IsPaused => IsActive && runningSince is null;

    public event Action? Changed;

    public void Start(TimeSpan duration, DateTime now)
    {
        total = left = duration;
        runningSince = now;
        IsActive = true;
        Changed?.Invoke();
    }

    public void Pause(DateTime now)
    {
        if (runningSince is null) return;
        left = Remaining(now);
        runningSince = null;
        Changed?.Invoke();
    }

    public void Resume(DateTime now)
    {
        if (!IsPaused) return;
        runningSince = now;
        Changed?.Invoke();
    }

    /// +1 min : le temps restant et la durée totale s'allongent, le halo recule d'autant.
    public void AddMinute(DateTime now)
    {
        if (!IsActive) return;
        left = Remaining(now) + TimeSpan.FromMinutes(1);
        total += TimeSpan.FromMinutes(1);
        if (runningSince is not null) runningSince = now;
        Changed?.Invoke();
    }

    public void Stop()
    {
        if (!IsActive) return;
        IsActive = false;
        runningSince = null;
        Changed?.Invoke();
    }

    public TimeSpan Remaining(DateTime now)
    {
        if (!IsActive) return TimeSpan.Zero;
        var remaining = runningSince is { } since ? left - (now - since) : left;
        return remaining > TimeSpan.Zero ? remaining : TimeSpan.Zero;
    }

    /// Part écoulée, de 0 (départ) à 1 (fini).
    public double Elapsed(DateTime now) =>
        total <= TimeSpan.Zero ? 1 : 1 - Remaining(now) / total;

    public bool IsFinished(DateTime now) => IsActive && Remaining(now) <= TimeSpan.Zero;

    /// « 4:05 », ou « 1:02:05 » au-delà d'une heure ; arrondi à la seconde du dessus, comme un minuteur.
    public static string Format(TimeSpan time)
    {
        var total = (int)Math.Ceiling(time.TotalSeconds);
        return total >= 3600
            ? $"{total / 3600}:{total / 60 % 60:00}:{total % 60:00}"
            : $"{total / 60}:{total % 60:00}";
    }
}
