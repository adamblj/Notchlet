using System.Runtime.InteropServices;

namespace Notchlet.Windows.Media;

/// Une sortie audio active : son identifiant Windows et le nom affiché (« Haut-parleurs… »).
sealed record AudioDevice(string Id, string Name);

/// Volume de la sortie par défaut et choix de la sortie, par Core Audio. Toute erreur
/// (sortie débranchée, service audio arrêté) renvoie une valeur vide : l'île ne plante pas.
static partial class AudioOutput
{
    const int Render = 0, Multimedia = 1, ClsctxAll = 0x17, DeviceStateActive = 1, StgmRead = 0, VtLpwstr = 31;
    static readonly Guid EndpointVolumeId = new("5CDF2C82-841E-4546-9722-0CF74078229A");
    static readonly PropertyKey FriendlyName = new(new Guid("A45C254E-DF1C-4EFD-8020-67D146A850E0"), 14);
    // Le volume se relit à chaque image : on garde la sortie ouverte, mais on la rouvre chaque
    // seconde pour suivre une sortie changée ailleurs (réglages de Windows, casque branché).
    static readonly TimeSpan ReopenAfter = TimeSpan.FromSeconds(1);

    static IAudioEndpointVolume? endpoint;
    static DateTime openedAt;

    /// Levé après un changement de sortie par Notchlet.
    public static event Action? DefaultChanged;

    /// Niveau de 0 à 1 (0 si le son est coupé), ou null si la sortie est inaccessible.
    public static float? GetVolume()
    {
        try
        {
            var volume = Endpoint();
            volume.GetMute(out var muted);
            if (muted) return 0;
            volume.GetMasterVolumeLevelScalar(out var level);
            return level;
        }
        catch (Exception)
        {
            endpoint = null;
            return null;
        }
    }

    /// Règle le niveau ; au-dessus de 0, remet le son s'il était coupé, comme le volet de Windows.
    public static void SetVolume(float level)
    {
        try
        {
            var volume = Endpoint();
            level = Math.Clamp(level, 0, 1);
            volume.SetMasterVolumeLevelScalar(level, 0);
            if (level > 0) volume.SetMute(false, 0);
        }
        catch (Exception)
        {
            endpoint = null;
        }
    }

    /// Sorties actives, dans l'ordre de Windows ; vide si la liste est illisible.
    public static IReadOnlyList<AudioDevice> Devices()
    {
        var devices = new List<AudioDevice>();
        try
        {
            Enumerator().EnumAudioEndpoints(Render, DeviceStateActive, out var collection);
            collection.GetCount(out var count);
            for (uint i = 0; i < count; i++)
            {
                collection.Item(i, out var device);
                device.GetId(out var id);
                devices.Add(new AudioDevice(id, NameOf(device) ?? id));
            }
        }
        catch (Exception)
        {
            // Liste partielle ou vide : le bouton de sortie se cache s'il reste moins de deux sorties.
        }
        return devices;
    }

    public static string? DefaultDeviceId()
    {
        try
        {
            DefaultDevice().GetId(out var id);
            return id;
        }
        catch (Exception)
        {
            return null;
        }
    }

    /// Fait de cette sortie la sortie par défaut de Windows, pour tous les usages.
    /// `IPolicyConfig` n'est pas documenté par Microsoft : faux s'il refuse.
    public static bool SetDefault(string deviceId)
    {
        try
        {
            var policy = (IPolicyConfig)new PolicyConfigClient();
            for (var role = 0; role < 3; role++) policy.SetDefaultEndpoint(deviceId, role);
        }
        catch (Exception)
        {
            return false;
        }
        endpoint = null;
        DefaultChanged?.Invoke();
        return true;
    }

    internal static IMMDevice DefaultDevice()
    {
        Enumerator().GetDefaultAudioEndpoint(Render, Multimedia, out var device);
        return device;
    }

    static IMMDeviceEnumerator Enumerator() => (IMMDeviceEnumerator)new MMDeviceEnumerator();

    static IAudioEndpointVolume Endpoint()
    {
        if (endpoint is null || DateTime.Now - openedAt > ReopenAfter)
        {
            var id = EndpointVolumeId;
            DefaultDevice().Activate(ref id, ClsctxAll, 0, out var volume);
            endpoint = (IAudioEndpointVolume)volume;
            openedAt = DateTime.Now;
        }
        return endpoint;
    }

