// Pas de console derrière l'île en version publiée.
#![cfg_attr(not(debug_assertions), windows_subsystem = "windows")]

mod audio_meter;
mod audio_output;
mod automation;
mod battery;
mod island_window;
mod media;
mod player;
mod settings_window;
mod startup;
mod win32;

use std::cell::RefCell;
use std::rc::Rc;
use std::sync::atomic::{AtomicBool, Ordering};

use notchlet_core::settings::SettingsStore;
use slint::ComponentHandle;
use slint::winit_030::winit::platform::windows::WindowAttributesExtWindows;

slint::include_modules!();

// Vrai juste avant de créer l'île : seule sa fenêtre est cachée de la barre des tâches et ne prend
// pas le focus. Les réglages, eux, sont une fenêtre normale.
static CREATING_ISLAND: AtomicBool = AtomicBool::new(false);

fn main() -> Result<(), Box<dyn std::error::Error>> {
    // Une seule île à la fois, même si on relance l'app.
    let Some(_instance) = win32::single_instance() else { return Ok(()) };

    // Absente de la barre des tâches, et ne prend pas le focus en apparaissant.
    slint::BackendSelector::new()
        .backend_name("winit".into())
        .with_winit_window_attributes_hook(|attributes| {
            if CREATING_ISLAND.swap(false, Ordering::Relaxed) {
                attributes.with_skip_taskbar(true).with_active(false)
            } else {
                attributes
            }
        })
        .select()?;

    let store = Rc::new(SettingsStore::new(SettingsStore::default_path().unwrap_or_else(|| "settings.json".into())));
    let settings = Rc::new(RefCell::new(store.load()));
    // L'app a pu être déplacée depuis l'activation : on remet le bon chemin.
    if settings.borrow().launch_at_login {
        let _ = startup::set_enabled(true);
    }

    CREATING_ISLAND.store(true, Ordering::Relaxed);
    let window = IslandWindow::new()?;
    // COM sur le fil de l'interface : niveau du son pour l'égaliseur.
    let _ = unsafe { windows::Win32::System::Com::CoInitializeEx(None, windows::Win32::System::Com::COINIT_APARTMENTTHREADED) };
    let island = island_window::Island::start(&window, settings.clone());
    battery::start(&window, &island, settings.clone());
    player::Player::start(&window, island, settings.clone());
    automation::warm_up();

    let tray = Tray::new()?;
    tray.on_quit(|| {
        let _ = slint::quit_event_loop();
    });
    tray.on_open_settings(move || settings_window::open(&settings, &store));

    window.show()?;
    tray.show()?;
    // L'icône de notification garde la boucle en vie quand l'île est cachée (plein écran).
    slint::run_event_loop_until_quit()?;
    Ok(())
}
