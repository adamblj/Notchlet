//! Niveau du son joué par le PC, lu sur la sortie audio par défaut (Core Audio). Aucun son n'est
//! capturé ni enregistré : Windows donne seulement la crête du signal.

use windows::Win32::Media::Audio::Endpoints::IAudioMeterInformation;
use windows::Win32::Media::Audio::{IMMDeviceEnumerator, MMDeviceEnumerator, eMultimedia, eRender};
use windows::Win32::System::Com::{CLSCTX_ALL, CoCreateInstance};

#[derive(Default)]
pub struct AudioMeter {
    meter: Option<IAudioMeterInformation>,
}

impl AudioMeter {
    /// À rappeler pour suivre un changement de sortie audio (casque branché…).
    pub fn reset(&mut self) {
        self.meter = None;
    }

    /// Crête du son entre 0 et 1, ou `None` si la sortie audio est inaccessible.
    pub fn read_peak(&mut self) -> Option<f32> {
        if self.meter.is_none() {
            self.meter = open().ok();
        }
        let peak = unsafe { self.meter.as_ref()?.GetPeakValue() };
        // Sortie débranchée ou service audio arrêté : on réessaiera au prochain relevé.
        if peak.is_err() {
            self.meter = None;
        }
        peak.ok()
    }
}

fn open() -> windows::core::Result<IAudioMeterInformation> {
    unsafe {
        let enumerator: IMMDeviceEnumerator = CoCreateInstance(&MMDeviceEnumerator, None, CLSCTX_ALL)?;
        enumerator.GetDefaultAudioEndpoint(eRender, eMultimedia)?.Activate(CLSCTX_ALL, None)
    }
}
