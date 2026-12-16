//! Volume de la sortie par défaut et choix de la sortie, par Core Audio. Toute erreur (sortie
//! débranchée, service audio arrêté) renvoie une valeur vide : l'île ne plante pas.

// Les méthodes de IPolicyConfig gardent les noms de Windows.
#![allow(non_snake_case)]

use std::cell::RefCell;
use std::sync::Arc;
use std::sync::atomic::{AtomicBool, Ordering};
use std::time::{Duration, Instant};

use notchlet_core::audio::is_headphones;
use windows::Win32::Devices::FunctionDiscovery::PKEY_Device_FriendlyName;
use windows::Win32::Foundation::PROPERTYKEY;
use windows::Win32::Media::Audio::Endpoints::IAudioEndpointVolume;
use windows::Win32::Media::Audio::{
    DEVICE_STATE, DEVICE_STATE_ACTIVE, EDataFlow, ERole, IMMDevice, IMMDeviceEnumerator, IMMNotificationClient,
    IMMNotificationClient_Impl, MMDeviceEnumerator, PKEY_AudioEndpoint_FormFactor, eCommunications, eConsole,
    eMultimedia, eRender,
};
use windows::Win32::System::Com::{CLSCTX_ALL, CoCreateInstance, CoTaskMemFree, STGM_READ};
use windows::core::{GUID, HRESULT, IUnknown, IUnknown_Vtbl, PCWSTR, Result, implement, interface};

/// Une sortie active : son identifiant Windows, le nom affiché (« Haut-parleurs… ») et s'il
/// s'agit d'un casque.
#[derive(Clone, PartialEq)]
pub struct AudioDevice {
    pub id: String,
    pub name: String,
    pub is_headphones: bool,
}

// Le volume se relit à chaque image : on garde la sortie ouverte, mais on la rouvre chaque seconde
// pour suivre une sortie changée ailleurs (réglages de Windows, casque branché).
const REOPEN_AFTER: Duration = Duration::from_secs(1);

thread_local! {
    static ENDPOINT: RefCell<Option<(IAudioEndpointVolume, Instant)>> = const { RefCell::new(None) };
    // Gardés en vie tant que l'app tourne : Windows rappelle le veilleur à chaque changement.
    static WATCH: RefCell<Option<(IMMDeviceEnumerator, IMMNotificationClient)>> = const { RefCell::new(None) };
}

fn enumerator() -> Result<IMMDeviceEnumerator> {
    unsafe { CoCreateInstance(&MMDeviceEnumerator, None, CLSCTX_ALL) }
}

fn default_device() -> Result<IMMDevice> {
    unsafe { enumerator()?.GetDefaultAudioEndpoint(eRender, eMultimedia) }
}

fn with_endpoint<T>(f: impl FnOnce(&IAudioEndpointVolume) -> Result<T>) -> Option<T> {
    ENDPOINT.with(|cell| {
        let mut cell = cell.borrow_mut();
        if cell.as_ref().is_none_or(|(_, opened)| opened.elapsed() > REOPEN_AFTER) {
            let endpoint = default_device().and_then(|d| unsafe { d.Activate::<IAudioEndpointVolume>(CLSCTX_ALL, None) });
            *cell = endpoint.ok().map(|e| (e, Instant::now()));
        }
        let result = f(&cell.as_ref()?.0);
        if result.is_err() {
            *cell = None;
        }
        result.ok()
    })
}

/// Niveau de 0 à 1 (0 si le son est coupé), ou `None` si la sortie est inaccessible.
pub fn volume() -> Option<f64> {
    with_endpoint(|v| unsafe {
        if v.GetMute()?.as_bool() {
            return Ok(0.0);
        }
        Ok(v.GetMasterVolumeLevelScalar()? as f64)
    })
}

/// Règle le niveau ; au-dessus de 0, remet le son s'il était coupé, comme le volet de Windows.
pub fn set_volume(level: f64) {
    let level = level.clamp(0.0, 1.0) as f32;
    with_endpoint(|v| unsafe {
        v.SetMasterVolumeLevelScalar(level, std::ptr::null())?;
        if level > 0.0 {
            v.SetMute(false, std::ptr::null())?;
        }
        Ok(())
    });
}

/// Sorties actives, dans l'ordre de Windows ; partielle ou vide si la liste est illisible.
pub fn devices() -> Vec<AudioDevice> {
    let mut devices = Vec::new();
    let Ok(collection) = enumerator().and_then(|e| unsafe { e.EnumAudioEndpoints(eRender, DEVICE_STATE_ACTIVE) }) else {
        return devices;
    };
    for i in 0..unsafe { collection.GetCount() }.unwrap_or(0) {
        let Ok(device) = (unsafe { collection.Item(i) }) else { continue };
        let Some(id) = device_id(&device) else { continue };
        let (name, form_factor) = describe(&device);
        let is_headphones = is_headphones(name.as_deref(), form_factor);
        devices.push(AudioDevice { name: name.unwrap_or_else(|| id.clone()), id, is_headphones });
    }
    devices
}

pub fn default_device_id() -> Option<String> {
    device_id(&default_device().ok()?)
}

fn device_id(device: &IMMDevice) -> Option<String> {
    unsafe {
        let id = device.GetId().ok()?;
        let text = id.to_string().ok();
        CoTaskMemFree(Some(id.0 as _));
        text
    }
}

