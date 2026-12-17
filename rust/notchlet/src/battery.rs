//! Batterie : niveau et charge pour l'île ouverte, alertes au branchement du chargeur et quand
//! la batterie devient faible. Sur un PC sans batterie, rien ne s'affiche.

use std::cell::RefCell;
use std::rc::{Rc, Weak};
use std::time::Duration;

use notchlet_core::activity::Activity;
use notchlet_core::battery_alert::{BatteryAlert, BatteryAlertMonitor};
use notchlet_core::settings::AppSettings;
use slint::ComponentHandle;
use windows::Foundation::EventHandler;
use windows::System::Power::PowerManager;
use windows::Win32::Foundation::HANDLE;
use windows::Win32::System::Power::{
    DEVICE_NOTIFY_SUBSCRIBE_PARAMETERS, GetSystemPowerStatus, PowerSettingRegisterNotification, SYSTEM_POWER_STATUS,
};
use windows::Win32::System::SystemServices::{GUID_ACDC_POWER_SOURCE, GUID_BATTERY_PERCENTAGE_REMAINING};
use windows::Win32::UI::WindowsAndMessaging::DEVICE_NOTIFY_CALLBACK;
use windows::Win32::System::Diagnostics::Debug::MessageBeep;
use windows::Win32::UI::WindowsAndMessaging::MB_ICONEXCLAMATION;
use windows::core::IInspectable;

use crate::IslandWindow;
use crate::island_window::Island;

/// Alerte brève dans la pilule : la pile à gauche, le pourcentage en couleur à droite.
struct BatteryAlertActivity {
    id: &'static str,
    duration: Duration,
}

impl Activity for BatteryAlertActivity {
    fn id(&self) -> &str {
        self.id
    }

    fn display_duration(&self) -> Duration {
        self.duration
    }

    // « 100% » est plus large qu'une pochette.
    fn closed_wing(&self) -> f64 {
        50.0
    }
}

struct Battery {
    ui: slint::Weak<IslandWindow>,
    island: Weak<RefCell<Island>>,
    settings: Rc<RefCell<AppSettings>>,
    monitor: BatteryAlertMonitor,
}

thread_local! {
    static BATTERY: RefCell<Option<Battery>> = const { RefCell::new(None) };
}

pub fn start(ui: &IslandWindow, island: &Rc<RefCell<Island>>, settings: Rc<RefCell<AppSettings>>) {
    BATTERY.set(Some(Battery {
        ui: ui.as_weak(),
        island: Rc::downgrade(island),
        settings,
        monitor: BatteryAlertMonitor::default(),
    }));
    // Branchement et niveau : Windows prévient dès le changement, comme IOPSNotificationCreateRunLoopSource
    // sur Mac ; les évènements de PowerManager arrivent, eux, parfois des secondes plus tard.
    for guid in [GUID_ACDC_POWER_SOURCE, GUID_BATTERY_PERCENTAGE_REMAINING] {
        // Gardés toute la vie de l'app.
        let params = Box::leak(Box::new(DEVICE_NOTIFY_SUBSCRIBE_PARAMETERS { Callback: Some(on_power_change), Context: std::ptr::null_mut() }));
        let mut registration = std::ptr::null_mut();
        unsafe {
            let _ = PowerSettingRegisterNotification(&guid, DEVICE_NOTIFY_CALLBACK, HANDLE(std::ptr::from_mut(params).cast()), &mut registration);
        }
    }
    // Début ou fin de la charge (éclair), sans changement de branchement.
    let _ = PowerManager::BatteryStatusChanged(&EventHandler::<IInspectable>::new(|_, _| {
        let _ = slint::invoke_from_event_loop(update);
        Ok(())
    }));
    update();
}

// Appelée par Windows sur un autre fil : on revient sur celui de l'interface.
unsafe extern "system" fn on_power_change(_: *const core::ffi::c_void, _: u32, _: *const core::ffi::c_void) -> u32 {
    let _ = slint::invoke_from_event_loop(update);
    0
}

/// Relit la batterie ; aussi après un changement de réglage (seuil de batterie faible).
pub fn update() {
    BATTERY.with_borrow_mut(|battery| {
        let Some(battery) = battery else { return };
        let Some(ui) = battery.ui.upgrade() else { return };
        let mut status = SYSTEM_POWER_STATUS::default();
        let read = unsafe { GetSystemPowerStatus(&mut status) }.is_ok();
        // 128 : pas de batterie ; 255 : état inconnu.
        let has_battery = read && status.BatteryFlag & 128 == 0 && status.BatteryFlag != 255 && status.BatteryLifePercent <= 100;
        let level = has_battery.then_some(status.BatteryLifePercent);
        let plugged_in = status.ACLineStatus == 1;
        let charging = has_battery && status.BatteryFlag & 8 != 0;
        let settings = battery.settings.borrow().clone();

        ui.set_battery_level(level.map_or(-1, i32::from));
        ui.set_battery_charging(charging);
        ui.set_low_battery_threshold(i32::from(settings.low_battery_threshold));

        // Le moniteur voit chaque relevé, même si l'alerte est désactivée, pour rester à jour.
        let (id, level) = match battery.monitor.update(level, plugged_in, settings.low_battery_threshold) {
            Some(BatteryAlert::Charging(level)) if settings.charge_alert_enabled => ("battery.charging", level),
            Some(BatteryAlert::Low(level)) if settings.low_battery_alert_enabled => {
                unsafe {
                    let _ = MessageBeep(MB_ICONEXCLAMATION);
                }
                ("battery.low", level)
            }
            _ => return,
        };
        // shortcut: une seule alerte affichée à la fois garde son niveau ; deux alertes en file
        // (branché puis débranché sous le seuil en 3 s) montreraient le dernier niveau.
        ui.set_alert_level(i32::from(level));
        ui.set_alert_charging(id == "battery.charging");
        let duration = Duration::from_secs_f64(settings.battery_alert_seconds.max(0.0));
        if let Some(island) = battery.island.upgrade() {
            Island::enqueue(&island, Rc::new(BatteryAlertActivity { id, duration }));
        }
    });
}
