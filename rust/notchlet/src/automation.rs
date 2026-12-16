//! Retrouve les fenêtres des autres apps : adresse du site qui joue dans un navigateur, et retour à
//! l'app qui joue au clic sur l'île. Les fenêtres et leurs titres viennent de Windows directement
//! (instantané) ; l'accessibilité (UI Automation), plus lente, ne sert qu'à l'intérieur d'une
//! fenêtre : barre d'adresse, onglets.

use std::path::Path;
use std::sync::OnceLock;
use std::sync::mpsc::{self, Sender};

use notchlet_core::site_icon::{domain_from_address, is_browser, window_title_matches};
use windows::Win32::Foundation::{CloseHandle, HWND, LPARAM, TRUE};
use windows::Win32::System::Com::{CLSCTX_INPROC_SERVER, COINIT_MULTITHREADED, CoCreateInstance, CoInitializeEx};
use windows::Win32::System::Threading::{
    OpenProcess, PROCESS_NAME_WIN32, PROCESS_QUERY_LIMITED_INFORMATION, QueryFullProcessImageNameW,
};
use windows::Win32::System::Variant::VARIANT;
use windows::Win32::UI::Accessibility::{
    CUIAutomation, IUIAutomation, IUIAutomationSelectionItemPattern, IUIAutomationValuePattern, TreeScope_Descendants,
    UIA_ControlTypePropertyId, UIA_EditControlTypeId, UIA_IsValuePatternAvailablePropertyId, UIA_NamePropertyId,
    UIA_SelectionItemPatternId, UIA_TabItemControlTypeId, UIA_ValuePatternId,
};
use windows::Win32::UI::WindowsAndMessaging::{
    EnumWindows, GetWindowTextW, GetWindowThreadProcessId, IsIconic, IsWindowVisible, SW_RESTORE, SetForegroundWindow,
    ShowWindow,
};
use windows::core::{BOOL, PWSTR, Result};

/// Point d'entrée de l'accessibilité, sur un fil COM « multithread ».
pub fn open() -> Result<IUIAutomation> {
    unsafe {
        let _ = CoInitializeEx(None, COINIT_MULTITHREADED);
        CoCreateInstance(&CUIAutomation, None, CLSCTX_INPROC_SERVER)
    }
}

/// Une fenêtre principale visible, avec un titre.
struct TopWindow {
    hwnd: HWND,
    title: String,
    process: String,
}

/// Fenêtres principales visibles (réduites comprises), de la plus en avant à la plus en arrière.
fn top_windows() -> Vec<TopWindow> {
    unsafe extern "system" fn collect(hwnd: HWND, list: LPARAM) -> BOOL {
        let list = unsafe { &mut *(list.0 as *mut Vec<(HWND, String)>) };
        let mut buffer = [0u16; 512];
        let length = unsafe { GetWindowTextW(hwnd, &mut buffer) };
        if length > 0 && unsafe { IsWindowVisible(hwnd) }.as_bool() {
            list.push((hwnd, String::from_utf16_lossy(&buffer[..length as usize])));
        }
        TRUE
    }
    let mut list: Vec<(HWND, String)> = Vec::new();
    unsafe {
        let _ = EnumWindows(Some(collect), LPARAM(&mut list as *mut _ as isize));
    }
    list.into_iter().map(|(hwnd, title)| TopWindow { hwnd, title, process: process_name(hwnd) }).collect()
}

/// Domaine du site qui joue `media_title`. Windows ne donne pas l'adresse : on la lit dans la
/// barre d'adresse de la fenêtre dont le titre est celui du média (l'onglet affiché).
pub fn find_domain(automation: &IUIAutomation, media_title: &str) -> Option<String> {
    unsafe {
        // Le premier champ de texte modifiable d'une fenêtre de navigateur est sa barre d'adresse.
        let address_bar = automation
            .CreateAndCondition(
                &automation.CreatePropertyCondition(UIA_ControlTypePropertyId, &VARIANT::from(UIA_EditControlTypeId.0)).ok()?,
                &automation.CreatePropertyCondition(UIA_IsValuePatternAvailablePropertyId, &VARIANT::from(true)).ok()?,
            )
            .ok()?;
        for window in top_windows().iter().filter(|w| window_title_matches(&w.title, media_title)) {
            let Ok(element) = automation.ElementFromHandle(window.hwnd) else { continue };
            let Ok(edit) = element.FindFirst(TreeScope_Descendants, &address_bar) else { continue };
            let Ok(value) = edit.GetCurrentPatternAs::<IUIAutomationValuePattern>(UIA_ValuePatternId) else { continue };
            if let Some(domain) = value.CurrentValue().ok().and_then(|v| domain_from_address(&v.to_string())) {
                return Some(domain);
            }
        }
        None
    }
}

/// Met au premier plan l'app qui joue, comme un toucher sur l'île de l'iPhone ouvre l'app. Dans un
/// navigateur, affiche aussi l'onglet qui joue. `app_id` : « Chrome », « Spotify.exe », ou
/// l'identifiant d'une app du Store. Sur un fil gardé prêt : l'accessibilité est lente à démarrer.
pub fn show_source(app_id: String, media_title: String) {
    let _ = requests().send((app_id, media_title));
}

