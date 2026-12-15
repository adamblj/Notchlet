using Notchlet.Core;

namespace Notchlet.Core.Tests;

public class AudioOutputIconTests
{
    [Theory]
    [InlineData("AirPods Pro de Adam", true)]
    [InlineData("Casque (Realtek(R) Audio)", true)]
    [InlineData("Headset Earphone (Jabra)", true)]
    [InlineData("Haut-parleurs (Realtek(R) Audio)", false)]
    [InlineData("LG ULTRAGEAR (NVIDIA High Definition Audio)", false)]
    [InlineData(null, false)]
    [InlineData("", false)]
    public void IsHeadphones_FromTheDeviceName(string? name, bool expected) =>
        Assert.Equal(expected, AudioOutputIcon.IsHeadphones(name));

    // Type donné par Windows (EndpointFormFactor) : 3 casque, 5 casque-micro, 1 haut-parleurs, 9 écran.
    [Theory]
    [InlineData(3, "WH-1000XM4", true)]
    [InlineData(5, "Jabra Evolve 65", true)]
    [InlineData(1, "Haut-parleur", false)]
    [InlineData(9, "LG TV SSCR2", false)]
    [InlineData(null, "AirPods Pro de Adam", true)]
    public void IsHeadphones_FromTheDeviceType(int? formFactor, string name, bool expected) =>
        Assert.Equal(expected, AudioOutputIcon.IsHeadphones(name, formFactor));
}
