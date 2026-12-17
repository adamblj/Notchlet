using Notchlet.Core;

namespace Notchlet.Core.Tests;

public sealed class AppSettingsTests : IDisposable
{
    readonly string dir = Path.Combine(Path.GetTempPath(), "notchlet-tests-" + Guid.NewGuid());
    string FilePath => Path.Combine(dir, "settings.json");

    public void Dispose()
    {
        if (Directory.Exists(dir)) Directory.Delete(dir, recursive: true);
    }

    [Fact]
    public void Defaults_MatchTheSpec()
    {
        var s = new AppSettings();
        Assert.Equal(0.2, s.HoverDelaySeconds);
        Assert.Equal(IslandModel.OpenWidth, s.IslandWidth);
        Assert.Equal(IslandModel.OpenHeight, s.IslandHeight);
        Assert.True(s.TimerSoundEnabled);
        Assert.True(s.TimerHaloEnabled);
        Assert.True(s.QuickPeekEnabled);
        Assert.Equal(2, s.QuickPeekSeconds);
        Assert.True(s.ChargeAlertEnabled);
        Assert.True(s.LowBatteryAlertEnabled);
        Assert.Equal(20, s.LowBatteryThreshold);
        Assert.False(s.LaunchAtLogin);
    }

    [Fact]
    public void Load_MissingFile_ReturnsDefaults() =>
        Assert.Equal(new AppSettings(), new SettingsStore(FilePath).Load());

    [Fact]
    public void Load_CorruptFile_ReturnsDefaults()
    {
        Directory.CreateDirectory(dir);
        File.WriteAllText(FilePath, "{pas du json");
        Assert.Equal(new AppSettings(), new SettingsStore(FilePath).Load());
    }

    [Fact]
    public void Load_EmptyFile_ReturnsDefaults()
    {
        Directory.CreateDirectory(dir);
        File.WriteAllText(FilePath, "");
        Assert.Equal(new AppSettings(), new SettingsStore(FilePath).Load());
    }

    [Fact]
    public void SaveThenLoad_RoundTrips()
    {
        var store = new SettingsStore(FilePath);
        var changed = new AppSettings { HoverDelaySeconds = 0.5, LaunchAtLogin = true };
        store.Save(changed);
        Assert.Equal(changed, store.Load());
    }

    [Fact]
    public void Load_PartialFile_KeepsDefaultsForMissingKeys()
    {
        Directory.CreateDirectory(dir);
        File.WriteAllText(FilePath, """{"LowBatteryThreshold":10}""");
        var s = new SettingsStore(FilePath).Load();
        Assert.Equal(10, s.LowBatteryThreshold);
        Assert.Equal(0.2, s.HoverDelaySeconds);
    }

    [Fact]
    public void MusicColorStyle_DefaultsToGradient() =>
        Assert.Equal(MusicColorStyle.Gradient, new AppSettings().MusicColorStyle);

    [Fact]
    public void MusicColorStyle_IsSavedAsReadableName()
    {
        var store = new SettingsStore(FilePath);
        store.Save(new AppSettings { MusicColorStyle = MusicColorStyle.Colored });
        Assert.Contains("\"Colored\"", File.ReadAllText(FilePath));
        Assert.Equal(MusicColorStyle.Colored, store.Load().MusicColorStyle);
    }

    [Fact]
    public void Save_RaisesSaved()
    {
        var store = new SettingsStore(FilePath);
        AppSettings? received = null;
        store.Saved += s => received = s;
        var changed = new AppSettings { QuickPeekEnabled = false };
        store.Save(changed);
        Assert.Equal(changed, received);
    }
}
