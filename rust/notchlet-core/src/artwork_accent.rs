//! Couleur la plus présente de la pochette (ou du logo affiché), assez vive pour rester
//! lisible sur fond noir : égaliseur et dégradé de l'île ouverte.

// Sous ce niveau un pixel est presque noir, au-dessus de l'autre presque blanc (0 à 255) :
// les fonds noirs ou blancs ne comptent pas, sinon presque toutes les pochettes seraient grises.
const DARK_LIMIT: u8 = 30;
const LIGHT_LIMIT: u8 = 225;

/// Les pixels opaques sont rangés par couleur proche (8 niveaux par composante) ; la couleur
/// la plus présente est la moyenne du groupe le plus nombreux, ravivée : saturation × 1,4 et
/// luminosité d'au moins 0,7, à teinte égale. `bgra` : 4 octets par pixel, l'alpha en dernier.
/// `None` s'il n'y a que de la transparence, du noir ou du blanc.
pub fn accent_from_pixels(bgra: &[u8]) -> Option<(u8, u8, u8)> {
    let mut counts = [0u32; 512];
    let mut sums = [[0u64; 3]; 512];
    for &[b, g, r, a] in bgra.as_chunks::<4>().0 {
        if a < 128 || r.max(g).max(b) < DARK_LIMIT || r.min(g).min(b) > LIGHT_LIMIT {
            continue;
        }
        let key = ((r as usize >> 5) << 6) | ((g as usize >> 5) << 3) | (b as usize >> 5);
        counts[key] += 1;
        sums[key][0] += r as u64;
        sums[key][1] += g as u64;
        sums[key][2] += b as u64;
    }
    // Le premier groupe le plus nombreux, comme `Array.IndexOf(counts, counts.Max())`.
    let mut best = 0;
    for (key, &count) in counts.iter().enumerate() {
        if count > counts[best] {
            best = key;
        }
    }
    let count = counts[best] as f64;
    if count == 0.0 {
        return None;
    }
    let [r, g, b] = sums[best].map(|sum| sum as f64 / (255.0 * count));
    Some(brighten(r, g, b))
}

fn brighten(red: f64, green: f64, blue: f64) -> (u8, u8, u8) {
    let max = red.max(green).max(blue);
    let min = red.min(green).min(blue);
    let saturation = if max == 0.0 { 0.0 } else { (max - min) / max };
    let new_saturation = (saturation * 1.4).min(1.0);
    let new_brightness = max.max(0.7);

    // En TSL (HSV), chaque composante vaut luminosité × (1 − saturation × t), où t ne dépend
    // que de la teinte : on garde t et on change la saturation et la luminosité.
    let channel = |c: f64| {
        let t = if max == min { 0.0 } else { (max - c) / (max - min) };
        // Arrondi au pair, comme `Math.Round` de .NET : 178,5 donne 178.
        (255.0 * new_brightness * (1.0 - new_saturation * t)).round_ties_even() as u8
    };
    (channel(red), channel(green), channel(blue))
}

#[cfg(test)]
mod tests {
    use super::*;

    fn pixels(rgba: &[(u8, u8, u8, u8)]) -> Vec<u8> {
        rgba.iter().flat_map(|&(r, g, b, a)| [b, g, r, a]).collect()
    }

    #[test]
    fn bright_color_keeps_its_hue_and_gets_more_saturated() {
        // Orange (255, 128, 0) : déjà saturé et lumineux, il ne change pas.
        assert_eq!(accent_from_pixels(&pixels(&[(255, 128, 0, 255)])), Some((255, 128, 0)));
    }

    #[test]
    fn dark_gray_is_lightened() {
        assert_eq!(accent_from_pixels(&pixels(&[(40, 40, 40, 255)])), Some((178, 178, 178)));
    }

    #[test]
    fn boosts_saturation_of_a_dull_color() {
        // Rouge terne (100, 50, 50) → luminosité 0,7, saturation 0,5 × 1,4 = 0,7.
        assert_eq!(accent_from_pixels(&pixels(&[(100, 50, 50, 255)])), Some((178, 54, 54)));
    }

    #[test]
    fn picks_the_most_present_color_not_the_average() {
        // Deux pixels rouges, un bleu : le rouge l'emporte (une moyenne donnerait du violet),
        // et il est ravivé jusqu'au rouge pur.
        let image = pixels(&[(220, 20, 20, 255), (220, 20, 20, 255), (20, 20, 220, 255)]);
        assert_eq!(accent_from_pixels(&image), Some((220, 0, 0)));
    }

    #[test]
    fn ignores_black_and_white_backgrounds() {
        // Pochette surtout noire et blanche avec un peu de vert : c'est le vert qui compte.
        let image = pixels(&[
            (0, 0, 0, 255),
            (0, 0, 0, 255),
            (255, 255, 255, 255),
            (255, 255, 255, 255),
            (30, 200, 60, 255),
        ]);
        assert_eq!(accent_from_pixels(&image), Some((0, 200, 35)));
        assert_eq!(accent_from_pixels(&pixels(&[(0, 0, 0, 255), (255, 255, 255, 255)])), None);
    }

    #[test]
    fn ignores_transparent_pixels() {
        assert_eq!(accent_from_pixels(&pixels(&[(255, 128, 0, 255), (0, 0, 255, 0)])), Some((255, 128, 0)));
        assert_eq!(accent_from_pixels(&pixels(&[(0, 0, 0, 0)])), None);
    }
}
