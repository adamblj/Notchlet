/// Valeurs de `SHQueryUserNotificationState` (constantes QUNS_* de Windows).
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
#[repr(i32)]
pub enum UserNotificationState {
    NotPresent = 1,
    Busy = 2,
    RunningD3DFullScreen = 3,
    PresentationMode = 4,
    AcceptsNotifications = 5,
    QuietTime = 6,
    App = 7,
}

/// L'île se cache quand une app est en plein écran (vidéo, jeu, présentation).
pub fn should_hide_island(state: UserNotificationState) -> bool {
    use UserNotificationState::*;
    matches!(state, Busy | RunningD3DFullScreen | PresentationMode)
}

#[cfg(test)]
mod tests {
    use super::UserNotificationState::*;
    use super::*;

    #[test]
    fn fullscreen_states_hide_the_island() {
        for state in [Busy, RunningD3DFullScreen, PresentationMode] {
            assert!(should_hide_island(state), "{state:?}");
        }
    }

    #[test]
    fn other_states_keep_the_island() {
        for state in [AcceptsNotifications, QuietTime, NotPresent, App] {
            assert!(!should_hide_island(state), "{state:?}");
        }
    }

    #[test]
    fn values_match_windows_quns_constants() {
        assert_eq!(Busy as i32, 2);
        assert_eq!(RunningD3DFullScreen as i32, 3);
        assert_eq!(PresentationMode as i32, 4);
    }
}
