use std::rc::Rc;

use crate::activity::{Activity, ActivityQueue};

#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub enum IslandState {
    #[default]
    Closed,
    Open,
}

/// Dimensions de la forme de l'île, en pixels logiques : un rectangle aux quatre coins arrondis.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct IslandShape {
    pub width: f64,
    pub height: f64,
    pub radius: f64,
}

/// Largeur et hauteur, en pixels logiques.
#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Size2 {
    pub width: f64,
    pub height: f64,
}

pub const CLOSED_WIDTH: f64 = 190.0;
pub const CLOSED_HEIGHT: f64 = 32.0;
pub const OPEN_WIDTH: f64 = 345.0;
pub const OPEN_HEIGHT: f64 = 174.0;
/// Ligne de volume dépliée sous les commandes de lecture : l'île ouverte grandit d'autant.
pub const VOLUME_ROW_HEIGHT: f64 = 34.0;

/// L'île flotte, comme sur iPhone : un petit écart la sépare du haut de l'écran.
pub const FLOATING_GAP: f64 = 5.0;

// Au repos, l'île n'est qu'une fine barre : sans barre des menus sur PC,
// une pilule cacherait le haut des fenêtres (onglets, barres de titre).
pub const COMPACT_WIDTH: f64 = 100.0;
pub const COMPACT_WIDTH_WITH_MUSIC: f64 = 140.0;
pub const COMPACT_HEIGHT: f64 = 6.0;

/// Marges de la zone de survol : autour de la barre, et autour de l'île ouverte.
const COMPACT_HOVER_MARGIN: f64 = 20.0;
const OPEN_HOVER_MARGIN: f64 = 8.0;

// La barre et la pilule sont des capsules ; l'île ouverte, un rectangle très arrondi.
const OPEN_RADIUS: f64 = 34.0;

/// État de l'île : ouverte ou fermée, et activité affichée quand elle est fermée.
/// Chaque setter renvoie `true` quand quelque chose a changé, pour redessiner.
#[derive(Default)]
pub struct IslandModel {
    pub queue: ActivityQueue,
    state: IslandState,
    background: Option<Rc<dyn Activity>>,
    shows_volume: bool,
    content_height_delta: f64,
}

impl IslandModel {
    pub fn state(&self) -> IslandState {
        self.state
    }

    pub fn set_state(&mut self, value: IslandState) -> bool {
        if self.state == value {
            return false;
        }
        self.state = value;
        // À la fermeture, ligne de volume et liste des sorties se replient : l'île se rouvre à sa taille normale.
        if value == IslandState::Closed {
            self.shows_volume = false;
            self.content_height_delta = 0.0;
        }
        true
    }

    /// Ligne de volume dépliée dans l'île ouverte.
    pub fn shows_volume(&self) -> bool {
        self.shows_volume
    }

    pub fn set_shows_volume(&mut self, value: bool) -> bool {
        std::mem::replace(&mut self.shows_volume, value) != value
    }

    /// Écart de hauteur du contenu ouvert (ex. liste des sorties plus courte que le lecteur) :
    /// l'île grandit ou rapetisse d'autant, avec son ressort.
    pub fn content_height_delta(&self) -> f64 {
        self.content_height_delta
    }

    pub fn set_content_height_delta(&mut self, value: f64) -> bool {
        std::mem::replace(&mut self.content_height_delta, value) != value
    }

    /// Activité de fond (la musique), affichée quand la file des activités brèves est vide.
    pub fn background(&self) -> Option<&Rc<dyn Activity>> {
        self.background.as_ref()
    }

    pub fn set_background(&mut self, value: Option<Rc<dyn Activity>>) -> bool {
        let same = match (&self.background, &value) {
            (Some(a), Some(b)) => Rc::ptr_eq(a, b),
            (None, None) => true,
            _ => false,
        };
        self.background = value;
        !same
    }

    /// Une activité brève passe avant l'activité de fond, puis celle-ci revient.
    pub fn displayed(&self) -> Option<&Rc<dyn Activity>> {
        self.queue.current().or(self.background.as_ref())
    }

