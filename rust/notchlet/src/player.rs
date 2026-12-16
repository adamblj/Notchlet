//! Lecteur de l'île : relie les médias de Windows (media.rs) à la vue Slint `Player`, à l'île
//! (activité de fond, aperçu rapide) et à l'égaliseur.

use std::cell::RefCell;
use std::rc::Rc;
use std::time::{Duration, Instant};

use notchlet_core::activity::Activity;
use notchlet_core::audio::{normalized_level, push_level};
use notchlet_core::playback_progress::{format_remaining, format_time};
use notchlet_core::settings::AppSettings;
use notchlet_core::smooth_progress::SmoothProgress;
use notchlet_core::audio::split_output_label;
use slint::{Color, ComponentHandle, Image, Model, ModelRc, SharedString, Timer, TimerMode, VecModel};

use crate::audio_meter::AudioMeter;
use crate::audio_output;
use crate::island_window::Island;
use crate::media::{Command, Media, MediaState};
use crate::{IslandWindow, OutputChoice, Player as PlayerView, automation};

/// Activité de fond : un morceau est en cours. Au repos, l'île reste un trait, un peu plus long
/// que sans musique ; le lecteur s'affiche quand elle s'ouvre.
struct MusicActivity;

impl Activity for MusicActivity {
    fn id(&self) -> &str {
        "music"
    }
    fn display_duration(&self) -> Duration {
        Duration::from_secs(3)
    }
    fn closed_wing(&self) -> f64 {
        34.0
    }
}

// Gris neutre d'Apple (systemGray) quand il n'y a pas de couleur à montrer.
const NEUTRAL: Color = Color::from_rgb_u8(0x8e, 0x8e, 0x93);
// Un nouveau relevé du son toutes les 6 images (~0,1 s) ; les barres glissent vers lui entre-temps.
const FRAMES_PER_SAMPLE: u32 = 6;
// Lecteur sans la marge du haut (`player-height` dans island.slint) ; une pastille de sortie et
// son espace ; six pastilles au plus avant que la liste ne défile.
const PLAYER_HEIGHT: f64 = 134.0;
const OUTPUT_ROW_HEIGHT: f64 = 46.0;
const VISIBLE_OUTPUTS: usize = 6;

pub struct Player {
    ui: slint::Weak<IslandWindow>,
    island: Rc<RefCell<Island>>,
    settings: Rc<RefCell<AppSettings>>,
    media: Media,
    state: MediaState,
    music: Rc<dyn Activity>,
    // Image affichée : les évènements de lecture ne la renvoient pas à l'écran à chaque fois.
    shown_artwork: Option<*const u8>,
    smooth: SmoothProgress,
    dragged: Option<f64>,
    meter: AudioMeter,
    levels: [f64; 4],
    bars: [f64; 4],
    is_live: bool,
    frame: u32,
    started: Instant,
    timer: Timer,
    // Sorties affichées dans la liste, et la liste elle-même.
    outputs: Rc<VecModel<OutputChoice>>,
    shown_output_ids: Vec<String>,
    shows_outputs: bool,
    // Le volume glisse vers sa cible comme la progression (même lissage, même délai).
    smooth_volume: SmoothProgress,
    dragged_volume: Option<f64>,
}

thread_local! {
    // Le fil des médias ne peut pas tenir le lecteur : il le retrouve ici, sur le fil de l'interface.
    static PLAYER: RefCell<Option<Rc<RefCell<Player>>>> = const { RefCell::new(None) };
}

fn with_player(f: impl FnOnce(&Rc<RefCell<Player>>)) {
    PLAYER.with(|p| {
        if let Some(player) = p.borrow().as_ref() {
            f(player)
        }
    });
}

