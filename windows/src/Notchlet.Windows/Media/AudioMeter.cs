using System.Runtime.InteropServices;

namespace Notchlet.Windows.Media;

/// Niveau du son joué par le PC, lu sur la sortie audio par défaut (Core Audio).
/// Aucun son n'est capturé ni enregistré : Windows donne seulement la crête du signal.
sealed class AudioMeter
{
    const int Render = 0, Multimedia = 1, ClsctxAll = 0x17;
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
        var enumerator = (IMMDeviceEnumerator)new MMDeviceEnumerator();
        enumerator.GetDefaultAudioEndpoint(Render, Multimedia, out var device);
        var id = MeterId;
        device.Activate(ref id, ClsctxAll, 0, out var meter);
        return (IAudioMeterInformation)meter;
    }

    [ComImport, Guid("BCDE0395-E52F-467C-8E3D-C4579291692E")]
    class MMDeviceEnumerator;

    // Seules les méthodes utiles sont déclarées, dans l'ordre de la table de l'interface.
    [ComImport, Guid("A95664D2-9614-4F35-A746-DE8DB63617E6"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IMMDeviceEnumerator
    {
        void EnumAudioEndpoints(int dataFlow, int stateMask, out nint devices);
        void GetDefaultAudioEndpoint(int dataFlow, int role, out IMMDevice device);
    }

    [ComImport, Guid("D666063F-1587-4E43-81F1-B948E807363F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IMMDevice
    {
        void Activate(ref Guid iid, int clsCtx, nint activationParams, [MarshalAs(UnmanagedType.IUnknown)] out object iface);
    }

    [ComImport, Guid("C02216F6-8C67-4B5B-9D00-D008E73E0064"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IAudioMeterInformation
    {
        void GetPeakValue(out float peak);
    }
}
