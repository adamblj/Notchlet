use std::time::{Duration, Instant};

/// Décide quand ouvrir l'île : la souris doit rester dans la zone pendant tout le délai.
#[derive(Default)]
pub struct HoverTimer {
    entered_at: Option<Instant>,
    suspended: bool,
}

impl HoverTimer {
    /// Ne rouvre pas tant que la souris n'est pas sortie de la zone : l'île vient d'être fermée
    /// par un clic, et la souris est encore dessus.
    pub fn suspend_until_leave(&mut self) {
        self.suspended = true;
        self.entered_at = None;
    }

    /// Renvoie `true` quand le délai est écoulé. Sortir de la zone remet le compteur à zéro.
    pub fn update(&mut self, is_inside: bool, now: Instant, delay: Duration) -> bool {
        if !is_inside {
            self.entered_at = None;
            self.suspended = false;
            return false;
        }
        if self.suspended {
            return false;
        }
        let start = self.entered_at.unwrap_or(now);
        if now.saturating_duration_since(start) < delay {
            self.entered_at = Some(start);
            return false;
        }
        self.entered_at = None;
        true
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::test_time::at;

    const DELAY: Duration = Duration::from_millis(200);

    #[test]
    fn fires_only_after_delay() {
        let t0 = Instant::now();
        let mut timer = HoverTimer::default();
        assert!(!timer.update(true, t0, DELAY));
        assert!(!timer.update(true, at(t0, 0.1), DELAY));
        assert!(timer.update(true, at(t0, 0.2), DELAY));
    }

    #[test]
    fn leaving_resets() {
        let t0 = Instant::now();
        let mut timer = HoverTimer::default();
        timer.update(true, t0, DELAY);
        assert!(!timer.update(false, at(t0, 0.1), DELAY));
        assert!(!timer.update(true, at(t0, 0.25), DELAY));
        assert!(timer.update(true, at(t0, 0.45), DELAY));
    }

    #[test]
    fn suspended_waits_for_the_mouse_to_leave() {
        let t0 = Instant::now();
        let mut timer = HoverTimer::default();
        timer.suspend_until_leave();
        assert!(!timer.update(true, t0, DELAY));
        assert!(!timer.update(true, at(t0, 5.0), DELAY));
        assert!(!timer.update(false, at(t0, 6.0), DELAY));
        assert!(!timer.update(true, at(t0, 7.0), DELAY));
        assert!(timer.update(true, at(t0, 7.2), DELAY));
    }

    #[test]
    fn zero_delay_fires_immediately() {
        assert!(HoverTimer::default().update(true, Instant::now(), Duration::ZERO));
    }
}