impl Player {
    pub fn start(ui: &IslandWindow, island: Rc<RefCell<Island>>, settings: Rc<RefCell<AppSettings>>) {
        let media = Media::start(|state, track_changed| {
            let _ = slint::invoke_from_event_loop(move || {
                with_player(|player| Player::on_media(player, state, track_changed));
            });
        });
        let player = Rc::new(RefCell::new(Player {
            ui: ui.as_weak(),
            island,
            settings,
            media,
            state: MediaState::default(),
            music: Rc::new(MusicActivity),
            shown_artwork: None,
            smooth: SmoothProgress::default(),
            dragged: None,
            meter: AudioMeter::default(),
            levels: [0.0; 4],
            bars: [0.0; 4],
            is_live: false,
            frame: 0,
            started: Instant::now(),
            timer: Timer::default(),
            outputs: Rc::new(VecModel::default()),
            shown_output_ids: Vec::new(),
            shows_outputs: false,
            smooth_volume: SmoothProgress::default(),
            dragged_volume: None,
        }));
        PLAYER.with(|p| *p.borrow_mut() = Some(player));

        let view = ui.global::<PlayerView>();
        view.on_play_pause(|| with_player(|p| p.borrow().media.send(Command::PlayPause)));
        view.on_next(|| with_player(|p| p.borrow().media.send(Command::Next)));
        view.on_previous(|| with_player(|p| p.borrow().media.send(Command::Previous)));
        view.on_scrub_to(|fraction| with_player(|p| p.borrow_mut().scrub_to(fraction as f64)));
        view.on_scrub_end(|| with_player(|p| p.borrow_mut().scrub_end()));
        view.on_clicked(|| with_player(Player::open_source));
        view.on_volume_toggled(|| with_player(Player::toggle_volume));
        view.on_volume_to(|level| with_player(|p| p.borrow_mut().volume_to(level as f64)));
        view.on_volume_end(|| with_player(|p| p.borrow_mut().volume_end()));
        view.on_outputs_toggled(|| with_player(|p| {
            let mut player = p.borrow_mut();
            let show = !player.shows_outputs;
            player.set_shows_outputs(show);
        }));
        view.on_output_chosen(|id| with_player(|p| p.borrow_mut().choose_output(&id)));
        ui.on_open_changed(|open| with_player(|p| Player::on_open_changed(p, open)));
        with_player(|p| view.set_outputs(ModelRc::from(p.borrow().outputs.clone())));
        // Casque branché ou débranché, île ouverte : l'icône et la liste suivent tout de suite.
        audio_output::start_watching(|| with_player(|p| p.borrow_mut().on_outputs_changed()));
    }

    fn on_media(this: &Rc<RefCell<Player>>, state: MediaState, track_changed: bool) {
        let mut player = this.borrow_mut();
        let Some(ui) = player.ui.upgrade() else { return };
        player.state = state;
        player.refresh_view(&ui);

        let has_track = player.state.track.is_some();
        ui.set_has_track(has_track);
        ui.set_backdrop_music(has_track);
        let accent = player.state.track.as_ref().and_then(|t| t.accent);
        ui.set_backdrop_color(accent.map_or(NEUTRAL, |(r, g, b)| Color::from_rgb_u8(r, g, b)));

        let island = player.island.clone();
        let background = has_track.then(|| player.music.clone());
        let (peek, seconds) = {
            let settings = player.settings.borrow();
            (settings.quick_peek_enabled, settings.quick_peek_seconds)
        };
        player.refresh_timer();
        drop(player);
        Island::set_background(&island, background);
        // La ligne de volume appartient au lecteur : sans morceau, l'île reprend sa taille normale.
        if !has_track {
            this.borrow_mut().set_shows_volume(false);
        }
        // Aperçu rapide : l'île s'ouvre quelques secondes quand le morceau change.
        if track_changed && peek && !island.borrow().is_open() {
            Island::peek(&island, Duration::from_secs_f64(seconds.max(0.0)));
        }
    }

