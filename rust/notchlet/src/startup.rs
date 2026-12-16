//! Lancement à l'ouverture de session, par la clé `Run` de l'utilisateur (pas besoin d'être administrateur).

use windows::Win32::System::Registry::{HKEY_CURRENT_USER, REG_SZ, RegDeleteKeyValueW, RegSetKeyValueW};
use windows::core::{HSTRING, w};

const RUN_KEY: windows::core::PCWSTR = w!(r"Software\Microsoft\Windows\CurrentVersion\Run");
const VALUE_NAME: windows::core::PCWSTR = w!("Notchlet");

/// À rappeler au démarrage : si l'app a été déplacée, le chemin enregistré est mis à jour.
pub fn set_enabled(enabled: bool) -> windows::core::Result<()> {
    if !enabled {
        let _ = unsafe { RegDeleteKeyValueW(HKEY_CURRENT_USER, RUN_KEY, VALUE_NAME) };
        return Ok(());
    }
    let path = std::env::current_exe().map_err(|e| windows::core::Error::new(windows::core::HRESULT(-1), e.to_string()))?;
    let value = HSTRING::from(format!("\"{}\"", path.display()));
    // Le zéro final fait partie de la valeur.
    let bytes = (value.len() + 1) * 2;
    unsafe {
        RegSetKeyValueW(HKEY_CURRENT_USER, RUN_KEY, VALUE_NAME, REG_SZ.0, Some(value.as_ptr().cast()), bytes as u32)
    }
    .ok()
}
