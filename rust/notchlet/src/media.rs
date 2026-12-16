//! Suit le média en cours de Windows : toute app qui publie ses médias (Spotify, navigateurs,
//! lecteurs…) apparaît ici, comme dans le panneau de volume de Windows. Tout se passe sur un fil
//! à part (Windows y répond en bloquant) ; chaque changement est renvoyé à l'interface.

use std::collections::HashMap;
use std::sync::mpsc::{self, Receiver, RecvTimeoutError, Sender};
use std::time::{Duration, Instant, SystemTime, UNIX_EPOCH};

use notchlet_core::artwork_accent::accent_from_pixels;
use notchlet_core::playback_progress::PlaybackProgress;
use notchlet_core::site_icon::{
    favicon_url, is_browser, is_opaque_tile, looks_like_app_logo, looks_like_domain, site_name, visible_bounds,
};
use slint::{Rgba8Pixel, SharedPixelBuffer};
use windows::Foundation::{DateTime, TypedEventHandler, Uri};
use windows::Graphics::Imaging::{
    BitmapAlphaMode, BitmapDecoder, BitmapInterpolationMode, BitmapPixelFormat, BitmapTransform, ColorManagementMode,
    ExifOrientationMode,
};
use windows::Media::Control::{
    GlobalSystemMediaTransportControlsSession as Session, GlobalSystemMediaTransportControlsSessionManager as Manager,
    GlobalSystemMediaTransportControlsSessionPlaybackStatus as Status,
};
use windows::Storage::Streams::{IRandomAccessStream, InMemoryRandomAccessStream};
use windows::Web::Http::HttpClient;
use windows::Win32::UI::Accessibility::IUIAutomation;
use windows::core::{HSTRING, Interface, Result};

use crate::automation;

/// Image affichée sur la pochette, avec sa copie grise pour la pause.
#[derive(Clone)]
pub struct Artwork {
    pub image: SharedPixelBuffer<Rgba8Pixel>,
    pub gray: SharedPixelBuffer<Rgba8Pixel>,
    /// Logo de site : affiché en petit au centre d'un carré clair, comme une icône d'app.
    pub on_light_tile: bool,
}

/// Morceau en cours. `accent` : couleur la plus présente de l'image (égaliseur, fond de l'île).
#[derive(Clone)]
pub struct Track {
    pub title: String,
    pub artist: String,
    pub artwork: Option<Artwork>,
    pub source_app_id: String,
    pub accent: Option<(u8, u8, u8)>,
}

#[derive(Clone, Default)]
pub struct MediaState {
    pub track: Option<Track>,
    pub progress: Option<PlaybackProgress>,
    /// L'app accepte « suivant » / « précédent » (une vidéo seule dans un navigateur, non).
    pub can_skip_next: bool,
    pub can_skip_previous: bool,
}

impl MediaState {
    pub fn is_playing(&self) -> bool {
        self.progress.as_ref().is_some_and(|p| p.is_playing)
    }
}

pub enum Command {
    PlayPause,
    Next,
    Previous,
    Seek(Duration),
}

enum Message {
    Session,
    Properties,
    Playback,
    Command(Command),
}

/// Le fil des médias. `on_change(état, nouveau_morceau)` est appelé sur ce fil à chaque changement ;
/// `nouveau_morceau` est faux au démarrage de l'app.
pub struct Media {
    sender: Sender<Message>,
}

impl Media {
    pub fn start(on_change: impl Fn(MediaState, bool) + Send + 'static) -> Media {
        let (sender, receiver) = mpsc::channel();
        let events = sender.clone();
        std::thread::spawn(move || run(events, receiver, on_change));
        Media { sender }
    }

    pub fn send(&self, command: Command) {
        let _ = self.sender.send(Message::Command(command));
    }
}

// Entre deux vidéos, le navigateur n'a plus de titre un instant : on garde le morceau affiché
// 3 secondes avant de conclure qu'il n'y a plus de musique.
const TRACK_GRACE: Duration = Duration::from_secs(3);
// Nouvelles recherches du site qui joue, une par seconde, quand sa fenêtre n'est pas encore trouvée.
const SITE_RETRIES: u8 = 5;