    /// Titre, pochette, commandes et couleur de l'égaliseur ; la progression suit à chaque image.
    fn refresh_view(&mut self, ui: &IslandWindow) {
        let view = ui.global::<PlayerView>();
        let track = self.state.track.as_ref();
        view.set_title(track.map(|t| t.title.as_str()).unwrap_or_default().into());
        view.set_artist(track.map(|t| t.artist.as_str()).unwrap_or_default().into());
        let artwork = track.and_then(|t| t.artwork.as_ref());
        let key = artwork.map(|a| a.image.as_bytes().as_ptr());
        if key != self.shown_artwork {
            self.shown_artwork = key;
            view.set_has_artwork(artwork.is_some());
            view.set_artwork_on_tile(artwork.is_some_and(|a| a.on_light_tile));
            view.set_artwork(artwork.map(|a| Image::from_rgba8(a.image.clone())).unwrap_or_default());
            view.set_artwork_gray(artwork.map(|a| Image::from_rgba8(a.gray.clone())).unwrap_or_default());
        }
        view.set_playing(self.state.is_playing());
        view.set_can_skip_next(self.state.can_skip_next);
        view.set_can_skip_previous(self.state.can_skip_previous);
        // L'égaliseur prend la couleur de la pochette ; la barre reste blanche : la couleur ne veut
        // dire qu'une chose, « ce morceau ».
        let accent = track.and_then(|t| t.accent);
        view.set_accent(accent.map_or(Color::from_rgb_u8(255, 255, 255), |(r, g, b)| Color::from_rgb_u8(r, g, b)));
        if !self.state.is_playing() {
            self.levels = [0.0; 4];
        }
        self.refresh_progress(ui);
        self.refresh_bars(ui);
    }

    /// La barre avance à chaque image et l'égaliseur bouge, seulement île ouverte sur le lecteur.
    fn refresh_timer(&mut self) {
        let Some(ui) = self.ui.upgrade() else { return };
        let active = ui.get_open() && self.state.track.is_some();
        if active == self.timer.running() {
            return;
        }
        if !active {
            self.timer.stop();
            return;
        }
        // À chaque ouverture, on reprend la sortie audio par défaut : elle a pu changer.
        self.meter.reset();
        self.refresh_progress(&ui);
        self.timer.start(TimerMode::Repeated, Duration::from_millis(16), || {
            with_player(|p| p.borrow_mut().on_frame());
        });
    }

    /// Ouverture ou fermeture. À la fermeture, ligne de volume et liste se replient (le modèle de
    /// l'île les a déjà oubliées) ; à l'ouverture, la sortie a pu changer (casque branché…).
    fn on_open_changed(this: &Rc<RefCell<Player>>, open: bool) {
        let mut player = this.borrow_mut();
        if open {
            player.refresh_output();
        } else if let Some(ui) = player.ui.upgrade() {
            let view = ui.global::<PlayerView>();
            view.set_shows_volume(false);
            view.set_shows_outputs(false);
            player.shows_outputs = false;
            player.dragged_volume = None;
        }
        player.refresh_timer();
    }

    fn toggle_volume(this: &Rc<RefCell<Player>>) {
        let mut player = this.borrow_mut();
        if player.state.track.is_some() {
            let show = !player.island.borrow().model.shows_volume();
            player.set_shows_volume(show);
        }
    }

    /// Ligne de volume affichée ou non (l'île grandit d'autant) ; repliée, elle referme aussi la
    /// liste des sorties.
    fn set_shows_volume(&mut self, show: bool) {
        let Some(ui) = self.ui.upgrade() else { return };
        Island::update_model(&self.island, |m| m.set_shows_volume(show));
        ui.global::<PlayerView>().set_shows_volume(show);
        if show {
            self.refresh_output();
        } else {
            self.set_shows_outputs(false);
        }
    }

    /// Le lecteur laisse la place à la liste des sorties ; le cadre commun et l'île prennent la
    /// hauteur de la liste. Retour à l'inverse.
    fn set_shows_outputs(&mut self, show: bool) {
        if show == self.shows_outputs {
            return;
        }
        let Some(ui) = self.ui.upgrade() else { return };
        if show {
            // Liste à jour avant de l'afficher ; plus aucune sortie : rien à montrer.
            self.refresh_output();
            if self.shown_output_ids.is_empty() {
                return;
            }
        }
        self.shows_outputs = show;
        ui.global::<PlayerView>().set_shows_outputs(show);
        self.resize_for_outputs();
    }

    /// Hauteur de la liste (six pastilles au plus), et l'écart avec le lecteur que l'île rattrape.
    fn resize_for_outputs(&self) {
        let Some(ui) = self.ui.upgrade() else { return };
        // + 2 : marge du haut de la liste (place pour une pastille qui grossit).
        let list = self.shown_output_ids.len().min(VISIBLE_OUTPUTS) as f64 * OUTPUT_ROW_HEIGHT + 2.0;
        ui.global::<PlayerView>().set_list_height(list as f32);
        let delta = if self.shows_outputs { list - PLAYER_HEIGHT } else { 0.0 };
        Island::update_model(&self.island, |m| m.set_content_height_delta(delta));
    }

