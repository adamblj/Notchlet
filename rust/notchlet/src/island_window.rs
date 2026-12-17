//! Pilote la fenêtre de l'île : ressorts de la forme, survol, clics au travers, plein écran.

use std::cell::RefCell;
use std::rc::Rc;
use std::time::{Duration, Instant};

use notchlet_core::activity::Activity;
use notchlet_core::fullscreen::should_hide_island;
use notchlet_core::hover_timer::HoverTimer;
use notchlet_core::island::{IslandModel, IslandState, OPEN_HEIGHT};
use notchlet_core::settings::AppSettings;
use notchlet_core::spring::Spring;
use slint::winit_030::WinitWindowAccessor;
use slint::{ComponentHandle, PhysicalPosition, Timer, TimerMode};

use crate::IslandWindow;
use crate::win32;

/// Largeur de la fenêtre, en pixels logiques (`width` dans island.slint).
const WINDOW_WIDTH: f64 = 420.0;
// Marge du contenu ouvert, en haut comme en bas (`open-margin` dans island.slint).
const OPEN_MARGIN: f64 = 12.0;
// Durée du fondu en plein écran (`animate opacity` dans island.slint).
const FADE: Duration = Duration::from_millis(250);

pub struct Island {
    ui: slint::Weak<IslandWindow>,
    pub model: IslandModel,
    settings: Rc<RefCell<AppSettings>>,
    hover: HoverTimer,
    width: Spring,
    height: Spring,
    radius: Spring,
    last_frame: Option<Instant>,
    was_open: bool,
    open_layer_height: f64,
    hidden: bool,
    // Aperçu rapide : l'île reste ouverte jusque-là, même sans survol.
    peek_end: Option<Instant>,
    // Un glissement sur la barre tient l'île ouverte, même si la souris en sort.
    pub keep_open: bool,
    next_slow_check: Instant,
    /// Styles appliqués à la fenêtre : `None` tant qu'ils ne l'ont pas été (après chaque `show`).
    click_through: Option<bool>,
    // Les ressorts avancent juste avant chaque image affichée, au rythme de l'écran.
    animating: bool,
}

impl Island {
    /// Prépare l'île et lance le suivi de la souris. `this` est gardé par les minuteurs.
    pub fn start(ui: &IslandWindow, settings: Rc<RefCell<AppSettings>>) -> Rc<RefCell<Island>> {
        let model = IslandModel::default();
        let shape = model.shape();
        let mut springs = [Spring::default(), Spring::default(), Spring::default()];
        for (spring, value) in springs.iter_mut().zip([shape.width, shape.height, shape.radius]) {
            spring.snap_to(value);
        }
        let [width, height, radius] = springs;
        let island = Rc::new(RefCell::new(Island {
            ui: ui.as_weak(),
            model,
            settings,
            hover: HoverTimer::default(),
            width,
            height,
            radius,
            last_frame: None,
            was_open: false,
            open_layer_height: OPEN_HEIGHT - 2.0 * OPEN_MARGIN,
            hidden: false,
            peek_end: None,
            keep_open: false,
            next_slow_check: Instant::now(),
            click_through: None,
            animating: false,
        }));
        island.borrow().apply_frame();

        // Un pas de ressort par image, comme CompositionTarget.Rendering en C# : un minuteur à part ne
        // tombe pas en même temps que l'écran et l'animation saccade.
        let weak = Rc::downgrade(&island);
        let _ = ui.window().set_rendering_notifier(move |state, _| {
            if !matches!(state, slint::RenderingState::BeforeRendering) {
                return;
            }
            let Some(island) = weak.upgrade() else { return };
            // Déjà emprunté (rendu pendant un autre traitement) : on réessaie à l'image suivante.
            match island.try_borrow_mut() {
                Ok(mut island) => island.frame(),
                Err(_) => {
                    if let Some(ui) = island.borrow().ui.upgrade() {
                        ui.window().request_redraw();
                    }
                }
            }
        });

        let mouse_timer = Timer::default();
        let weak = Rc::downgrade(&island);
        mouse_timer.start(TimerMode::Repeated, Duration::from_millis(50), move || {
            if let Some(island) = weak.upgrade() {
                Island::tick(&island);
            }
        });
        // Le minuteur vit aussi longtemps que l'app.
        std::mem::forget(mouse_timer);
        island
    }

