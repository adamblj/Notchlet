//! Niveau sonore de l'égaliseur et présentation des sorties audio.

/// Ramène une amplitude (0 à 1) entre 0 et 1 sur une échelle en décibels, de −50 dB à 0 dB :
/// proche de ce que l'oreille perçoit.
pub fn normalized_level(amplitude: f64) -> f64 {
    if amplitude <= 0.0 {
        return 0.0;
    }
    let decibels = 20.0 * amplitude.log10();
    ((decibels + 50.0) / 50.0).clamp(0.0, 1.0)
}

/// Fait défiler les barres : la plus récente entre à droite.
pub fn push_level(levels: &mut [f64], level: f64) {
    if let Some(last) = levels.len().checked_sub(1) {
        levels.rotate_left(1);
        levels[last] = level;
    }
}

const HEADPHONE_WORDS: [&str; 8] =
    ["airpods", "casque", "écouteurs", "ecouteurs", "headphone", "headset", "earbuds", "buds"];

// EndpointFormFactor de Windows : Headphones = 3, Headset = 5.
const HEADPHONES: i32 = 3;
const HEADSET: i32 = 5;

/// Icône de la sortie : un casque ou un haut-parleur (comme `AudioOutputSymbol` sur Mac).
/// Le type que Windows donne à la sortie prime ; le nom ne sert que s'il est inconnu ou autre
/// (un casque Bluetooth s'appelle souvent d'après son modèle, « WH-1000XM4 »).
pub fn is_headphones(device_name: Option<&str>, form_factor: Option<i32>) -> bool {
    matches!(form_factor, Some(HEADPHONES | HEADSET)) || name_is_headphones(device_name)
}

fn name_is_headphones(device_name: Option<&str>) -> bool {
    let name = device_name.unwrap_or_default().to_lowercase();
    HEADPHONE_WORDS.iter().any(|word| name.contains(word))
}

/// Nom d'une sortie en deux lignes, comme le choix de sortie de l'iPhone : « Casque » en titre,
/// la carte son (entre parenthèses chez Windows) en détail.
pub fn split_output_label(name: &str) -> (&str, Option<&str>) {
    match name.find(" (") {
        Some(open) if open > 0 && name.ends_with(')') => (&name[..open], Some(&name[open + 2..name.len() - 1])),
        _ => (name, None),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn normalized_maps_minus_50_to_0_db_onto_0_to_1() {
        assert_eq!(normalized_level(0.0), 0.0);
        assert_eq!(normalized_level(1.0), 1.0);
        assert!((normalized_level(0.1) - 0.6).abs() < 1e-3); // −20 dB
        assert_eq!(normalized_level(0.001), 0.0); // −60 dB : silence
    }

    #[test]
    fn push_scrolls_left_and_adds_on_the_right() {
        let mut levels = [0.1, 0.2, 0.3, 0.4];
        push_level(&mut levels, 0.9);
        assert_eq!(levels, [0.2, 0.3, 0.4, 0.9]);
        push_level(&mut [], 0.9);
    }

    #[test]
    fn is_headphones_from_the_device_name() {
        for (name, expected) in [
            (Some("AirPods Pro de Adam"), true),
            (Some("Casque (Realtek(R) Audio)"), true),
            (Some("Headset Earphone (Jabra)"), true),
            (Some("Haut-parleurs (Realtek(R) Audio)"), false),
            (Some("LG ULTRAGEAR (NVIDIA High Definition Audio)"), false),
            (None, false),
            (Some(""), false),
        ] {
            assert_eq!(is_headphones(name, None), expected, "{name:?}");
        }
    }

    // Type donné par Windows (EndpointFormFactor) : 3 casque, 5 casque-micro, 1 haut-parleurs, 9 écran.
    #[test]
    fn is_headphones_from_the_device_type() {
        for (form_factor, name, expected) in [
            (Some(3), "WH-1000XM4", true),
            (Some(5), "Jabra Evolve 65", true),
            (Some(1), "Haut-parleur", false),
            (Some(9), "LG TV SSCR2", false),
            (None, "AirPods Pro de Adam", true),
        ] {
            assert_eq!(is_headphones(Some(name), form_factor), expected, "{name}");
        }
    }

    #[test]
    fn split_separates_the_name_from_the_sound_card() {
        assert_eq!(split_output_label("Casque (Realtek(R) Audio)"), ("Casque", Some("Realtek(R) Audio")));
        assert_eq!(
            split_output_label("LG TV SSCR2 (NVIDIA High Definition Audio)"),
            ("LG TV SSCR2", Some("NVIDIA High Definition Audio"))
        );
        assert_eq!(split_output_label("AirPods Pro de Adam"), ("AirPods Pro de Adam", None));
        assert_eq!(split_output_label("Haut-parleur"), ("Haut-parleur", None));
    }
}