    /// Icône de la sortie en cours, bouton de sortie s'il y a le choix, liste à jour, et niveau.
    fn refresh_output(&mut self) {
        let Some(ui) = self.ui.upgrade() else { return };
        let view = ui.global::<PlayerView>();
        let devices = audio_output::devices();
        let current = audio_output::default_device_id();
        let is_current = |id: &str| current.as_deref() == Some(id);
        view.set_headphones(devices.iter().any(|d| is_current(&d.id) && d.is_headphones));
        // Même avec une seule sortie, la liste montre laquelle joue.
        view.set_can_choose_output(!devices.is_empty());

        let ids: Vec<String> = devices.iter().map(|d| d.id.clone()).collect();
        if ids == self.shown_output_ids {
            // Mêmes sorties qu'affichées (on vient d'en choisir une) : seule la coche bouge, les
            // pastilles restent en place avec leur lumière.
            for (i, device) in devices.iter().enumerate() {
                if let Some(mut row) = self.outputs.row_data(i)
                    && row.current != is_current(&device.id)
                {
                    row.current = !row.current;
                    self.outputs.set_row_data(i, row);
                }
            }
        } else {
            let rows = devices.iter().map(|d| {
                let (title, detail) = split_output_label(&d.name);
                OutputChoice {
                    id: d.id.as_str().into(),
                    title: title.into(),
                    detail: detail.unwrap_or_default().into(),
                    headphones: d.is_headphones,
                    current: is_current(&d.id),
                }
            });
            self.outputs.set_vec(rows.collect::<Vec<_>>());
            self.shown_output_ids = ids;
        }

        // Plus aucune sortie : plus rien à montrer. Une de plus ou de moins pendant que la liste est
        // là : le cadre et l'île suivent.
        if devices.is_empty() {
            self.set_shows_outputs(false);
        } else {
            self.resize_for_outputs();
        }
        self.refresh_volume(&ui);
    }

    /// Suit aussi les touches de volume du clavier, sauf pendant qu'on glisse la barre.
    fn refresh_volume(&mut self, ui: &IslandWindow) {
        let level = audio_output::volume().unwrap_or(0.0);
        self.smooth_volume.update(level, self.dragged_volume, Instant::now());
        ui.global::<PlayerView>().set_volume(self.smooth_volume.shown() as f32);
    }

    // Le volume change pendant le glissement, pour entendre le résultat.
    fn volume_to(&mut self, level: f64) {
        if audio_output::volume().is_none() {
            return;
        }
        self.dragged_volume = Some(level);
        self.island.borrow_mut().keep_open = true;
        audio_output::set_volume(level);
        if let Some(ui) = self.ui.upgrade() {
            self.refresh_volume(&ui);
        }
    }

    fn volume_end(&mut self) {
        self.dragged_volume = None;
        self.island.borrow_mut().keep_open = false;
    }

    /// Choisir une sortie en fait celle de Windows ; la liste reste là et la coche passe dessus. On
    /// revient au lecteur avec le bouton de sortie, ou en quittant l'île.
    fn choose_output(&mut self, id: &str) {
        if audio_output::set_default(id) {
            self.on_outputs_changed();
        }
    }

    /// Sortie branchée, débranchée ou choisie : le niveau se lit sur la nouvelle, l'icône et la
    /// liste suivent si l'île est ouverte.
    fn on_outputs_changed(&mut self) {
        self.meter.reset();
        if self.ui.upgrade().is_some_and(|ui| ui.get_open()) {
            self.refresh_output();
        }
    }

