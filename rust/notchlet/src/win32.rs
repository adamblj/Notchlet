//! Appels système de Windows dont l'île a besoin.

use slint::winit_030::WinitWindowAccessor;
use slint::winit_030::winit::raw_window_handle::{HasWindowHandle, RawWindowHandle};
use windows::Win32::Foundation::{ERROR_ALREADY_EXISTS, GetLastError, HANDLE, HWND, POINT};
use windows::Win32::System::SystemInformation::GetLocalTime;
use windows::Win32::System::Threading::CreateMutexW;
use windows::Win32::UI::Shell::SHQueryUserNotificationState;
use windows::Win32::UI::WindowsAndMessaging::{
    GWL_EXSTYLE, GetCursorPos, GetWindowLongPtrW, SPI_GETCLIENTAREAANIMATION, SYSTEM_PARAMETERS_INFO_UPDATE_FLAGS,
    SetWindowLongPtrW, SystemParametersInfoW, WS_EX_APPWINDOW, WS_EX_LAYERED, WS_EX_NOACTIVATE, WS_EX_TOOLWINDOW,
    WS_EX_TRANSPARENT,
};
use windows::core::w;

use notchlet_core::fullscreen::UserNotificationState;

/// Garde ouvert le verrou « une seule île à la fois », même nom que la version C# : les deux ne
/// tournent jamais ensemble. `None` si une autre instance tourne déjà.
pub fn single_instance() -> Option<HANDLE> {
    let handle = unsafe { CreateMutexW(None, true, w!("Notchlet.Windows.SingleInstance")) }.ok()?;
    (unsafe { GetLastError() } != ERROR_ALREADY_EXISTS).then_some(handle)
}

/// Fenêtre Windows derrière la fenêtre Slint, une fois qu'elle existe (boucle d'événements lancée).
pub fn hwnd(window: &slint::Window) -> Option<HWND> {
    window
        .with_winit_window(|w| match w.window_handle().ok()?.as_raw() {
            RawWindowHandle::Win32(handle) => Some(HWND(handle.hwnd.get() as _)),
            _ => None,
        })
        .flatten()
}

/// Absente d'Alt+Tab et de la barre des tâches, ne prend pas le focus au clic ; `click_through` :
/// tous les clics traversent la fenêtre vers celles du dessous. winit réécrit ces styles quand la
/// fenêtre est montrée : à rappeler après chaque `show`.
pub fn set_island_styles(hwnd: HWND, click_through: bool) {
    unsafe {
        let mut style = GetWindowLongPtrW(hwnd, GWL_EXSTYLE) as u32;
        style |= (WS_EX_TOOLWINDOW | WS_EX_NOACTIVATE).0;
        style &= !WS_EX_APPWINDOW.0;
        let through = (WS_EX_TRANSPARENT | WS_EX_LAYERED).0;
        if click_through { style |= through } else { style &= !through }
        SetWindowLongPtrW(hwnd, GWL_EXSTYLE, style as isize);
    }
}

/// Position du curseur en pixels physiques de l'écran.
pub fn cursor_position() -> Option<(i32, i32)> {
    let mut point = POINT::default();
    unsafe { GetCursorPos(&mut point) }.ok()?;
    Some((point.x, point.y))
}

pub fn notification_state() -> Option<UserNotificationState> {
    use UserNotificationState::*;
    let state = unsafe { SHQueryUserNotificationState() }.ok()?;
    [NotPresent, Busy, RunningD3DFullScreen, PresentationMode, AcceptsNotifications, QuietTime, App]
        .into_iter()
        .find(|s| *s as i32 == state.0)
}

/// Faux quand l'utilisateur a coupé les animations de Windows (Accessibilité > Effets visuels).
pub fn animations_enabled() -> bool {
    let mut enabled = true.into();
    let ok = unsafe {
        SystemParametersInfoW(
            SPI_GETCLIENTAREAANIMATION,
            0,
            Some(&mut enabled as *mut _ as *mut _),
            SYSTEM_PARAMETERS_INFO_UPDATE_FLAGS(0),
        )
    };
    ok.is_err() || windows::core::BOOL::as_bool(enabled)
}

const DAYS: [&str; 7] = ["Dimanche", "Lundi", "Mardi", "Mercredi", "Jeudi", "Vendredi", "Samedi"];
const MONTHS: [&str; 12] =
    ["janvier", "février", "mars", "avril", "mai", "juin", "juillet", "août", "septembre", "octobre", "novembre", "décembre"];

/// L'heure (« 09:41 ») et la date en français (« Mardi 16 décembre »).
pub fn local_time_and_date() -> (String, String) {
    let now = unsafe { GetLocalTime() };
    let time = format!("{:02}:{:02}", now.wHour, now.wMinute);
    let date = format!("{} {} {}", DAYS[now.wDayOfWeek as usize % 7], now.wDay, MONTHS[(now.wMonth as usize + 11) % 12]);
    (time, date)
}
