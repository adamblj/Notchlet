/// Ressort amorti, mêmes réglages que `Animation.spring(response:dampingFraction:)` de SwiftUI :
/// `response` est la période d'oscillation, `damping` la fraction d'amortissement.
pub struct Spring {
    stiffness: f64,
    friction: f64,
    velocity: f64,
    value: f64,
    pub target: f64,
}

const SUB_STEP: f64 = 1.0 / 240.0;
const EPSILON: f64 = 0.01;

impl Default for Spring {
    fn default() -> Self {
        Self::new(0.42, 0.78)
    }
}

impl Spring {
    pub fn new(response: f64, damping: f64) -> Self {
        let mut spring = Self { stiffness: 0.0, friction: 0.0, velocity: 0.0, value: 0.0, target: 0.0 };
        spring.configure(response, damping);
        spring
    }

    /// Change le caractère du ressort en gardant sa vitesse : souple à l'ouverture, net à la fermeture.
    pub fn configure(&mut self, response: f64, damping: f64) {
        self.stiffness = (2.0 * std::f64::consts::PI / response).powi(2);
        self.friction = 4.0 * std::f64::consts::PI * damping / response;
    }

    pub fn value(&self) -> f64 {
        self.value
    }

    pub fn is_settled(&self) -> bool {
        (self.target - self.value).abs() < EPSILON && self.velocity.abs() < EPSILON
    }

    /// Place la valeur sur la cible sans animation.
    pub fn snap_to(&mut self, value: f64) {
        self.value = value;
        self.target = value;
        self.velocity = 0.0;
    }

    /// Avance l'animation de `dt` secondes, par petits pas pour rester stable.
    pub fn step(&mut self, dt: f64) {
        if self.is_settled() {
            self.snap_to(self.target);
            return;
        }
        let mut t = 0.0;
        while t < dt {
            let h = SUB_STEP.min(dt - t);
            let acceleration = self.stiffness * (self.target - self.value) - self.friction * self.velocity;
            self.velocity += acceleration * h;
            self.value += self.velocity * h;
            t += SUB_STEP;
        }
        if self.is_settled() {
            self.snap_to(self.target);
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    fn peak(spring: &mut Spring) -> f64 {
        let mut max: f64 = 0.0;
        for _ in 0..120 {
            spring.step(1.0 / 60.0);
            max = max.max(spring.value());
        }
        max
    }

    fn towards_100() -> Spring {
        Spring { target: 100.0, ..Spring::default() }
    }

    #[test]
    fn settles_on_target() {
        let mut spring = towards_100();
        for _ in 0..120 {
            spring.step(1.0 / 60.0);
        }
        assert!(spring.is_settled());
        assert_eq!(spring.value(), 100.0);
    }

    #[test]
    fn overshoots_slightly() {
        let max = peak(&mut towards_100());
        assert!((100.01..=110.0).contains(&max), "{max}");
    }

    #[test]
    fn critically_damped_never_overshoots() {
        let mut spring = towards_100();
        spring.configure(0.35, 1.0);
        let max = peak(&mut spring);
        assert!((0.0..=100.0).contains(&max), "{max}");
        assert!(spring.is_settled());
    }

    #[test]
    fn lower_damping_bounces_more() {
        let mut spring = towards_100();
        spring.configure(0.5, 0.7);
        let max = peak(&mut spring);
        assert!((103.0..=107.0).contains(&max), "{max}");
    }

    #[test]
    fn snap_to_jumps_without_animation() {
        let mut spring = Spring::default();
        spring.snap_to(42.0);
        assert!(spring.is_settled());
        assert_eq!(spring.value(), 42.0);
    }
}