    /// Fermée sans alerte en cours : l'île est réduite à un trait, même pendant la musique.
    pub fn is_compact(&self) -> bool {
        self.state == IslandState::Closed && self.queue.is_empty()
    }

    pub fn shape(&self) -> IslandShape {
        if self.state == IslandState::Open {
            let volume = if self.shows_volume { VOLUME_ROW_HEIGHT } else { 0.0 };
            return IslandShape {
                width: OPEN_WIDTH,
                height: OPEN_HEIGHT + volume + self.content_height_delta,
                radius: OPEN_RADIUS,
            };
        }
        if self.is_compact() {
            let width = if self.background.is_none() { COMPACT_WIDTH } else { COMPACT_WIDTH_WITH_MUSIC };
            return IslandShape { width, height: COMPACT_HEIGHT, radius: COMPACT_HEIGHT / 2.0 };
        }
        let wing = self.displayed().map_or(0.0, |a| a.closed_wing());
        IslandShape { width: CLOSED_WIDTH + 2.0 * wing, height: CLOSED_HEIGHT, radius: CLOSED_HEIGHT / 2.0 }
    }

    /// Zone où la souris garde l'île ouverte, ou l'ouvre après le délai de survol, centrée
    /// en haut de l'écran et partant du bord, écart compris. Au repos, elle s'arrête au bas
    /// de la barre : il faut pousser la souris tout en haut, un passage sur les onglets ne suffit pas.
    pub fn hover_area(&self) -> Size2 {
        let shape = self.shape();
        // Contenu plus court (liste des sorties) : la zone garde l'ancien bas de l'île, où la
        // souris vient de cliquer, sinon l'île se fermerait sous elle.
        if self.state == IslandState::Open {
            return Size2 {
                width: shape.width + 2.0 * OPEN_HOVER_MARGIN,
                height: FLOATING_GAP + shape.height + (-self.content_height_delta).max(0.0) + OPEN_HOVER_MARGIN,
            };
        }
        if self.is_compact() {
            return Size2 { width: COMPACT_WIDTH + 2.0 * COMPACT_HOVER_MARGIN, height: FLOATING_GAP + COMPACT_HEIGHT };
        }
        Size2 { width: shape.width, height: FLOATING_GAP + shape.height }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::activity::tests::{TestActivity, activity};
    use std::time::Instant;

    fn alert() -> Rc<dyn Activity> {
        Rc::new(TestActivity { id: "battery.low", seconds: 3.0, wing: 50.0 })
    }

    fn open() -> IslandModel {
        let mut model = IslandModel::default();
        model.set_state(IslandState::Open);
        model
    }

    #[test]
    fn displayed_prefers_transient_over_background() {
        let mut model = IslandModel::default();
        let (music, alert) = (activity("music"), alert());
        model.set_background(Some(music.clone()));
        assert!(Rc::ptr_eq(model.displayed().unwrap(), &music));
        model.queue.enqueue(alert.clone(), Instant::now());
        assert!(Rc::ptr_eq(model.displayed().unwrap(), &alert));
    }

    #[test]
    fn shows_volume_makes_the_open_island_taller() {
        let mut model = open();
        let hover = model.hover_area().height;
        model.set_shows_volume(true);
        assert_eq!(model.shape().height, OPEN_HEIGHT + VOLUME_ROW_HEIGHT);
        assert_eq!(model.hover_area().height, hover + VOLUME_ROW_HEIGHT);
    }

    #[test]
    fn shows_volume_resets_when_closed() {
        let mut model = open();
        model.set_shows_volume(true);
        model.set_state(IslandState::Closed);
        assert!(!model.shows_volume());
        model.set_state(IslandState::Open);
        assert_eq!(model.shape().height, OPEN_HEIGHT);
    }

    #[test]
    fn shows_volume_reports_a_change_only_when_it_changes() {
        let mut model = open();
        assert!(model.set_shows_volume(true));
        assert!(!model.set_shows_volume(true));
    }

    #[test]
    fn content_height_delta_changes_the_open_height() {
        let mut model = open();
        model.set_shows_volume(true);
        model.set_content_height_delta(-42.0);
        assert_eq!(model.shape().height, OPEN_HEIGHT + VOLUME_ROW_HEIGHT - 42.0);
    }

    #[test]
    fn content_height_delta_resets_when_closed() {
        let mut model = open();
        model.set_content_height_delta(-42.0);
        model.set_state(IslandState::Closed);
        model.set_state(IslandState::Open);
        assert_eq!(model.content_height_delta(), 0.0);
        assert_eq!(model.shape().height, OPEN_HEIGHT);
    }

    // L'île rapetisse vers la liste des sorties, mais la souris restée sur l'ancien bas de l'île
    // (là où était le bouton cliqué) ne doit pas la fermer.
    #[test]
    fn content_height_delta_does_not_shrink_the_hover_area() {
        let mut model = open();
        model.set_shows_volume(true);
        let hover = model.hover_area().height;
        model.set_content_height_delta(-42.0);
        assert_eq!(model.hover_area().height, hover);
    }

    #[test]
    fn content_height_delta_reports_a_change_only_when_it_changes() {
        let mut model = open();
        assert!(model.set_content_height_delta(-42.0));
        assert!(!model.set_content_height_delta(-42.0));
    }

    #[test]
    fn idle_is_compact_capsule() {
        let model = IslandModel::default();
        assert!(model.is_compact());
        assert_eq!(model.shape(), IslandShape { width: 100.0, height: 6.0, radius: 3.0 });
    }

    #[test]
    fn music_keeps_compact_capsule_but_longer() {
        let mut model = IslandModel::default();
        model.set_background(Some(activity("music")));
        assert!(model.is_compact());
        assert_eq!(model.shape(), IslandShape { width: 140.0, height: 6.0, radius: 3.0 });
    }

    #[test]
    fn transient_activity_shows_pill_with_wings() {
        let mut model = IslandModel::default();
        model.queue.enqueue(alert(), Instant::now());
        assert!(!model.is_compact());
        assert_eq!(model.shape(), IslandShape { width: 190.0 + 2.0 * 50.0, height: 32.0, radius: 16.0 });
    }

    #[test]
    fn transient_ends_back_to_compact_line() {
        let t0 = Instant::now();
        let mut model = IslandModel::default();
        model.queue.enqueue(alert(), t0);
        model.queue.update(t0 + std::time::Duration::from_secs(3));
        assert!(model.is_compact());
    }

    #[test]
    fn open_is_never_compact() {
        assert!(!open().is_compact());
    }

    #[test]
    fn hover_area_compact_is_a_thin_strip_from_the_top_edge() {
        // Seule une souris poussée tout en haut de l'écran ouvre l'île, pas un passage sur les onglets.
        assert_eq!(IslandModel::default().hover_area(), Size2 { width: 100.0 + 2.0 * 20.0, height: 5.0 + 6.0 });
    }

    #[test]
    fn hover_area_pill_is_the_shape_and_the_gap() {
        let mut model = IslandModel::default();
        model.queue.enqueue(alert(), Instant::now());
        assert_eq!(model.hover_area(), Size2 { width: 190.0 + 100.0, height: 5.0 + 32.0 });
    }

    #[test]
    fn hover_area_open_adds_margin() {
        assert_eq!(open().hover_area(), Size2 { width: 345.0 + 2.0 * 8.0, height: 5.0 + 174.0 + 8.0 });
    }

    #[test]
    fn open_shape_uses_open_size() {
        assert_eq!(open().shape(), IslandShape { width: 345.0, height: 174.0, radius: 34.0 });
    }

    #[test]
    fn setters_report_changes() {
        let mut model = IslandModel::default();
        let music = activity("music");
        assert!(model.set_state(IslandState::Open));
        assert!(!model.set_state(IslandState::Open));
        assert!(model.set_background(Some(music.clone())));
        assert!(!model.set_background(Some(music)));
        assert!(model.set_background(None));
    }
}
