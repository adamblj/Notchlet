using Notchlet.Core;

namespace Notchlet.Core.Tests;

public class AudioOutputLabelTests
{
    [Theory]
    [InlineData("Casque (Realtek(R) Audio)", "Casque", "Realtek(R) Audio")]
    [InlineData("LG TV SSCR2 (NVIDIA High Definition Audio)", "LG TV SSCR2", "NVIDIA High Definition Audio")]
    [InlineData("AirPods Pro de Adam", "AirPods Pro de Adam", null)]
    [InlineData("Haut-parleur", "Haut-parleur", null)]
    public void Split_SeparatesTheNameFromTheSoundCard(string name, string title, string? detail) =>
        Assert.Equal((title, detail), AudioOutputLabel.Split(name));
}
