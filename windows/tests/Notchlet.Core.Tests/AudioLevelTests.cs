using Notchlet.Core;

namespace Notchlet.Core.Tests;

public class AudioLevelTests
{
    [Fact]
    public void Normalized_MapsMinus50To0dBOnto0To1()
    {
        Assert.Equal(0, AudioLevel.Normalized(0));
        Assert.Equal(1, AudioLevel.Normalized(1));
        Assert.Equal(0.6, AudioLevel.Normalized(0.1), 3);      // −20 dB
        Assert.Equal(0, AudioLevel.Normalized(0.001));         // −60 dB : silence
    }

    [Fact]
    public void Push_ScrollsLeftAndAddsOnTheRight()
    {
        var levels = new[] { 0.1, 0.2, 0.3, 0.4 };
        AudioLevel.Push(levels, 0.9);
        Assert.Equal(new[] { 0.2, 0.3, 0.4, 0.9 }, levels);
    }
}
