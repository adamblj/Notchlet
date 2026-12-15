using System.Runtime.InteropServices;

namespace Notchlet.Windows.Media;

/// Niveau du son joué par le PC, lu sur la sortie audio par défaut (Core Audio).
/// Aucun son n'est capturé ni enregistré : Windows donne seulement la crête du signal.
sealed class AudioMeter
{
    const int ClsctxAll = 0x17;
    static readonly Guid MeterId = new("C02216F6-8C67-4B5B-9D00-D008E73E0064");

    IAudioMeterInformation? meter;

    /// À rappeler pour suivre un changement de sortie audio (casque branché…).
    public void Reset() => meter = null;

    /// Crête du son entre 0 et 1, ou null si la sortie audio est inaccessible.
    public float? ReadPeak()
    {
        try
        {
            meter ??= Open();
            meter.GetPeakValue(out var peak);
            return peak;
        }
        catch (Exception)
        {
            // Sortie débranchée ou service audio arrêté : on réessaiera au prochain relevé.
            meter = null;
            return null;
        }
    }

    static IAudioMeterInformation Open()
    {
        var id = MeterId;
        AudioOutput.DefaultDevice().Activate(ref id, ClsctxAll, 0, out var meter);
        return (IAudioMeterInformation)meter;
    }

    [ComImport, Guid("C02216F6-8C67-4B5B-9D00-D008E73E0064"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IAudioMeterInformation
    {
        void GetPeakValue(out float peak);
    }
}
