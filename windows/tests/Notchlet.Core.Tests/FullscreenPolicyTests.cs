using Notchlet.Core;

namespace Notchlet.Core.Tests;

public class FullscreenPolicyTests
{
    [Theory]
    [InlineData(UserNotificationState.Busy)]
    [InlineData(UserNotificationState.RunningD3DFullScreen)]
    [InlineData(UserNotificationState.PresentationMode)]
    public void FullscreenStates_HideTheIsland(UserNotificationState state) =>
        Assert.True(FullscreenPolicy.ShouldHideIsland(state));

    [Theory]
    [InlineData(UserNotificationState.AcceptsNotifications)]
    [InlineData(UserNotificationState.QuietTime)]
    [InlineData(UserNotificationState.NotPresent)]
    [InlineData(UserNotificationState.App)]
    public void OtherStates_KeepTheIsland(UserNotificationState state) =>
        Assert.False(FullscreenPolicy.ShouldHideIsland(state));

    [Fact]
    public void Values_MatchWindowsQunsConstants()
    {
        Assert.Equal(2, (int)UserNotificationState.Busy);
        Assert.Equal(3, (int)UserNotificationState.RunningD3DFullScreen);
        Assert.Equal(4, (int)UserNotificationState.PresentationMode);
    }
}
