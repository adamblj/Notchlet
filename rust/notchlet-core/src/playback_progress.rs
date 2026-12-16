use std::time::{Duration, Instant};

/// Position de lecture relevée à `updated_at` : entre deux relevés, on l'estime.
#[derive(Clone, Debug, PartialEq)]
pub struct PlaybackProgress {
    pub position: Duration,
    pub duration: Duration,
    pub is_playing: bool,
    pub updated_at: Instant,
}

impl PlaybackProgress {
    pub fn estimated_position(&self, now: Instant) -> Duration {
        let position = if self.is_playing {
            self.position + now.saturating_duration_since(self.updated_at)
        } else {
            self.position
        };
        if !self.duration.is_zero() && position > self.duration { self.duration } else { position }
    }

    /// Entre 0 et 1 ; 0 quand la durée est inconnue (flux en direct).
    pub fn fraction(&self, now: Instant) -> f64 {
        if self.duration.is_zero() {
            return 0.0;
        }
        self.estimated_position(now).as_secs_f64() / self.duration.as_secs_f64()
    }
}

/// « 1:05 », ou « 1:02:03 » au-delà d'une heure.
pub fn format_time(time: Duration) -> String {
    let total = time.as_secs();
    if total >= 3600 {
        format!("{}:{:02}:{:02}", total / 3600, total / 60 % 60, total % 60)
    } else {
        format!("{}:{:02}", total / 60, total % 60)
    }
}

/// « -1:05 », ou « -1:02:03 » au-delà d'une heure.
pub fn format_remaining(remaining: Duration) -> String {
    format!("-{}", format_time(remaining))
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::test_time::at;

    fn progress(t0: Instant, position: u64, duration: u64, is_playing: bool) -> PlaybackProgress {
        PlaybackProgress {
            position: Duration::from_secs(position),
            duration: Duration::from_secs(duration),
            is_playing,
            updated_at: t0,
        }
    }

    #[test]
    fn estimated_position_advances_while_playing() {
        let t0 = Instant::now();
        assert_eq!(progress(t0, 10, 200, true).estimated_position(at(t0, 3.0)), Duration::from_secs(13));
        assert_eq!(progress(t0, 10, 200, false).estimated_position(at(t0, 3.0)), Duration::from_secs(10));
    }

    #[test]
    fn estimated_position_clamps_to_duration() {
        let t0 = Instant::now();
        assert_eq!(progress(t0, 199, 200, true).estimated_position(at(t0, 30.0)), Duration::from_secs(200));
    }

    #[test]
    fn fraction_is_position_over_duration() {
        let t0 = Instant::now();
        assert!((progress(t0, 50, 200, false).fraction(t0) - 0.25).abs() < 1e-3);
    }

    #[test]
    fn fraction_zero_duration_is_zero() {
        let t0 = Instant::now();
        assert_eq!(progress(t0, 50, 0, true).fraction(at(t0, 5.0)), 0.0);
    }

    #[test]
    fn format_remaining_formats() {
        assert_eq!(format_remaining(Duration::from_secs(65)), "-1:05");
        assert_eq!(format_remaining(Duration::from_secs(3723)), "-1:02:03");
        // Un temps restant négatif arrive ici à zéro (`saturating_sub`).
        assert_eq!(format_remaining(Duration::from_secs(10).saturating_sub(Duration::from_secs(12))), "-0:00");
    }

    #[test]
    fn format_time_has_no_sign() {
        assert_eq!(format_time(Duration::from_secs(42)), "0:42");
        assert_eq!(format_time(Duration::from_secs(3723)), "1:02:03");
    }
}
