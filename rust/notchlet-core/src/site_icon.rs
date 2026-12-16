//! Quand un site ne fournit pas d'image à Windows, Chrome (et les navigateurs qui en dérivent)
//! envoie son propre logo à la place. Ces règles servent à le repérer et à retrouver le site,
//! pour afficher le logo du site plutôt que celui du navigateur.

// Identifiants d'app (AppUserModelID) des navigateurs ; celui de Firefox est un hachage fixe.
const BROWSER_IDS: [&str; 7] = ["chrome", "msedge", "brave", "opera", "vivaldi", "firefox", "308046b0af4a39cb"];

// Ce qui peut suivre le titre du média dans celui de la fenêtre : le nom du navigateur après
// un tiret, ou un ajout du site (« Comment braquer une banque (2026) · MIAW »).
const TITLE_SEPARATORS: [&str; 6] = [" - ", " – ", " — ", " · ", " | ", " ("];

// Avant-dernières parties qui ne sont pas le nom du site : « bbc.co.uk », « globo.com.br ».
const SECOND_LEVEL_SUFFIXES: [&str; 7] = ["co", "com", "net", "org", "gov", "ac", "edu"];

pub fn is_browser(app_id: &str) -> bool {
    let app_id = app_id.to_lowercase();
    BROWSER_IDS.iter().any(|id| app_id.contains(id))
}

/// Domaine affiché dans la barre d'adresse (« youtube.com/watch?v=… » → « youtube.com »),
/// sans « www. ». `None` pour une recherche, une page interne ou un fichier.
pub fn domain_from_address(address: &str) -> Option<String> {
    let text = address.trim();
    if text.is_empty() || text.chars().any(char::is_whitespace) {
        return None;
    }
    let (scheme, rest) = text.split_once("://").unwrap_or(("https", text));
    if !scheme.eq_ignore_ascii_case("http") && !scheme.eq_ignore_ascii_case("https") {
        return None;
    }
    let authority = rest.split(['/', '?', '#', '\\']).next().unwrap_or_default();
    let host_port = authority.rsplit_once('@').map_or(authority, |(_, host)| host);
    let host = match host_port.split_once(':') {
        Some((host, port)) if port.chars().all(|c| c.is_ascii_digit()) => host,
        Some(_) => return None,
        None => host_port,
    }
    .to_lowercase();
    if host.is_empty() || (host != "localhost" && !host.contains('.')) {
        return None;
    }
    Some(host.strip_prefix("www.").map_or(host.clone(), str::to_string))
}

/// Une fenêtre de navigateur s'intitule « titre de la page - Google Chrome » : c'est celle
/// de l'onglet qui joue quand ce titre commence par celui du média.
pub fn window_title_matches(window_title: &str, media_title: &str) -> bool {
    // « (765) titre » : YouTube met le nombre de notifications devant ; les espaces multiples comptent pour un.
    let window_title = collapse_whitespace(window_title);
    let window_title = strip_notification_count(&window_title);
    let media_title = collapse_whitespace(media_title);
    let media_title = media_title.trim();
    match window_title.strip_prefix(media_title) {
        Some(rest) if !media_title.is_empty() => rest.is_empty() || TITLE_SEPARATORS.iter().any(|s| rest.starts_with(s)),
        _ => false,
    }
}

fn collapse_whitespace(text: &str) -> String {
    let mut out = String::with_capacity(text.len());
    let mut in_space = false;
    for c in text.chars() {
        if c.is_whitespace() {
            if !in_space {
                out.push(' ');
            }
            in_space = true;
        } else {
            out.push(c);
            in_space = false;
        }
    }
    out
}

fn strip_notification_count(title: &str) -> &str {
    let Some(rest) = title.strip_prefix('(') else { return title };
    let digits = rest.len() - rest.trim_start_matches(|c: char| c.is_ascii_digit()).len();
    match rest[digits..].strip_prefix(") ") {
        Some(after) if digits > 0 => after,
        _ => title,
    }
}

