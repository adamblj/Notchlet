namespace Notchlet.Core;

/// Position de lecture relevée à `UpdatedAt` : entre deux relevés, on l'estime.
public sealed record PlaybackProgress(TimeSpan Position, TimeSpan Duration, bool IsPlaying, DateTime UpdatedAt)
{
    public TimeSpan EstimatedPosition(DateTime now)
    {
        var position = IsPlaying ? Position + (now - UpdatedAt) : Position;
        if (position < TimeSpan.Zero) return TimeSpan.Zero;
        return Duration > TimeSpan.Zero && position > Duration ? Duration : position;
    }

    /// Entre 0 et 1 ; 0 quand la durée est inconnue (flux en direct).
    public double Fraction(DateTime now) =>
        Duration <= TimeSpan.Zero ? 0 : EstimatedPosition(now) / Duration;

    /// Où aller pour reculer ou avancer de `by` (boutons −10 s / +10 s), sans sortir du morceau.
    public TimeSpan SkipTarget(TimeSpan by, DateTime now)
    {
        var target = EstimatedPosition(now) + by;
        return target < TimeSpan.Zero ? TimeSpan.Zero : target > Duration ? Duration : target;
    }

    /// « 1:05 », ou « 1:02:03 » au-delà d'une heure.
    public static string FormatTime(TimeSpan time)
    {
        if (time < TimeSpan.Zero) time = TimeSpan.Zero;
        var total = (int)time.TotalSeconds;
        return total >= 3600
            ? $"{total / 3600}:{total / 60 % 60:00}:{total % 60:00}"
            : $"{total / 60}:{total % 60:00}";
    }

    /// « -1:05 », ou « -1:02:03 » au-delà d'une heure.
    public static string FormatRemaining(TimeSpan remaining) => "-" + FormatTime(remaining);
}