/// Nom affiché et type (casque, haut-parleurs…) de la sortie ; `None` pour ce qui est illisible.
fn describe(device: &IMMDevice) -> (Option<String>, Option<i32>) {
    let Ok(store) = (unsafe { device.OpenPropertyStore(STGM_READ) }) else { return (None, None) };
    let read = |key: &PROPERTYKEY| unsafe { store.GetValue(key) }.ok();
    let name = read(&PKEY_Device_FriendlyName).map(|v| v.to_string()).filter(|n| !n.is_empty());
    let form_factor = read(&PKEY_AudioEndpoint_FormFactor).and_then(|v| u32::try_from(&v).ok()).map(|f| f as i32);
    (name, form_factor)
}

// Interface non documentée de Windows 7 et suivants, utilisée par le panneau Son lui-même. Seule
// `SetDefaultEndpoint` sert ; les autres gardent leur place dans la table.
#[interface("F8679F50-850A-41CF-9C72-430F290290C8")]
unsafe trait IPolicyConfig: IUnknown {
    fn GetMixFormat(&self) -> HRESULT;
    fn GetDeviceFormat(&self) -> HRESULT;
    fn ResetDeviceFormat(&self) -> HRESULT;
    fn SetDeviceFormat(&self) -> HRESULT;
    fn GetProcessingPeriod(&self) -> HRESULT;
    fn SetProcessingPeriod(&self) -> HRESULT;
    fn GetShareMode(&self) -> HRESULT;
    fn SetShareMode(&self) -> HRESULT;
    fn GetPropertyValue(&self) -> HRESULT;
    fn SetPropertyValue(&self) -> HRESULT;
    fn SetDefaultEndpoint(&self, device_id: PCWSTR, role: ERole) -> HRESULT;
}

const POLICY_CONFIG_CLIENT: GUID = GUID::from_u128(0x870af99c_171d_4f9e_af0d_e63df40c2bc9);

/// Fait de cette sortie la sortie par défaut de Windows, pour tous les usages. Faux si Windows refuse.
pub fn set_default(device_id: &str) -> bool {
    let id: Vec<u16> = device_id.encode_utf16().chain([0]).collect();
    let done = unsafe {
        CoCreateInstance::<_, IPolicyConfig>(&POLICY_CONFIG_CLIENT, None, CLSCTX_ALL).is_ok_and(|policy| {
            [eConsole, eMultimedia, eCommunications]
                .into_iter()
                .all(|role| policy.SetDefaultEndpoint(PCWSTR(id.as_ptr()), role).is_ok())
        })
    };
    ENDPOINT.with(|cell| *cell.borrow_mut() = None);
    done
}

/// Fait du casque qui vient d'arriver la sortie de Windows. Rien pour un micro, un écran ou des
/// haut-parleurs (seules les sorties actives sont listées), ni s'il l'est déjà.
fn switch_to_headphones(device_id: &str) {
    let arrived = devices().into_iter().find(|d| d.id == device_id);
    if arrived.is_some_and(|d| d.is_headphones) && default_device_id().as_deref() != Some(device_id) {
        set_default(device_id);
    }
}

/// Prévient l'app (sur le fil de l'interface) quand une sortie est branchée, débranchée ou choisie,
/// dans Notchlet ou ailleurs dans Windows. Sans effet si Windows refuse.
pub fn start_watching(on_changed: fn()) {
    let Ok(enumerator) = enumerator() else { return };
    let watcher: IMMNotificationClient = Watcher { pending: Arc::default(), on_changed }.into();
    if unsafe { enumerator.RegisterEndpointNotificationCallback(&watcher) }.is_ok() {
        WATCH.with(|w| *w.borrow_mut() = Some((enumerator, watcher)));
    }
}

/// Rappelé par Windows sur un fil à lui : les rappels (un par rôle, plusieurs par branchement)
/// sont regroupés en un seul rafraîchissement sur le fil de l'interface.
#[implement(IMMNotificationClient)]
struct Watcher {
    pending: Arc<AtomicBool>,
    on_changed: fn(),
}

impl Watcher {
    fn notify(&self) {
        if self.pending.swap(true, Ordering::AcqRel) {
            return;
        }
        let on_changed = self.on_changed;
        let pending = self.pending.clone();
        let _ = slint::invoke_from_event_loop(move || {
            pending.store(false, Ordering::Release);
            ENDPOINT.with(|cell| *cell.borrow_mut() = None);
            on_changed();
        });
    }

    // Une sortie qui arrive (casque branché, AirPods connectés) : si c'est un casque, le son y
    // bascule, comme sur Mac et iPhone.
    fn arrived(&self, device_id: &PCWSTR) {
        let Ok(id) = (unsafe { device_id.to_string() }) else { return };
        let _ = slint::invoke_from_event_loop(move || switch_to_headphones(&id));
    }
}

impl IMMNotificationClient_Impl for Watcher_Impl {
    fn OnDeviceStateChanged(&self, device_id: &PCWSTR, state: DEVICE_STATE) -> Result<()> {
        if state == DEVICE_STATE_ACTIVE {
            self.arrived(device_id);
        }
        self.notify();
        Ok(())
    }
    fn OnDeviceAdded(&self, device_id: &PCWSTR) -> Result<()> {
        self.arrived(device_id);
        self.notify();
        Ok(())
    }
    fn OnDeviceRemoved(&self, _: &PCWSTR) -> Result<()> {
        self.notify();
        Ok(())
    }
    fn OnDefaultDeviceChanged(&self, flow: EDataFlow, _: ERole, _: &PCWSTR) -> Result<()> {
        if flow == eRender {
            self.notify();
        }
        Ok(())
    }
    // Change souvent (formats, volume…) sans changer de sortie : ignoré.
    fn OnPropertyValueChanged(&self, _: &PCWSTR, _: &PROPERTYKEY) -> Result<()> {
        Ok(())
    }
}