/// Chrome met le domaine de la page (« netflix.com ») à la place de l'artiste quand le site n'en donne pas.
/// La dernière partie commence par une lettre : une adresse IP (« 192.168.1.20 ») n'en est pas un.
pub fn looks_like_domain(text: &str) -> bool {
    let parts: Vec<&str> = text.trim().split('.').collect();
    let valid = |part: &&str| !part.is_empty() && part.chars().all(|c| c.is_ascii_alphanumeric() || c == '-');
    parts.len() >= 2
        && parts.iter().all(valid)
        && parts.last().unwrap().starts_with(|c: char| c.is_ascii_alphabetic())
}

/// Nom du site à montrer à la place d'un domaine. Dans l'ordre : le morceau du titre de la page
/// qui porte le nom du domaine (« Naruto | Netflix ») ; le nom après « | », qui est souvent celui
/// du site, même quand le domaine est celui d'un lecteur intégré (« … | Anime-Sama - Streaming… »
/// sur ansembed.net) ; sinon le domaine en mot (« netflix.com » → « Netflix »).
pub fn site_name(page_title: &str, domain: &str) -> String {
    let parts: Vec<&str> = domain.trim().split('.').collect();
    let n = parts.len();
    let label = if n >= 3 && SECOND_LEVEL_SUFFIXES.contains(&parts[n - 2].to_lowercase().as_str()) {
        parts[n - 3]
    } else if n >= 2 {
        parts[n - 2]
    } else {
        parts[0]
    };
    let letters = |s: &str| -> String { s.chars().filter(|c| c.is_alphanumeric()).flat_map(char::to_lowercase).collect() };

    let wanted = letters(label);
    if let Some(named) = split_spaced(page_title, &['|', '·', '–', '—', '-'])
        .into_iter()
        .map(str::trim)
        .find(|s| !s.is_empty() && letters(s) == wanted)
    {
        return named.to_string();
    }

    if let Some(pipe) = page_title.rfind(" | ") {
        let site = split_spaced(&page_title[pipe + 3..], &['–', '—', '-'])[0].trim();
        if (1..=30).contains(&site.chars().count()) {
            return site.to_string();
        }
    }
    let mut chars = label.chars();
    match chars.next() {
        Some(first) => first.to_uppercase().chain(chars).collect(),
        None => domain.to_string(),
    }
}

/// Coupe le texte à chaque « espace, séparateur, espace », comme `Regex.Split(text, " [|-] ")`.
fn split_spaced<'a>(text: &'a str, separators: &[char]) -> Vec<&'a str> {
    let mut segments = Vec::new();
    let mut start = 0;
    let mut chars = text.char_indices().peekable();
    while let Some((i, c)) = chars.next() {
        if c != ' ' {
            continue;
        }
        let mut ahead = text[i + 1..].chars();
        if let (Some(sep), Some(' ')) = (ahead.next(), ahead.next())
            && separators.contains(&sep)
        {
            segments.push(&text[start..i]);
            start = i + 1 + sep.len_utf8() + 1;
            while chars.peek().is_some_and(|&(j, _)| j < start) {
                chars.next();
            }
        }
    }
    segments.push(&text[start..]);
    segments
}

pub fn favicon_url(domain: &str) -> String {
    let escaped: String = domain
        .bytes()
        .map(|b| match b {
            b'A'..=b'Z' | b'a'..=b'z' | b'0'..=b'9' | b'-' | b'.' | b'_' | b'~' => (b as char).to_string(),
            _ => format!("%{b:02X}"),
        })
        .collect();
    format!("https://www.google.com/s2/favicons?domain={escaped}&sz=128")
}

/// Alpha des quatre coins d'une image BGRA, ou `None` si le tampon est trop petit.
fn corner_alphas(bgra: &[u8], width: usize, height: usize) -> Option<[u8; 4]> {
    if width == 0 || height == 0 || bgra.len() < width * height * 4 {
        return None;
    }
    let alpha_at = |x: usize, y: usize| bgra[(y * width + x) * 4 + 3];
    Some([alpha_at(0, 0), alpha_at(width - 1, 0), alpha_at(0, height - 1), alpha_at(width - 1, height - 1)])
}

