use std::rc::Rc;
use std::time::{Duration, Instant};

/// Ce que l'île peut afficher quand elle est fermée (musique, alerte…).
/// Ajouter une fonctionnalité revient à créer un nouveau type qui implémente ce trait.
pub trait Activity {
    /// Identifie le genre d'activité : un changement d'`id` déclenche l'animation de l'île.
    fn id(&self) -> &str;

    /// Temps d'affichage quand l'activité passe par la file des activités brèves.
    fn display_duration(&self) -> Duration;

    /// Largeur ajoutée de chaque côté de la pilule quand l'activité est affichée.
    fn closed_wing(&self) -> f64;
}

/// Activités brèves en attente : la première est affichée, puis retirée à la fin de sa durée.
/// L'app programme un minuteur sur `deadline()` et appelle `update` quand il part.
/// Chaque méthode renvoie `true` quand la file a changé.
#[derive(Default)]
pub struct ActivityQueue {
    items: Vec<Rc<dyn Activity>>,
    deadline: Option<Instant>,
}

impl ActivityQueue {
    pub fn current(&self) -> Option<&Rc<dyn Activity>> {
        self.items.first()
    }

    pub fn len(&self) -> usize {
        self.items.len()
    }

    pub fn is_empty(&self) -> bool {
        self.items.is_empty()
    }

    /// Moment où l'activité affichée doit être retirée.
    pub fn deadline(&self) -> Option<Instant> {
        self.deadline
    }

    pub fn enqueue(&mut self, activity: Rc<dyn Activity>, now: Instant) -> bool {
        // Brancher et débrancher plusieurs fois ne doit pas empiler la même alerte.
        if self.items.iter().any(|a| a.id() == activity.id()) {
            return false;
        }
        self.items.push(activity);
        if self.items.len() == 1 {
            self.start_timer(now);
        }
        true
    }

    /// Affiche l'activité tout de suite, sans attendre la file : un HUD doit répondre à
    /// l'appui. Elle remplace une activité de même genre et relance la durée d'affichage.
    pub fn show_immediately(&mut self, activity: Rc<dyn Activity>, now: Instant) -> bool {
        self.items.retain(|a| a.id() != activity.id());
        self.items.insert(0, activity);
        self.start_timer(now);
        true
    }

    /// Retire l'activité brève affichée et passe à la suivante.
    pub fn finish_current(&mut self, now: Instant) -> bool {
        self.deadline = None;
        if self.items.is_empty() {
            return false;
        }
        self.items.remove(0);
        self.start_timer(now);
        true
    }

    /// Retire l'activité affichée si sa durée est écoulée.
    pub fn update(&mut self, now: Instant) -> bool {
        match self.deadline {
            Some(deadline) if now >= deadline => self.finish_current(now),
            _ => false,
        }
    }

    fn start_timer(&mut self, now: Instant) {
        self.deadline = self.current().map(|current| now + current.display_duration());
    }
}

#[cfg(test)]
pub(crate) mod tests {
    use super::*;
    use crate::test_time::at;

    pub struct TestActivity {
        pub id: &'static str,
        pub seconds: f64,
        pub wing: f64,
    }

    impl Activity for TestActivity {
        fn id(&self) -> &str {
            self.id
        }
        fn display_duration(&self) -> Duration {
            Duration::from_secs_f64(self.seconds)
        }
        fn closed_wing(&self) -> f64 {
            self.wing
        }
    }

    pub fn activity(id: &'static str) -> Rc<dyn Activity> {
        Rc::new(TestActivity { id, seconds: 3.0, wing: 34.0 })
    }

    fn is(current: Option<&Rc<dyn Activity>>, expected: &Rc<dyn Activity>) -> bool {
        current.is_some_and(|c| Rc::ptr_eq(c, expected))
    }

    #[test]
    fn enqueue_first_becomes_current_and_schedules_its_duration() {
        let t0 = Instant::now();
        let mut queue = ActivityQueue::default();
        let a: Rc<dyn Activity> = Rc::new(TestActivity { id: "a", seconds: 4.0, wing: 34.0 });
        assert!(queue.enqueue(a.clone(), t0));
        assert!(is(queue.current(), &a));
        assert_eq!(queue.deadline(), Some(at(t0, 4.0)));
    }

    #[test]
    fn enqueue_same_id_is_ignored() {
        let t0 = Instant::now();
        let mut queue = ActivityQueue::default();
        assert!(queue.enqueue(activity("battery.charging"), t0));
        assert!(!queue.enqueue(activity("battery.charging"), t0));
        assert_eq!(queue.len(), 1);
    }

    #[test]
    fn finishing_moves_to_next() {
        let t0 = Instant::now();
        let mut queue = ActivityQueue::default();
        let (a, b) = (activity("a"), activity("b"));
        queue.enqueue(a.clone(), t0);
        queue.enqueue(b.clone(), t0);
        assert!(!queue.update(at(t0, 2.9)));
        assert!(is(queue.current(), &a));
        assert!(queue.update(at(t0, 3.0)));
        assert!(is(queue.current(), &b));
        assert!(queue.update(at(t0, 6.0)));
        assert!(queue.current().is_none());
        assert_eq!(queue.deadline(), None);
    }

    #[test]
    fn show_immediately_replaces_same_id_and_goes_first() {
        let t0 = Instant::now();
        let mut queue = ActivityQueue::default();
        let hud2 = activity("hud");
        queue.enqueue(activity("a"), t0);
        queue.enqueue(activity("hud"), t0);
        queue.show_immediately(hud2.clone(), t0);
        assert!(is(queue.current(), &hud2));
        assert_eq!(queue.len(), 2);
    }

    #[test]
    fn show_immediately_restarts_timer() {
        let t0 = Instant::now();
        let mut queue = ActivityQueue::default();
        queue.enqueue(activity("a"), t0);
        queue.show_immediately(Rc::new(TestActivity { id: "hud", seconds: 1.5, wing: 34.0 }), at(t0, 1.0));
        assert_eq!(queue.deadline(), Some(at(t0, 2.5)));
    }

    #[test]
    fn finish_current_on_empty_queue_changes_nothing() {
        assert!(!ActivityQueue::default().finish_current(Instant::now()));
    }
}