    /// Toutes les 50 ms : plein écran, place à l'écran, survol, heure.
    fn tick(this: &Rc<RefCell<Island>>) {
        let mut island = this.borrow_mut();
        let Some(ui) = island.ui.upgrade() else { return };
        let now = Instant::now();

        if now >= island.next_slow_check {
            island.next_slow_check = now + Duration::from_secs(1);
            island.check_fullscreen(&ui);
            place_on_primary_screen(&ui);
        }
        if island.hidden {
            return;
        }
        let mut changed = island.model.queue.update(now);

        let cursor = cursor_in_window(&ui);
        let area = island.model.hover_area();
        let is_open = island.model.state() == IslandState::Open;
        // Le bas de la zone est inclus : avec une bande de 6 de haut, chaque unité compte.
        let left = (WINDOW_WIDTH - area.width) / 2.0;
        let inside = is_open && island.keep_open
            || cursor.is_some_and(|(x, y)| (left..=left + area.width).contains(&x) && (0.0..=area.height).contains(&y));
        if is_open {
            if inside {
                island.peek_end = None;
            } else if island.peek_end.is_none_or(|end| now >= end) {
                island.peek_end = None;
                changed |= island.model.set_state(IslandState::Closed);
            }
        } else {
            let delay = Duration::from_secs_f64(island.settings.borrow().hover_delay_seconds.max(0.0));
            if island.hover.update(inside, now, delay) {
                changed |= island.model.set_state(IslandState::Open);
            }
        }
        if changed {
            island.on_model_changed();
        }

        // Ouverte, seule l'île reçoit les clics : autour, ils traversent la fenêtre.
        let over_island = island.model.state() == IslandState::Open && cursor.is_some_and(|(x, y)| island.covers(x, y));
        island.set_click_through(&ui, !over_island);

        if island.model.state() == IslandState::Open {
            // Seulement quand l'heure change : sinon la fenêtre se redessinerait toutes les 50 ms.
            let (time, date) = win32::local_time_and_date();
            if ui.get_time_text() != time || ui.get_date_text() != date {
                ui.set_time_text(time.into());
                ui.set_date_text(date.into());
            }
        }
    }

    /// À rappeler après chaque changement du modèle : nouvelles cibles pour les ressorts.
    pub fn on_model_changed(&mut self) {
        let Some(ui) = self.ui.upgrade() else { return };
        let shape = self.model.shape();
        let animations = win32::animations_enabled();
        // L'île grandit avec un rebond et rentre sans ; aucun rebond si Windows réduit les animations.
        let (response, damping) = if !animations {
            (0.25, 1.0)
        } else if shape.height > self.height.value() {
            (0.5, 0.7)
        } else {
            (0.35, 1.0)
        };
        for spring in [&mut self.width, &mut self.height, &mut self.radius] {
            spring.configure(response, damping);
        }
        self.width.target = shape.width;
        self.height.target = shape.height;
        self.radius.target = shape.radius;

        let is_open = self.model.state() == IslandState::Open;
        // Le contenu ouvert suit la hauteur de l'île, même marge en bas qu'en haut. Il grandit tout
        // de suite mais ne rapetisse pas : la découpe à la forme de l'île cache le reste.
        let layer_height = shape.height - 2.0 * OPEN_MARGIN;
        if is_open && (!self.was_open || layer_height > self.open_layer_height) {
            self.open_layer_height = layer_height;
            ui.set_open_layer_height(layer_height as f32);
        }
        // La pilule n'a de contenu que pour une alerte : au repos, l'île n'est qu'un trait. Quand
        // l'alerte se termine, son contenu reste pendant que la pilule redevient un trait : il s'efface
        // avec la hauteur au lieu de disparaître d'un coup.
        let alert = match self.model.state() {
            IslandState::Open => false,
            _ if self.model.is_compact() => ui.get_shows_alert(),
            _ => self.model.displayed().is_some_and(|a| a.id().starts_with("battery.")),
        };
        ui.set_shows_alert(alert);
        ui.set_reduce_motion(!animations);
        ui.set_open(is_open);
        self.was_open = is_open;
        self.start_animation();
    }

    /// Ouvre l'île pendant `duration`, même sans survol (aperçu rapide).
    pub fn peek(this: &Rc<RefCell<Island>>, duration: Duration) {
        let mut island = this.borrow_mut();
        if island.hidden {
            return;
        }
        island.peek_end = Some(Instant::now() + duration);
        if island.model.set_state(IslandState::Open) {
            island.on_model_changed();
        }
    }

    /// Ferme l'île tout de suite ; elle ne se rouvre qu'après que la souris en est sortie.
    pub fn dismiss(this: &Rc<RefCell<Island>>) {
        let mut island = this.borrow_mut();
        island.peek_end = None;
        island.keep_open = false;
        island.hover.suspend_until_leave();
        if island.model.set_state(IslandState::Closed) {
            island.on_model_changed();
        }
    }

    /// Change le modèle (ligne de volume, hauteur du contenu) ; l'île suit avec son ressort.
    pub fn update_model(this: &Rc<RefCell<Island>>, change: impl FnOnce(&mut IslandModel) -> bool) {
        let mut island = this.borrow_mut();
        if change(&mut island.model) {
            island.on_model_changed();
        }
    }