struct Worker {
    events: Sender<Message>,
    manager: Manager,
    session: Option<(Session, [i64; 3])>,
    state: MediaState,
    track_key: Option<String>,
    has_loaded_once: bool,
    missing_since: Option<Instant>,
    // Windows a désigné un autre média : on ne le suit qu'à cette heure-là, sauf s'il joue.
    switch_at: Option<Instant>,
    // Site introuvable pour l'instant : nouvelle recherche à cette heure-là, et essais restants.
    site_retry: Option<Instant>,
    site_retries_left: u8,
    site_retry_title: String,
    automation: Option<IUIAutomation>,
    http: Option<HttpClient>,
    // Logo déjà téléchargé pour chaque domaine (`None` : pas de logo trouvé).
    icons: HashMap<String, Option<Bitmap>>,
    // Titre et empreinte de la dernière miniature reçue de Windows.
    last_thumbnail: Option<(String, u64)>,
}

fn run(events: Sender<Message>, receiver: Receiver<Message>, on_change: impl Fn(MediaState, bool)) {
    // Ouvre aussi COM sur ce fil, avant les appels aux médias.
    let automation = automation::open().ok();
    // Service média indisponible : l'île reste sans musique.
    let Ok(manager) = Manager::RequestAsync().and_then(|op| op.join()) else { return };
    let tx = events.clone();
    let _ = manager.CurrentSessionChanged(&TypedEventHandler::new(move |_, _| {
        let _ = tx.send(Message::Session);
        Ok(())
    }));
    let mut worker = Worker {
        events,
        manager,
        session: None,
        state: MediaState::default(),
        track_key: None,
        has_loaded_once: false,
        missing_since: None,
        switch_at: None,
        site_retry: None,
        site_retries_left: 0,
        site_retry_title: String::new(),
        automation,
        http: None,
        icons: HashMap::new(),
        last_thumbnail: None,
    };
    worker.attach_current_session();
    worker.refresh_track(&on_change);

    loop {
        let deadline = [worker.missing_since.map(|since| since + TRACK_GRACE), worker.switch_at, worker.site_retry].into_iter().flatten().min();
        let first = match deadline {
            Some(deadline) => match receiver.recv_timeout(deadline.saturating_duration_since(Instant::now())) {
                Ok(message) => Some(message),
                Err(RecvTimeoutError::Timeout) => None,
                Err(RecvTimeoutError::Disconnected) => return,
            },
            None => match receiver.recv() {
                Ok(message) => Some(message),
                Err(_) => return,
            },
        };
        // Windows envoie souvent plusieurs évènements d'un coup : un seul rafraîchissement pour tous.
        let (mut session, mut track, mut playback) = (false, false, false);
        for message in first.into_iter().chain(receiver.try_iter()) {
            match message {
                Message::Session => session = true,
                Message::Properties => track = true,
                Message::Playback => playback = true,
                Message::Command(command) => worker.run_command(command),
            }
        }
        let now = Instant::now();
        // Fin du délai de grâce : on regarde de nouveau s'il y a un morceau.
        track |= worker.missing_since.is_some_and(|since| now >= since + TRACK_GRACE);
        if worker.site_retry.is_some_and(|at| now >= at) {
            worker.site_retry = None;
            track = true;
        }
        // Entre deux vidéos d'une playlist, Windows désigne un instant un autre média (un onglet en
        // pause) : on garde le média suivi 3 secondes, sauf si le nouveau joue déjà.
        if session && worker.session.is_some() && !worker.current_is_playing() {
            worker.switch_at.get_or_insert(now + TRACK_GRACE);
            session = false;
        }
        if worker.switch_at.is_some_and(|at| now >= at) {
            worker.switch_at = None;
            // Le média suivi a repris (la vidéo suivante joue) et l'autre non : on le garde.
            session = !worker.attached_is_playing() || worker.current_is_playing();
        }
        if session {
            worker.attach_current_session();
        }
        if session || track {
            worker.refresh_track(&on_change);
        } else if playback {
            worker.refresh_playback();
            on_change(worker.state.clone(), false);
        }
    }
}

impl Worker {
    fn current_is_playing(&self) -> bool {
        self.manager.GetCurrentSession().is_ok_and(|s| is_playing(&s))
    }

    fn attached_is_playing(&self) -> bool {
        self.session.as_ref().is_some_and(|(s, _)| is_playing(s))
    }

    fn attach_current_session(&mut self) {
        if let Some((session, [a, b, c])) = self.session.take() {
            let _ = session.RemoveMediaPropertiesChanged(a);
            let _ = session.RemovePlaybackInfoChanged(b);
            let _ = session.RemoveTimelinePropertiesChanged(c);
        }
        let Ok(session) = self.manager.GetCurrentSession() else { return };
        let tokens = [
            session.MediaPropertiesChanged(&notify(&self.events, || Message::Properties)),
            session.PlaybackInfoChanged(&notify(&self.events, || Message::Playback)),
            session.TimelinePropertiesChanged(&notify(&self.events, || Message::Playback)),
        ];
        self.session = Some((session, tokens.map(|t| t.unwrap_or_default())));
    }