    fn on_frame(&mut self) {
        let Some(ui) = self.ui.upgrade() else { return };
        self.refresh_progress(&ui);
        if ui.global::<PlayerView>().get_shows_volume() {
            self.refresh_volume(&ui);
        }
        if self.state.is_playing() {
            if self.frame.is_multiple_of(FRAMES_PER_SAMPLE) {
                let peak = self.meter.read_peak();
                self.is_live = peak.is_some();
                push_level(&mut self.levels, normalized_level(peak.unwrap_or(0.0) as f64));
            }
            // Les barres font la moitié du chemin toutes les deux images (~30 par seconde).
            if self.frame.is_multiple_of(2) {
                for (bar, level) in self.bars.iter_mut().zip(self.levels) {
                    *bar += (level - *bar) * 0.5;
                }
            }
            self.frame = self.frame.wrapping_add(1);
        }
        self.refresh_bars(&ui);
    }

    fn refresh_bars(&self, ui: &IslandWindow) {
        let t = self.started.elapsed().as_secs_f64();
        let playing = self.state.is_playing();
        let height = |i: usize| {
            if !playing {
                3.0
            } else if self.is_live {
                3.0 + 13.0 * self.bars[i]
            } else {
                // Sortie audio illisible : un égaliseur animé.
                4.0 + 10.0 * (t * 6.0 + i as f64 * 1.3).sin().abs()
            }
        } as f32;
        let view = ui.global::<PlayerView>();
        view.set_bar0(height(0));
        view.set_bar1(height(1));
        view.set_bar2(height(2));
        view.set_bar3(height(3));
    }

    fn refresh_progress(&mut self, ui: &IslandWindow) {
        let view = ui.global::<PlayerView>();
        // Flux en direct ou durée inconnue : barre vide et tirets, comme sur iPhone.
        let Some(progress) = self.state.progress.as_ref().filter(|p| !p.duration.is_zero()) else {
            view.set_progress(0.0);
            set_text(|| view.get_elapsed_text(), |s| view.set_elapsed_text(s), "–:––");
            set_text(|| view.get_remaining_text(), |s| view.set_remaining_text(s), "––:––");
            return;
        };
        // Pendant un clic ou un glissement, la barre et les temps suivent la souris ; la barre
        // glisse vers sa cible, les temps affichent directement la position visée.
        let now = Instant::now();
        let fraction = self.smooth.update(progress.fraction(now), self.dragged, now);
        let position = progress.duration.mul_f64(fraction);
        view.set_progress(self.smooth.shown() as f32);
        set_text(|| view.get_elapsed_text(), |s| view.set_elapsed_text(s), &format_time(position));
        set_text(
            || view.get_remaining_text(),
            |s| view.set_remaining_text(s),
            &format_remaining(progress.duration.saturating_sub(position)),
        );
    }

    // Curseur : la position ne part au lecteur qu'au relâchement, pas à chaque mouvement.
    fn scrub_to(&mut self, fraction: f64) {
        if self.state.progress.as_ref().is_none_or(|p| p.duration.is_zero()) {
            return;
        }
        self.dragged = Some(fraction);
        self.island.borrow_mut().keep_open = true;
        if let Some(ui) = self.ui.upgrade() {
            self.refresh_progress(&ui);
        }
    }

    fn scrub_end(&mut self) {
        self.island.borrow_mut().keep_open = false;
        let Some(fraction) = self.dragged.take() else { return };
        let Some(progress) = self.state.progress.as_mut() else { return };
        let now = Instant::now();
        self.smooth.seeked(fraction, now);
        // La nouvelle position s'affiche tout de suite : sans ça, la barre revient un instant en
        // arrière en attendant que l'app la confirme.
        progress.position = progress.duration.mul_f64(fraction);
        progress.updated_at = now;
        self.media.send(Command::Seek(progress.position));
        if let Some(ui) = self.ui.upgrade() {
            self.refresh_progress(&ui);
        }
    }

    /// Comme sur iPhone : un clic sur le lecteur ouvre l'app (ou l'onglet) qui joue, et l'île se referme.
    fn open_source(this: &Rc<RefCell<Player>>) {
        let player = this.borrow();
        let Some(track) = &player.state.track else { return };
        automation::show_source(track.source_app_id.clone(), track.title.clone());
        let island = player.island.clone();
        drop(player);
        Island::dismiss(&island);
    }
}

/// Le texte ne change que s'il est différent : sinon la fenêtre se redessinerait à chaque image.
fn set_text(get: impl Fn() -> SharedString, set: impl Fn(SharedString), text: &str) {
    if get() != text {
        set(text.into());
    }
}

