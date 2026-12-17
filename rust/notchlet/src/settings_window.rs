//! Fenêtre des réglages : chaque changement est enregistré tout de suite.

use std::cell::RefCell;
use std::rc::Rc;

use notchlet_core::settings::{AppSettings, SettingsStore};
use slint::{ComponentHandle, PhysicalPosition};
use windows::Win32::UI::WindowsAndMessaging::{GetSystemMetrics, SM_CXSCREEN, SM_CYSCREEN, SetForegroundWindow};

use crate::{SettingsWindow, battery, startup, win32};

thread_local! {
    // Gardée une fois créée : la fermer ne fait que la cacher.
    static WINDOW: RefCell<Option<SettingsWindow>> = const { RefCell::new(None) };
}

pub fn open(settings: &Rc<RefCell<AppSettings>>, store: &Rc<SettingsStore>) {
    WINDOW.with_borrow_mut(|slot| {
        if slot.is_none() {
            let Ok(window) = SettingsWindow::new() else { return };
            let (settings, store) = (settings.clone(), store.clone());
            let weak = window.as_weak();
            window.on_changed(move || {
                if let Some(window) = weak.upgrade() {
                    on_changed(&window, &settings, &store);
                }
            });
            *slot = Some(window);
        }
        let Some(window) = slot else { return };
        load(window, &settings.borrow());
        let _ = window.show();
        center(window);
        if let Some(hwnd) = win32::hwnd(window.window()) {
            let _ = unsafe { SetForegroundWindow(hwnd) };
        }
    });
}

fn load(window: &SettingsWindow, s: &AppSettings) {
    window.set_hover_delay(s.hover_delay_seconds as f32);
    window.set_launch_at_login(s.launch_at_login);
    window.set_quick_peek(s.quick_peek_enabled);
    window.set_quick_peek_seconds(s.quick_peek_seconds as f32);
    window.set_charge_alert(s.charge_alert_enabled);
    window.set_low_battery_alert(s.low_battery_alert_enabled);
    window.set_threshold(f32::from(s.low_battery_threshold));
    window.set_alert_seconds(s.battery_alert_seconds as f32);
    refresh_labels(window, s);
}

fn on_changed(window: &SettingsWindow, settings: &Rc<RefCell<AppSettings>>, store: &SettingsStore) {
    // Les curseurs se calent sur leurs crans, même en glissant à la souris.
    let snap = |value: f32, step: f64| (f64::from(value) / step).round() * step;
    let new = AppSettings {
        hover_delay_seconds: snap(window.get_hover_delay(), 0.1),
        launch_at_login: window.get_launch_at_login(),
        quick_peek_enabled: window.get_quick_peek(),
        quick_peek_seconds: snap(window.get_quick_peek_seconds(), 0.5),
        charge_alert_enabled: window.get_charge_alert(),
        low_battery_alert_enabled: window.get_low_battery_alert(),
        low_battery_threshold: snap(window.get_threshold(), 5.0) as u8,
        battery_alert_seconds: snap(window.get_alert_seconds(), 0.5),
    };
    if new == *settings.borrow() {
        return;
    }
    if new.launch_at_login != settings.borrow().launch_at_login {
        let _ = startup::set_enabled(new.launch_at_login);
    }
    let _ = store.save(&new);
    load(window, &new);
    *settings.borrow_mut() = new;
    // Le seuil de batterie faible change la couleur de la pile.
    battery::update();
}

fn refresh_labels(window: &SettingsWindow, s: &AppSettings) {
    window.set_hover_delay_text(seconds(s.hover_delay_seconds).into());
    window.set_quick_peek_text(seconds(s.quick_peek_seconds).into());
    window.set_threshold_text(format!("{} %", s.low_battery_threshold).into());
    window.set_alert_text(seconds(s.battery_alert_seconds).into());
}

/// « 0,2 s », « 3 s » : une décimale au plus, virgule française.
fn seconds(value: f64) -> String {
    let text = format!("{value:.1}");
    let text = text.strip_suffix(".0").unwrap_or(&text);
    format!("{} s", text.replace('.', ","))
}

/// Au centre de l'écran principal, comme la version C#.
fn center(window: &SettingsWindow) {
    let size = window.window().size();
    let (w, h) = unsafe { (GetSystemMetrics(SM_CXSCREEN), GetSystemMetrics(SM_CYSCREEN)) };
    let x = (w - size.width as i32) / 2;
    let y = (h - size.height as i32) / 2;
    window.window().set_position(PhysicalPosition::new(x.max(0), y.max(0)));
}

#[cfg(test)]
mod tests {
    use super::seconds;

    #[test]
    fn seconds_use_a_french_comma_and_drop_zero_decimals() {
        assert_eq!(seconds(0.2), "0,2 s");
        assert_eq!(seconds(3.0), "3 s");
        assert_eq!(seconds(2.5), "2,5 s");
    }
}