    fn refresh_track(&mut self, on_change: &impl Fn(MediaState, bool)) {
        // L'app vient de se fermer : on considère qu'il n'y a plus de morceau.
        let track = self.session.as_ref().map(|(s, _)| s.clone()).and_then(|s| self.load_track(&s).ok().flatten());
        let now = Instant::now();
        if track.is_none() && self.state.track.is_some() {
            let since = *self.missing_since.get_or_insert(now);
            if now - since < TRACK_GRACE {
                return;
            }
        }
        self.missing_since = None;

        let key = track.as_ref().map(|t| format!("{}\n{}\n{}", t.source_app_id, t.title, t.artist));
        let is_new_track = key.is_some() && key != self.track_key;
        self.track_key = key;
        self.state.track = track;
        self.refresh_playback();
        on_change(self.state.clone(), is_new_track && self.has_loaded_once);
        self.has_loaded_once = true;
    }

    fn load_track(&mut self, session: &Session) -> Result<Option<Track>> {
        let props = session.TryGetMediaPropertiesAsync()?.join()?;
        let title = props.Title()?.to_string();
        if title.trim().is_empty() {
            return Ok(None);
        }
        let mut artist = props.Artist().map(|a| a.to_string()).unwrap_or_default();
        let source_app_id = session.SourceAppUserModelId()?.to_string();
        let mut image = props.Thumbnail().ok().and_then(|t| {
            let stream: IRandomAccessStream = t.OpenReadAsync().ok()?.join().ok()?.cast().ok()?;
            // 128 de large suffisent pour une pochette de 56 à 200 %.
            decode(&stream, 128).ok()
        });
        // En passant d'une vidéo à une autre, le navigateur donne le nouveau titre un instant avant
        // la nouvelle image : la même image sous un autre titre est celle du morceau d'avant.
        if let Some(i) = &image {
            let print = fingerprint(&i.bgra);
            match &self.last_thumbnail {
                Some((last_title, last_print)) if *last_print == print && *last_title != title => image = None,
                _ => self.last_thumbnail = Some((title.clone(), print)),
            }
        }
        let mut is_site_icon = false;

        // Un site sans image envoie le logo du navigateur : on met celui du site à la place, et le
        // nom du site sous le titre s'il n'y a pas d'artiste. Une vraie image (miniature d'une
        // vidéo, pochette) est gardée, avec l'artiste que le site a donné.
        if is_browser(&source_app_id) && image.as_ref().is_none_or(|i| looks_like_app_logo(&i.bgra, i.width, i.height)) {
            // Sans infos du site, Chrome met aussi l'adresse de la page à la place de l'artiste.
            // On ne le corrige qu'ici : ailleurs, « will.i.am » est un vrai nom d'artiste.
            if looks_like_domain(&artist) {
                artist = site_name(&title, &artist);
            }
            let domain = self.automation.as_ref().and_then(|a| automation::find_domain(a, &title));
            // Au démarrage d'une vidéo, Chrome annonce le média avant que l'onglet ait pris son titre :
            // on cherche de nouveau un peu plus tard, Chrome ne prévenant pas une seconde fois.
            if self.site_retry_title != title {
                self.site_retry_title = title.clone();
                self.site_retries_left = SITE_RETRIES;
            }
            if domain.is_none() && self.site_retries_left > 0 {
                self.site_retries_left -= 1;
                self.site_retry = Some(Instant::now() + Duration::from_secs(1));
            }
            image = None;
            if let Some(domain) = domain {
                image = self.site_icon(&domain);
                is_site_icon = image.is_some();
                if artist.trim().is_empty() {
                    artist = site_name(&title, &domain);
                }
            }
        }

        let accent = image.as_ref().and_then(|i| accent_from_pixels(&i.thumbnail(32, 32)));
        let artwork = image.map(|i| i.into_artwork(is_site_icon));
        Ok(Some(Track { title, artist, artwork, source_app_id, accent }))
    }

    fn refresh_playback(&mut self) {
        let session = self.session.as_ref().map(|(s, _)| s);
        let read = || -> Result<(PlaybackProgress, bool, bool)> {
            let session = session.ok_or_else(windows::core::Error::empty)?;
            let playback = session.GetPlaybackInfo()?;
            let controls = playback.Controls()?;
            let timeline = session.GetTimelineProperties()?;
            let duration = ticks(timeline.EndTime()?.Duration - timeline.StartTime()?.Duration);
            let progress = PlaybackProgress {
                position: ticks(timeline.Position()?.Duration),
                duration,
                is_playing: playback.PlaybackStatus()? == Status::Playing,
                updated_at: instant_of(timeline.LastUpdatedTime()?),
            };
            Ok((progress, controls.IsNextEnabled()?, controls.IsPreviousEnabled()?))
        };
        let result = if self.state.track.is_some() { read().ok() } else { None };
        self.state.progress = result.as_ref().map(|r| r.0.clone());
        self.state.can_skip_next = result.as_ref().is_some_and(|r| r.1);
        self.state.can_skip_previous = result.as_ref().is_some_and(|r| r.2);
    }