/// Le logo d'un navigateur est rond, sur fond transparent ; une vraie pochette est pleine.
/// `bgra` : pixels de l'image, 4 octets par pixel, l'alpha en dernier.
pub fn looks_like_app_logo(bgra: &[u8], width: usize, height: usize) -> bool {
    corner_alphas(bgra, width, height).is_some_and(|corners| corners.iter().all(|&a| a < 16))
}

/// Logo sans aucun coin transparent (« miaw.tv » : un carré sombre plein) : c'est déjà une
/// tuile, on l'affiche en entier comme une pochette plutôt que posé sur un carré clair.
pub fn is_opaque_tile(bgra: &[u8], width: usize, height: usize) -> bool {
    corner_alphas(bgra, width, height).is_some_and(|corners| corners.iter().all(|&a| a >= 240))
}

/// Rectangle `(x, y, largeur, hauteur)` des pixels visibles d'un logo, pour couper le vide
/// autour et le centrer. `None` si l'image est entièrement transparente.
pub fn visible_bounds(bgra: &[u8], width: usize, height: usize) -> Option<(usize, usize, usize, usize)> {
    if bgra.len() < width * height * 4 {
        return None;
    }
    let (mut left, mut top, mut right, mut bottom) = (width, height, None, 0);
    for y in 0..height {
        for x in 0..width {
            if bgra[(y * width + x) * 4 + 3] < 16 {
                continue;
            }
            left = left.min(x);
            right = Some(right.map_or(x, |r: usize| r.max(x)));
            top = top.min(y);
            bottom = bottom.max(y);
        }
    }
    right.map(|right| (left, top, right - left + 1, bottom - top + 1))
}

#[cfg(test)]
mod tests {
    use super::*;

    // Image de 4×4 entièrement transparente, puis les pixels donnés rendus opaques.
    fn pixels(opaque: &[(usize, usize)]) -> Vec<u8> {
        let mut bgra = vec![0u8; 4 * 4 * 4];
        for &(x, y) in opaque {
            bgra[(y * 4 + x) * 4 + 3] = 255;
        }
        bgra
    }

    #[test]
    fn is_opaque_tile_only_when_no_corner_is_transparent() {
        let full: Vec<_> = (0..16).map(|i| (i % 4, i / 4)).collect();
        assert!(is_opaque_tile(&pixels(&full), 4, 4));
        assert!(!is_opaque_tile(&pixels(&[(1, 1), (2, 2)]), 4, 4));
    }

    #[test]
    fn visible_bounds_cuts_the_empty_space_around_the_logo() {
        // Un logo décalé en bas à droite : on ne garde que lui.
        assert_eq!(visible_bounds(&pixels(&[(2, 1), (3, 3)]), 4, 4), Some((2, 1, 2, 3)));
        assert_eq!(visible_bounds(&pixels(&[]), 4, 4), None);
    }

    #[test]
    fn site_name_prefers_the_name_in_the_page_title() {
        for (title, domain, expected) in [
            (
                "My Hero Academia - Saison 3 | Anime-Sama - Streaming et catalogage d'animes et scans.",
                "ansembed.net",
                "Anime-Sama",
            ),
            ("Naruto | Netflix", "netflix.com", "Netflix"),
            ("Netflix", "www.netflix.com", "Netflix"),
            ("Bande-annonce", "netflix.com", "Netflix"),
            ("Épisode 4 - Saison 1", "anime-sama.fr", "Anime-sama"),
            ("Doctor Who", "bbc.co.uk", "Bbc"),
            ("Novela", "globo.com.br", "Globo"),
        ] {
            assert_eq!(site_name(title, domain), expected, "{title} / {domain}");
        }
    }

    #[test]
    fn looks_like_domain_only_for_bare_domains() {
        for (text, expected) in [
            ("ansembed.net", true),
            ("netflix.com", true),
            ("The Weeknd", false),
            ("Mr. Robot", false),
            ("192.168.1.20", false),
            ("", false),
        ] {
            assert_eq!(looks_like_domain(text), expected, "{text}");
        }
    }