/// Démarre le fil du clic tout de suite, pour que le premier clic soit aussi rapide que les autres.
pub fn warm_up() {
    requests();
}

fn requests() -> &'static Sender<(String, String)> {
    static REQUESTS: OnceLock<Sender<(String, String)>> = OnceLock::new();
    REQUESTS.get_or_init(|| {
        let (sender, receiver) = mpsc::channel::<(String, String)>();
        std::thread::spawn(move || {
            let automation = open().ok();
            // Premier appel à vide : l'accessibilité charge ses bibliothèques maintenant, pas au clic.
            if let Some(automation) = &automation {
                let _ = unsafe { automation.GetRootElement() };
            }
            for (app_id, media_title) in receiver {
                if !show_window(automation.as_ref(), &app_id, &media_title) && app_id.contains('!') {
                    // App du Store : Windows ramène sa fenêtre si elle est déjà ouverte.
                    let _ = std::process::Command::new("explorer.exe").arg(format!("shell:AppsFolder\\{app_id}")).spawn();
                }
            }
        });
        sender
    })
}

fn show_window(automation: Option<&IUIAutomation>, app_id: &str, media_title: &str) -> bool {
    let windows = top_windows();

    // 1. Une fenêtre dont le titre est celui du média : l'onglet qui joue est déjà affiché.
    if let Some(window) = windows.iter().find(|w| window_title_matches(&w.title, media_title)) {
        return bring_to_front(window.hwnd);
    }

    // 2. Navigateur : l'onglet qui joue est caché derrière un autre ; on le sélectionne.
    if let Some(automation) = automation.filter(|_| is_browser(app_id)) {
        for window in windows.iter().filter(|w| is_browser(&w.process)) {
            if select_tab(automation, window.hwnd, media_title).is_some() {
                return bring_to_front(window.hwnd);
            }
        }
    }

    // 3. Sinon, la fenêtre principale de l'app (« Spotify.exe » → processus « Spotify »).
    let name = Path::new(app_id).file_stem().and_then(|s| s.to_str()).unwrap_or(app_id);
    windows.iter().find(|w| w.process.eq_ignore_ascii_case(name)).is_some_and(|w| bring_to_front(w.hwnd))
}

/// Sélectionne l'onglet qui joue dans cette fenêtre. Les noms des onglets et leur sélection
/// arrivent en une seule demande, au lieu d'une par onglet.
fn select_tab(automation: &IUIAutomation, hwnd: HWND, media_title: &str) -> Option<()> {
    unsafe {
        let condition =
            automation.CreatePropertyCondition(UIA_ControlTypePropertyId, &VARIANT::from(UIA_TabItemControlTypeId.0)).ok()?;
        let cache = automation.CreateCacheRequest().ok()?;
        cache.AddProperty(UIA_NamePropertyId).ok()?;
        cache.AddPattern(UIA_SelectionItemPatternId).ok()?;
        let tabs = automation.ElementFromHandle(hwnd).ok()?.FindAllBuildCache(TreeScope_Descendants, &condition, &cache).ok()?;
        let tab = (0..tabs.Length().ok()?)
            .filter_map(|i| tabs.GetElement(i).ok())
            .find(|t| t.CachedName().is_ok_and(|name| window_title_matches(&name.to_string(), media_title)))?;
        if let Ok(select) = tab.GetCachedPatternAs::<IUIAutomationSelectionItemPattern>(UIA_SelectionItemPatternId) {
            let _ = select.Select();
        }
        Some(())
    }
}

/// Nom du processus de la fenêtre, sans « .exe » ; vide si illisible.
fn process_name(hwnd: HWND) -> String {
    let mut pid = 0;
    unsafe { GetWindowThreadProcessId(hwnd, Some(&mut pid)) };
    unsafe {
        let Ok(process) = OpenProcess(PROCESS_QUERY_LIMITED_INFORMATION, false, pid) else { return String::new() };
        let mut buffer = [0u16; 1024];
        let mut length = buffer.len() as u32;
        let read = QueryFullProcessImageNameW(process, PROCESS_NAME_WIN32, PWSTR(buffer.as_mut_ptr()), &mut length);
        let _ = CloseHandle(process);
        if read.is_err() {
            return String::new();
        }
        let path = String::from_utf16_lossy(&buffer[..length as usize]);
        Path::new(&path).file_stem().map(|s| s.to_string_lossy().into_owned()).unwrap_or_default()
    }
}

fn bring_to_front(hwnd: HWND) -> bool {
    unsafe {
        if IsIconic(hwnd).as_bool() {
            let _ = ShowWindow(hwnd, SW_RESTORE);
        }
        // Autorisé : Notchlet vient de recevoir le clic, c'est donc lui qui a eu la dernière action.
        SetForegroundWindow(hwnd).as_bool()
    }
}
