namespace Notchlet.Core;

/// Valeurs de `SHQueryUserNotificationState` (constantes QUNS_* de Windows).
public enum UserNotificationState
{
    NotPresent = 1,
    Busy = 2,
    RunningD3DFullScreen = 3,
    PresentationMode = 4,
    AcceptsNotifications = 5,
    QuietTime = 6,
    App = 7,
}

/// L'île se cache quand une app est en plein écran (vidéo, jeu, présentation).
public static class FullscreenPolicy
{
    public static bool ShouldHideIsland(UserNotificationState state) =>
        state is UserNotificationState.Busy
            or UserNotificationState.RunningD3DFullScreen
            or UserNotificationState.PresentationMode;
}
