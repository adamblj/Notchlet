use std::time::{Duration, Instant};

/// Position de la barre de progression. Elle rejoint sa cible en douceur (clic, glissement,
/// changement de morceau) au lieu d'y sauter, et garde la position demandée par un clic tant
/// que le lecteur ne l'a pas appliquée : sinon elle reculerait un instant à l'ancienne position.
#[derive(Default)]
pub struct SmoothProgress {
    pending_seek: Option<(f64, Instant)>,
    last_update: Option<Instant>,
    shown: f64,
}

// Environ 0,3 s pour rejoindre la cible (95 % en trois fois cette durée).
const TIME_CONSTANT: f64 = 0.1;
// Un lecteur qui ignore le saut : on revient à sa position au bout de ce délai.
const SEEK_TIMEOUT: Duration = Duration::from_secs(3);
// Écart sous lequel on considère que le lecteur a appliqué le saut.
const SEEK_TOLERANCE: f64 = 0.01;

impl SmoothProgress {
    /// Fraction remplie à afficher, entre 0 et 1.
    pub fn shown(&self) -> f64 {
        self.shown
    }

    /// La position `fraction` vient d'être envoyée au lecteur.
    pub fn seeked(&mut self, fraction: f64, now: Instant) {
        self.pending_seek = Some((fraction, now + SEEK_TIMEOUT));
    }

    /// Avance l'affichage. `actual` : position annoncée par le lecteur ; `dragged` : position sous
    /// la souris pendant un clic ou un glissement. Renvoie la cible, à afficher dans les temps.
    pub fn update(&mut self, actual: f64, dragged: Option<f64>, now: Instant) -> f64 {
        if let Some((fraction, until)) = self.pending_seek
            && ((actual - fraction).abs() < SEEK_TOLERANCE || now > until)
        {
            self.pending_seek = None;
        }
        let target = dragged.or(self.pending_seek.map(|(fraction, _)| fraction)).unwrap_or(actual);

        // Au premier appel, ou après une longue pause (île fermée), la barre se place directement.
        let dt = self.last_update.map_or(f64::INFINITY, |last| now.saturating_duration_since(last).as_secs_f64());
        self.last_update = Some(now);
        self.shown += (target - self.shown) * (1.0 - (-dt / TIME_CONSTANT).exp());
        target
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::test_time::at;

    #[test]
    fn first_update_shows_the_target_at_once() {
        let mut bar = SmoothProgress::default();
        bar.update(0.4, None, Instant::now());
        assert_eq!(bar.shown(), 0.4);
    }

    #[test]
    fn click_glides_to_the_target_in_about_a_third_of_a_second() {
        let t0 = Instant::now();
        let mut bar = SmoothProgress::default();
        bar.update(0.1, None, t0);
        bar.update(0.1, Some(0.9), at(t0, 0.05));
        assert!((0.2..=0.6).contains(&bar.shown()), "{}", bar.shown());
        let mut t = 0.1;
        while t <= 0.35 {
            bar.update(0.1, Some(0.9), at(t0, t));
            t += 1.0 / 60.0;
        }
        assert!((0.85..=0.9).contains(&bar.shown()), "{}", bar.shown());
    }

    #[test]
    fn after_release_keeps_the_seek_until_the_player_applies_it() {
        let t0 = Instant::now();
        let mut bar = SmoothProgress::default();
        bar.update(0.1, None, t0);
        bar.seeked(0.7, t0);
        // Le lecteur annonce encore l'ancienne position : la barre ne recule pas.
        assert_eq!(bar.update(0.1, None, at(t0, 0.5)), 0.7);
        // Il a appliqué le saut : on suit de nouveau sa position.
        assert_eq!(bar.update(0.705, None, at(t0, 1.0)), 0.705);
        assert_eq!(bar.update(0.2, None, at(t0, 1.5)), 0.2);
    }

    #[test]
    fn seek_ignored_by_the_player_gives_up_after_three_seconds() {
        let t0 = Instant::now();
        let mut bar = SmoothProgress::default();
        bar.seeked(0.7, t0);
        assert_eq!(bar.update(0.1, None, at(t0, 2.9)), 0.7);
        assert_eq!(bar.update(0.1, None, at(t0, 3.1)), 0.1);
    }
}
