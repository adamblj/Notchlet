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
}