    #[test]
    fn browsers_are_recognized() {
        for id in ["Chrome", "Chrome.UserData.Profile1", "MSEdge", "Brave", "308046B0AF4A39CB", "Opera", "Vivaldi"] {
            assert!(is_browser(id), "{id}");
        }
    }

    #[test]
    fn other_apps_are_not_browsers() {
        for id in ["Spotify.exe", "SpotifyAB.SpotifyMusic_zpdnekdrzrea0!Spotify", ""] {
            assert!(!is_browser(id), "{id}");
        }
    }

    #[test]
    fn domain_from_address_extracts_the_host() {
        for (address, expected) in [
            ("youtube.com/watch?v=abc", "youtube.com"),
            ("https://www.deezer.com/fr/", "deezer.com"),
            ("www.twitch.tv", "twitch.tv"),
            ("music.youtube.com", "music.youtube.com"),
            ("http://localhost:3000/page", "localhost"),
            ("  soundcloud.com/artist  ", "soundcloud.com"),
        ] {
            assert_eq!(domain_from_address(address).as_deref(), Some(expected), "{address}");
        }
    }

    #[test]
    fn domain_from_address_rejects_non_web_addresses() {
        for address in ["", "recherche avec des espaces", "chrome://settings", "file:///C:/musique.mp3", "motseul"] {
            assert_eq!(domain_from_address(address), None, "{address}");
        }
    }

    #[test]
    fn window_title_matches_when_it_starts_with_the_media_title() {
        for (window, media, expected) in [
            ("Lo-fi radio - Google Chrome", "Lo-fi radio", true),
            ("Lo-fi radio – Personnel – Microsoft Edge", "Lo-fi radio", true),
            ("Lo-fi radio — Mozilla Firefox", "Lo-fi radio", true),
            ("Autre page - Google Chrome", "Lo-fi radio", false),
            ("Lo-fi radio", "", false),
            // YouTube met le nombre de notifications devant, et Windows peut garder des espaces en trop.
            (
                "(765) Quoi de neuf scooby doo intro française - YouTube - Google Chrome",
                "Quoi de neuf scooby doo   intro française",
                true,
            ),
            ("(3) Lo-fi radio", "Lo-fi radio", true),
            // Le site peut ajouter l'année ou son nom après le titre du média.
            ("Comment braquer une banque (2026) · MIAW - Google Chrome", "Comment braquer une banque", true),
            ("Naruto | Netflix - Google Chrome", "Naruto", true),
            ("Lo-fi radio 2 - Google Chrome", "Lo-fi radio", false),
        ] {
            assert_eq!(window_title_matches(window, media), expected, "{window} / {media}");
        }
    }

    #[test]
    fn favicon_url_asks_for_a_large_icon() {
        assert_eq!(favicon_url("deezer.com"), "https://www.google.com/s2/favicons?domain=deezer.com&sz=128");
    }

    // Image 4 × 4 en BGRA : alpha en position 3 de chaque pixel.
    fn image(corner_alpha: u8) -> Vec<u8> {
        let mut bgra = vec![0u8; 4 * 4 * 4];
        for i in 0..16 {
            bgra[i * 4 + 3] = 255;
        }
        for (x, y) in [(0, 0), (3, 0), (0, 3), (3, 3)] {
            bgra[(y * 4 + x) * 4 + 3] = corner_alpha;
        }
        bgra
    }

    #[test]
    fn round_logo_with_transparent_corners_looks_like_app_logo() {
        assert!(looks_like_app_logo(&image(0), 4, 4));
    }

    #[test]
    fn opaque_artwork_is_not_a_logo() {
        assert!(!looks_like_app_logo(&image(255), 4, 4));
    }

    #[test]
    fn too_small_buffer_is_not_a_logo() {
        assert!(!looks_like_app_logo(&[0u8; 8], 4, 4));
    }
}
