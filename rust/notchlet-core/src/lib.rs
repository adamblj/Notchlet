//! Logique de l'île, sans dépendance à Windows : se teste partout avec `cargo test`.

pub mod activity;
pub mod artwork_accent;
pub mod audio;
pub mod battery_alert;
pub mod fullscreen;
pub mod hover_timer;
pub mod island;
pub mod playback_progress;
pub mod settings;
pub mod site_icon;
pub mod smooth_progress;
pub mod spring;

/// Quand plusieurs chargements se chevauchent, seul le dernier lancé a le droit de s'appliquer :
/// un résultat plus ancien qui arrive après ne doit pas l'écraser.
#[derive(Default)]
pub struct LatestRequest {
    current: u64,
}

impl LatestRequest {
    pub fn begin(&mut self) -> u64 {
        self.current += 1;
        self.current
    }

    pub fn is_current(&self, ticket: u64) -> bool {
        ticket == self.current
    }
}

#[cfg(test)]
mod test_time {
    use std::time::{Duration, Instant};

    /// `t0` plus `seconds` secondes.
    pub fn at(t0: Instant, seconds: f64) -> Instant {
        t0 + Duration::from_secs_f64(seconds)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn only_the_last_started_request_is_current() {
        let mut latest = LatestRequest::default();
        let first = latest.begin();
        let second = latest.begin();
        assert!(!latest.is_current(first));
        assert!(latest.is_current(second));
    }

    #[test]
    fn single_request_is_current() {
        let mut latest = LatestRequest::default();
        let ticket = latest.begin();
        assert!(latest.is_current(ticket));
    }
}