    /// Activité brève (alerte de batterie) : affichée dans la pilule, après celles déjà en file.
    pub fn enqueue(this: &Rc<RefCell<Island>>, activity: Rc<dyn Activity>) {
        let mut island = this.borrow_mut();
        if island.model.queue.enqueue(activity, Instant::now()) {
            island.on_model_changed();
        }
    }

    /// Activité de fond (la musique), ou aucune.
    pub fn set_background(this: &Rc<RefCell<Island>>, activity: Option<Rc<dyn Activity>>) {
        let mut island = this.borrow_mut();
        if island.model.set_background(activity) {
            island.on_model_changed();
        }
    }

    pub fn is_open(&self) -> bool {
        self.model.state() == IslandState::Open
    }

    fn start_animation(&mut self) {
        if !self.animating {
            self.animating = true;
            self.last_frame = None;
        }
        if let Some(ui) = self.ui.upgrade() {
            ui.window().request_redraw();
        }
    }

    fn frame(&mut self) {
        if !self.animating {
            return;
        }
        let now = Instant::now();
        // Le premier pas, ou un pas après une pause, reste court pour éviter un saut.
        // Une image en retard (souvent la première après un repos, ~30 ms) ralentit un instant
        // l'animation au lieu de la faire sauter.
        let dt = self.last_frame.map_or(1.0 / 60.0, |last| (now - last).as_secs_f64().min(1.0 / 50.0));
        self.last_frame = Some(now);
        if dt <= 0.0 {
            return;
        }
        for spring in [&mut self.width, &mut self.height, &mut self.radius] {
            spring.step(dt);
        }
        self.apply_frame();
        if self.width.is_settled() && self.height.is_settled() && self.radius.is_settled() {
            self.animating = false;
        } else if let Some(ui) = self.ui.upgrade() {
            ui.window().request_redraw();
        }
    }

    fn apply_frame(&self) {
        let Some(ui) = self.ui.upgrade() else { return };
        ui.set_island_width(self.width.value() as f32);
        ui.set_island_height(self.height.value() as f32);
        ui.set_island_radius(self.radius.value() as f32);
    }

    /// Le point (en pixels logiques de la fenêtre) est sur l'île dessinée.
    fn covers(&self, x: f64, y: f64) -> bool {
        let (w, h) = (self.width.value(), self.height.value());
        let left = (WINDOW_WIDTH - w) / 2.0;
        let top = notchlet_core::island::FLOATING_GAP;
        (left..=left + w).contains(&x) && (top..=top + h).contains(&y)
    }

    fn set_click_through(&mut self, ui: &IslandWindow, click_through: bool) {
        if self.click_through == Some(click_through) {
            return;
        }
        if let Some(hwnd) = win32::hwnd(ui.window()) {
            win32::set_island_styles(hwnd, click_through);
            self.click_through = Some(click_through);
        }
    }

    /// Cache l'île pendant une vidéo, un jeu ou une présentation en plein écran.
    fn check_fullscreen(&mut self, ui: &IslandWindow) {
        let Some(state) = win32::notification_state() else { return };
        let hide = should_hide_island(state);
        if hide && !self.hidden {
            self.hidden = true;
            self.peek_end = None;
            self.model.set_state(IslandState::Closed);
            ui.set_open(false);
            ui.set_faded(true);
            self.set_click_through(ui, true);
            // La fenêtre ne reste pas au-dessus du plein écran : on la cache une fois le fondu fini.
            let weak = ui.as_weak();
            Timer::single_shot(FADE, move || {
                if let Some(ui) = weak.upgrade().filter(|ui| ui.get_faded()) {
                    let _ = ui.hide();
                }
            });
        } else if !hide && self.hidden {
            self.hidden = false;
            let _ = ui.show();
            ui.set_faded(false);
            // winit a réécrit les styles en montrant la fenêtre.
            self.click_through = None;
        }
    }
}

/// Centrée en haut de l'écran principal ; suit les changements d'écran et de résolution.
fn place_on_primary_screen(ui: &IslandWindow) {
    let Some(Some(monitor)) = ui.window().with_winit_window(|w| w.primary_monitor()) else { return };
    let (origin, size) = (monitor.position(), monitor.size());
    let width = (WINDOW_WIDTH * ui.window().scale_factor() as f64).round() as i32;
    let position = PhysicalPosition::new(origin.x + (size.width as i32 - width) / 2, origin.y);
    if ui.window().position() != position {
        ui.window().set_position(position);
    }
}

/// Curseur en pixels logiques, relatif au coin de la fenêtre.
fn cursor_in_window(ui: &IslandWindow) -> Option<(f64, f64)> {
    let (x, y) = win32::cursor_position()?;
    let origin = ui.window().position();
    let scale = ui.window().scale_factor() as f64;
    Some(((x - origin.x) as f64 / scale, (y - origin.y) as f64 / scale))
}