    fn run_command(&self, command: Command) {
        let Some((session, _)) = &self.session else { return };
        // L'app a refusé ou s'est fermée : rien à faire.
        let _ = match command {
            Command::PlayPause => session.TryTogglePlayPauseAsync().and_then(|op| op.join()),
            Command::Next => session.TrySkipNextAsync().and_then(|op| op.join()),
            Command::Previous => session.TrySkipPreviousAsync().and_then(|op| op.join()),
            Command::Seek(position) => {
                session.TryChangePlaybackPositionAsync((position.as_nanos() / 100) as i64).and_then(|op| op.join())
            }
        };
    }

    /// Logo du site, téléchargé une fois par domaine.
    fn site_icon(&mut self, domain: &str) -> Option<Bitmap> {
        if let Some(cached) = self.icons.get(domain) {
            return cached.clone();
        }
        // Google n'a pas le logo des sites peu connus : on le demande alors au site lui-même.
        let urls = [favicon_url(domain), format!("https://{domain}/apple-touch-icon.png"), format!("https://{domain}/favicon.ico")];
        let icon = urls.iter().find_map(|url| self.download_image(url).ok());
        self.icons.insert(domain.to_owned(), icon.clone());
        icon
    }

    /// Pas de réseau, pas d'image à cette adresse, ou une page au lieu d'une image : erreur.
    fn download_image(&mut self, url: &str) -> Result<Bitmap> {
        if self.http.is_none() {
            let http = HttpClient::new()?;
            // Certains sites refusent les requêtes sans nom de client.
            http.DefaultRequestHeaders()?.UserAgent()?.TryParseAdd(&HSTRING::from("Mozilla/5.0 Notchlet"))?;
            self.http = Some(http);
        }
        let http = self.http.as_ref().expect("créé juste au-dessus");
        let request = http.GetAsync(&Uri::CreateUri(&HSTRING::from(url))?)?;
        // Un site qui ne répond pas ne doit pas bloquer les médias plus de 5 secondes.
        let pending = request.clone();
        let (done, finished) = mpsc::channel::<()>();
        std::thread::spawn(move || {
            if finished.recv_timeout(Duration::from_secs(5)) == Err(RecvTimeoutError::Timeout) {
                let _ = pending.Cancel();
            }
        });
        let response = request.join();
        let _ = done.send(());
        let response = response?;
        response.EnsureSuccessStatusCode()?;
        let buffer = response.Content()?.ReadAsBufferAsync()?.join()?;
        let stream = InMemoryRandomAccessStream::new()?;
        stream.WriteAsync(&buffer)?.join()?;
        stream.Seek(0)?;
        decode(&stream.cast()?, 128)
    }
}

/// Image décodée : 4 octets par pixel (bleu, vert, rouge, alpha), ligne par ligne.
#[derive(Clone)]
struct Bitmap {
    bgra: Vec<u8>,
    width: usize,
    height: usize,
}

impl Bitmap {
    /// Vignette au plus proche voisin : assez pour trouver la couleur la plus présente.
    fn thumbnail(&self, width: usize, height: usize) -> Vec<u8> {
        let mut out = Vec::with_capacity(width * height * 4);
        for y in 0..height {
            for x in 0..width {
                let i = ((y * self.height / height) * self.width + x * self.width / width) * 4;
                out.extend_from_slice(&self.bgra[i..i + 4]);
            }
        }
        out
    }

    fn crop(&self, (x, y, width, height): (usize, usize, usize, usize)) -> Bitmap {
        let mut bgra = Vec::with_capacity(width * height * 4);
        for row in y..y + height {
            let start = (row * self.width + x) * 4;
            bgra.extend_from_slice(&self.bgra[start..start + width * 4]);
        }
        Bitmap { bgra, width, height }
    }

