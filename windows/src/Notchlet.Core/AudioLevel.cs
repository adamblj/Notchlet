namespace Notchlet.Core;

/// Calculs sur le niveau sonore pour l'égaliseur, mêmes règles que sur Mac.
public static class AudioLevel
{
    /// Ramène une amplitude (0 à 1) entre 0 et 1 sur une échelle en décibels, de −50 dB à 0 dB :
    /// proche de ce que l'oreille perçoit.
    public static double Normalized(double amplitude)
    {
        if (amplitude <= 0) return 0;
        var decibels = 20 * Math.Log10(amplitude);
        return Math.Clamp((decibels + 50) / 50, 0, 1);
    }

    /// Fait défiler les barres : la plus récente entre à droite.
    public static void Push(double[] levels, double level)
    {
        if (levels.Length == 0) return;
        Array.Copy(levels, 1, levels, 0, levels.Length - 1);
        levels[^1] = level;
    }
}
