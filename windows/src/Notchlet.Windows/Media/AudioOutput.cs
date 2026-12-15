using System.Runtime.InteropServices;
using System.Windows.Threading;
using Notchlet.Core;

namespace Notchlet.Windows.Media;

/// Une sortie audio active : son identifiant Windows, le nom affiché (« Haut-parleurs… ») et s'il s'agit d'un casque.
sealed record AudioDevice(string Id, string Name, bool IsHeadphones);

/// Volume de la sortie par défaut et choix de la sortie, par Core Audio. Toute erreur
/// (sortie débranchée, service audio arrêté) renvoie une valeur vide : l'île ne plante pas.
static partial class AudioOutput
{
    const int Render = 0, Multimedia = 1, ClsctxAll = 0x17, DeviceStateActive = 1, StgmRead = 0, VtLpwstr = 31, VtUi4 = 19;
    static readonly Guid EndpointVolumeId = new("5CDF2C82-841E-4546-9722-0CF74078229A");
    static readonly PropertyKey FriendlyName = new(new Guid("A45C254E-DF1C-4EFD-8020-67D146A850E0"), 14);
    static readonly PropertyKey FormFactor = new(new Guid("1DA5D803-D492-4EDD-8C23-E0C0FFEE7F0E"), 0);
    // Le volume se relit à chaque image : on garde la sortie ouverte, mais on la rouvre chaque
    // seconde pour suivre une sortie changée ailleurs (réglages de Windows, casque branché).
    static readonly TimeSpan ReopenAfter = TimeSpan.FromSeconds(1);

    static IAudioEndpointVolume? endpoint;
    static DateTime openedAt;

    // Gardés en vie tant que l'app tourne : Windows rappelle `watcher` à chaque changement de sortie.
    static IMMDeviceEnumerator? watchedEnumerator;
    static DeviceWatcher? watcher;

    /// Levé sur le fil de l'interface quand une sortie est branchée, débranchée ou choisie
    /// (dans Notchlet ou ailleurs dans Windows).
    public static event Action? DefaultChanged;

    /// Abonne l'app aux changements de sortie de Windows ; sans effet si Windows refuse.
    public static void StartWatching(Dispatcher dispatcher)
    {
        try
        {
            watchedEnumerator = Enumerator();
            watcher = new DeviceWatcher(dispatcher);
            if (watchedEnumerator.RegisterEndpointNotificationCallback(watcher) != 0) watcher = null;
        }
        catch (Exception)
        {
            watcher = null;
        }
    }

    static void RaiseChanged()
    {
        endpoint = null;
        DefaultChanged?.Invoke();
    }

    /// Fait du casque qui vient d'arriver la sortie de Windows. Rien pour un micro, un écran ou des
    /// haut-parleurs (Devices() ne liste que les sorties actives), ni s'il l'est déjà.
    static void SwitchToHeadphones(string deviceId)
    {
        if (Devices().FirstOrDefault(d => d.Id == deviceId) is { IsHeadphones: true } && DefaultDeviceId() != deviceId)
            SetDefault(deviceId);
    }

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
                var (name, formFactor) = Describe(device);
                name ??= id;
                devices.Add(new AudioDevice(id, name, AudioOutputIcon.IsHeadphones(name, formFactor)));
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
        RaiseChanged();
        return true;
    }

    /// Rappelé par Windows sur un fil à lui : on regroupe les rappels (un par rôle, plusieurs par
    /// branchement) en un seul rafraîchissement sur le fil de l'interface.
    sealed class DeviceWatcher(Dispatcher dispatcher) : IMMNotificationClient
    {
        int pending;

        void Notify()
        {
            if (Interlocked.Exchange(ref pending, 1) == 1) return;
            dispatcher.BeginInvoke(() =>
            {
                pending = 0;
                RaiseChanged();
            });
        }

        // Une sortie qui arrive (casque branché, AirPods connectés) : si c'est un casque, le son y
        // bascule, comme sur Mac et iPhone.
        public void OnDeviceStateChanged(string deviceId, int newState)
        {
            if (newState == DeviceStateActive) Arrived(deviceId);
            Notify();
        }

        public void OnDeviceAdded(string deviceId)
        {
            Arrived(deviceId);
            Notify();
        }

        void Arrived(string deviceId) => dispatcher.BeginInvoke(() => SwitchToHeadphones(deviceId));

        public void OnDeviceRemoved(string deviceId) => Notify();
        public void OnDefaultDeviceChanged(int dataFlow, int role, string? deviceId) { if (dataFlow == Render) Notify(); }
        // Change souvent (formats, volume…) sans changer de sortie : ignoré.
        public void OnPropertyValueChanged(string deviceId, PropertyKey key) { }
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

    /// Nom affiché et type (casque, haut-parleurs…) de la sortie ; null pour ce qui est illisible.
    static (string? Name, int? FormFactor) Describe(IMMDevice device)
    {
        device.OpenPropertyStore(StgmRead, out var store);
        var name = Read(store, FriendlyName, v => v.Type == VtLpwstr ? Marshal.PtrToStringUni(v.Pointer) : null);
        var formFactor = Read(store, FormFactor, v => v.Type == VtUi4 ? (int?)v.Number : null);
        return (name, formFactor);
    }

    static T Read<T>(IPropertyStore store, PropertyKey key, Func<PropVariant, T> convert)
    {
        store.GetValue(ref key, out var value);
        try
        {
            return convert(value);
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

    // Seuls le type et la valeur (texte ou nombre) servent ; la taille couvre la structure complète en 64 bits.
    [StructLayout(LayoutKind.Explicit, Size = 24)]
    internal struct PropVariant
    {
        [FieldOffset(0)] public ushort Type;
        [FieldOffset(8)] public nint Pointer;
        [FieldOffset(8)] public uint Number;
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
        void GetDevice([MarshalAs(UnmanagedType.LPWStr)] string id, out IMMDevice device);
        [PreserveSig] int RegisterEndpointNotificationCallback(IMMNotificationClient client);
    }

    [ComImport, Guid("7991EEC9-7E89-4D85-8390-6C703CEC60C0"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    internal interface IMMNotificationClient
    {
        void OnDeviceStateChanged([MarshalAs(UnmanagedType.LPWStr)] string deviceId, int newState);
        void OnDeviceAdded([MarshalAs(UnmanagedType.LPWStr)] string deviceId);
        void OnDeviceRemoved([MarshalAs(UnmanagedType.LPWStr)] string deviceId);
        void OnDefaultDeviceChanged(int dataFlow, int role, [MarshalAs(UnmanagedType.LPWStr)] string? deviceId);
        void OnPropertyValueChanged([MarshalAs(UnmanagedType.LPWStr)] string deviceId, PropertyKey key);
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