    static string? NameOf(IMMDevice device)
    {
        device.OpenPropertyStore(StgmRead, out var store);
        var key = FriendlyName;
        store.GetValue(ref key, out var value);
        try
        {
            return value.Type == VtLpwstr ? Marshal.PtrToStringUni(value.Pointer) : null;
        }
        finally
        {
            PropVariantClear(ref value);
        }
    }

    [LibraryImport("ole32.dll")]
    private static partial int PropVariantClear(ref PropVariant value);

    [StructLayout(LayoutKind.Sequential)]
    internal readonly record struct PropertyKey(Guid FormatId, uint PropertyId);

    // Seuls le type et le pointeur servent ; la taille couvre la structure complète en 64 bits.
    [StructLayout(LayoutKind.Explicit, Size = 24)]
    internal struct PropVariant
    {
        [FieldOffset(0)] public ushort Type;
        [FieldOffset(8)] public nint Pointer;
    }

    [ComImport, Guid("BCDE0395-E52F-467C-8E3D-C4579291692E")]
    class MMDeviceEnumerator;

    [ComImport, Guid("870AF99C-171D-4F9E-AF0D-E63DF40C2BC9")]
    class PolicyConfigClient;

    // Seules les méthodes utiles sont déclarées, dans l'ordre de la table de l'interface ;
    // les autres gardent leur place sous un nom de remplissage.
    [ComImport, Guid("A95664D2-9614-4F35-A746-DE8DB63617E6"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    internal interface IMMDeviceEnumerator
    {
        void EnumAudioEndpoints(int dataFlow, int stateMask, out IMMDeviceCollection devices);
        void GetDefaultAudioEndpoint(int dataFlow, int role, out IMMDevice device);
    }

    [ComImport, Guid("0BD7A1BE-7A1A-44DB-8397-CC5392387B5E"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    internal interface IMMDeviceCollection
    {
        void GetCount(out uint count);
        void Item(uint index, out IMMDevice device);
    }

    [ComImport, Guid("D666063F-1587-4E43-81F1-B948E807363F"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    internal interface IMMDevice
    {
        void Activate(ref Guid iid, int clsCtx, nint activationParams, [MarshalAs(UnmanagedType.IUnknown)] out object iface);
        void OpenPropertyStore(int access, out IPropertyStore store);
        void GetId([MarshalAs(UnmanagedType.LPWStr)] out string id);
    }

    [ComImport, Guid("886D8EEB-8CF2-4446-8D02-CDBA1DBDCF99"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    internal interface IPropertyStore
    {
        void GetCount(out uint count);
        void GetAt(uint index, out PropertyKey key);
        void GetValue(ref PropertyKey key, out PropVariant value);
    }

    [ComImport, Guid("5CDF2C82-841E-4546-9722-0CF74078229A"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IAudioEndpointVolume
    {
        void RegisterControlChangeNotify(nint notify);
        void UnregisterControlChangeNotify(nint notify);
        void GetChannelCount(out uint count);
        void SetMasterVolumeLevel(float levelDb, nint context);
        void SetMasterVolumeLevelScalar(float level, nint context);
        void GetMasterVolumeLevel(out float levelDb);
        void GetMasterVolumeLevelScalar(out float level);
        void SetChannelVolumeLevel(uint channel, float levelDb, nint context);
        void SetChannelVolumeLevelScalar(uint channel, float level, nint context);
        void GetChannelVolumeLevel(uint channel, out float levelDb);
        void GetChannelVolumeLevelScalar(uint channel, out float level);
        void SetMute([MarshalAs(UnmanagedType.Bool)] bool mute, nint context);
        void GetMute([MarshalAs(UnmanagedType.Bool)] out bool mute);
    }

    // Interface non documentée de Windows 7 et suivants, utilisée par le panneau Son lui-même.
    [ComImport, Guid("F8679F50-850A-41CF-9C72-430F290290C8"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    interface IPolicyConfig
    {
        void GetMixFormat();
        void GetDeviceFormat();
        void ResetDeviceFormat();
        void SetDeviceFormat();
        void GetProcessingPeriod();
        void SetProcessingPeriod();
        void GetShareMode();
        void SetShareMode();
        void GetPropertyValue();
        void SetPropertyValue();
        void SetDefaultEndpoint([MarshalAs(UnmanagedType.LPWStr)] string deviceId, int role);
    }
}
