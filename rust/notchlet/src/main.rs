// Pas de console derrière l'île en version publiée.
#![cfg_attr(not(debug_assertions), windows_subsystem = "windows")]

slint::include_modules!();

fn main() -> Result<(), slint::PlatformError> {
    IslandWindow::new()?.run()
}