    /// Un logo de site qui est déjà un carré plein remplit la pochette ; sinon le vide autour est
    /// coupé pour qu'il soit bien centré sur son carré clair.
    fn into_artwork(self, is_site_icon: bool) -> Artwork {
        let (bitmap, on_light_tile) = if !is_site_icon || is_opaque_tile(&self.bgra, self.width, self.height) {
            (self, false)
        } else {
            match visible_bounds(&self.bgra, self.width, self.height) {
                Some(bounds) => (self.crop(bounds), true),
                None => (self, true),
            }
        };
        let rgba = |gray: bool| {
            let mut buffer = SharedPixelBuffer::<Rgba8Pixel>::new(bitmap.width as u32, bitmap.height as u32);
            for (pixel, bgra) in buffer.make_mut_slice().iter_mut().zip(bitmap.bgra.as_chunks::<4>().0) {
                let [b, g, r, a] = *bgra;
                // Luminance perçue (Rec. 601) ; la transparence est gardée (les logos de site en ont).
                let y = (0.114 * b as f64 + 0.587 * g as f64 + 0.299 * r as f64) as u8;
                *pixel = if gray { Rgba8Pixel::new(y, y, y, a) } else { Rgba8Pixel::new(r, g, b, a) };
            }
            buffer
        };
        Artwork { image: rgba(false), gray: rgba(true), on_light_tile }
    }
}

/// Décode une image (PNG, JPEG, ICO…), réduite à `max_width` de large au plus.
fn decode(stream: &IRandomAccessStream, max_width: u32) -> Result<Bitmap> {
    let decoder = BitmapDecoder::CreateAsync(stream)?.join()?;
    let (width, height) = (decoder.OrientedPixelWidth()?, decoder.OrientedPixelHeight()?);
    let transform = BitmapTransform::new()?;
    if width > max_width && width > 0 {
        transform.SetScaledWidth(max_width)?;
        transform.SetScaledHeight(((height as u64 * max_width as u64) / width as u64).max(1) as u32)?;
        transform.SetInterpolationMode(BitmapInterpolationMode::Fant)?;
    }
    let pixels = decoder
        .GetPixelDataTransformedAsync(
            BitmapPixelFormat::Bgra8,
            BitmapAlphaMode::Straight,
            &transform,
            ExifOrientationMode::RespectExifOrientation,
            ColorManagementMode::DoNotColorManage,
        )?
        .join()?
        .DetachPixelData()?;
    let (width, height) = if width > max_width {
        (max_width, ((height as u64 * max_width as u64) / width as u64).max(1) as u32)
    } else {
        (width, height)
    };
    let bgra = pixels.to_vec();
    if bgra.len() != width as usize * height as usize * 4 {
        return Err(windows::core::Error::empty());
    }
    Ok(Bitmap { bgra, width: width as usize, height: height as usize })
}

fn is_playing(session: &Session) -> bool {
    session.GetPlaybackInfo().and_then(|p| p.PlaybackStatus()).is_ok_and(|s| s == Status::Playing)
}

fn fingerprint(bytes: &[u8]) -> u64 {
    use std::hash::{Hash, Hasher};
    let mut hasher = std::collections::hash_map::DefaultHasher::new();
    bytes.hash(&mut hasher);
    hasher.finish()
}

/// Windows lève les évènements des médias sur d'autres fils : ils ne font que prévenir le nôtre.
fn notify<S: windows::core::RuntimeType + 'static, A: windows::core::RuntimeType + 'static>(
    events: &Sender<Message>,
    message: fn() -> Message,
) -> TypedEventHandler<S, A> {
    let tx = events.clone();
    TypedEventHandler::new(move |_, _| {
        let _ = tx.send(message());
        Ok(())
    })
}

/// Durée Windows (unités de 100 ns), négatif compris pour 0.
fn ticks(value: i64) -> Duration {
    Duration::from_nanos(value.max(0) as u64 * 100)
}

/// Date Windows (100 ns depuis 1601) vue comme un `Instant`. Certaines apps ne datent pas la
/// position : avant 2000, ou dans le futur, on la prend comme actuelle.
fn instant_of(time: DateTime) -> Instant {
    // Écart entre 1601 et 1970, en unités de 100 ns.
    const UNIX_EPOCH_TICKS: i64 = 116_444_736_000_000_000;
    const YEAR_2000_TICKS: i64 = UNIX_EPOCH_TICKS + 946_684_800 * 10_000_000;
    let now = Instant::now();
    if time.UniversalTime < YEAR_2000_TICKS {
        return now;
    }
    let Ok(since_epoch) = SystemTime::now().duration_since(UNIX_EPOCH) else { return now };
    let now_ticks = UNIX_EPOCH_TICKS + (since_epoch.as_nanos() / 100) as i64;
    now.checked_sub(ticks(now_ticks - time.UniversalTime)).unwrap_or(now)
}
