use std::path::{Path, PathBuf};
use std::{fs, io};

use serde::{Deserialize, Serialize};

/// Réglages de l'app. Les noms de clés sont ceux de la version C#, pour reprendre son fichier ;
/// une clé absente prend la valeur par défaut ci-dessous.
#[derive(Clone, Debug, PartialEq, Serialize, Deserialize)]
#[serde(rename_all = "PascalCase", default)]
pub struct AppSettings {
    /// Temps de survol avant l'ouverture de l'île, en secondes.
    pub hover_delay_seconds: f64,

    /// Ouvre l'île quelques secondes quand le morceau change.
    pub quick_peek_enabled: bool,
    pub quick_peek_seconds: f64,

    pub charge_alert_enabled: bool,
    pub low_battery_alert_enabled: bool,
    /// Niveau de batterie, en pourcentage, qui déclenche l'alerte.
    pub low_battery_threshold: u8,
    pub battery_alert_seconds: f64,

    pub launch_at_login: bool,
}

impl Default for AppSettings {
    fn default() -> Self {
        Self {
            hover_delay_seconds: 0.2,
            quick_peek_enabled: true,
            quick_peek_seconds: 2.0,
            charge_alert_enabled: true,
            low_battery_alert_enabled: true,
            low_battery_threshold: 20,
            battery_alert_seconds: 3.0,
            launch_at_login: false,
        }
    }
}

/// Lit et écrit les réglages dans un fichier JSON.
pub struct SettingsStore {
    path: PathBuf,
}

impl SettingsStore {
    pub fn new(path: impl Into<PathBuf>) -> Self {
        Self { path: path.into() }
    }

    /// Chemin par défaut : `%AppData%\Notchlet\settings.json`.
    pub fn default_path() -> Option<PathBuf> {
        std::env::var_os("APPDATA").map(|dir| Path::new(&dir).join("Notchlet").join("settings.json"))
    }

    /// Un fichier absent ou illisible ne doit pas empêcher l'app de démarrer.
    pub fn load(&self) -> AppSettings {
        fs::read_to_string(&self.path)
            .ok()
            .and_then(|text| serde_json::from_str(&text).ok())
            .unwrap_or_default()
    }

    pub fn save(&self, settings: &AppSettings) -> io::Result<()> {
        if let Some(dir) = self.path.parent() {
            fs::create_dir_all(dir)?;
        }
        // Écrit à côté puis remplace : une coupure en pleine écriture ne laisse pas un fichier tronqué.
        let temp = self.path.with_extension("json.tmp");
        fs::write(&temp, serde_json::to_string_pretty(settings)?)?;
        fs::rename(&temp, &self.path)
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    /// Dossier temporaire propre à un test, effacé à la fin.
    struct TempDir(PathBuf);

    impl TempDir {
        fn new(name: &str) -> Self {
            let dir = std::env::temp_dir().join(format!("notchlet-tests-{}-{name}", std::process::id()));
            let _ = fs::remove_dir_all(&dir);
            Self(dir)
        }

        fn file(&self) -> PathBuf {
            self.0.join("settings.json")
        }

        fn write(&self, text: &str) {
            fs::create_dir_all(&self.0).unwrap();
            fs::write(self.file(), text).unwrap();
        }
    }

    impl Drop for TempDir {
        fn drop(&mut self) {
            let _ = fs::remove_dir_all(&self.0);
        }
    }

    #[test]
    fn defaults_match_the_spec() {
        let s = AppSettings::default();
        assert_eq!(s.hover_delay_seconds, 0.2);
        assert!(s.quick_peek_enabled);
        assert_eq!(s.quick_peek_seconds, 2.0);
        assert!(s.charge_alert_enabled);
        assert!(s.low_battery_alert_enabled);
        assert_eq!(s.low_battery_threshold, 20);
        assert_eq!(s.battery_alert_seconds, 3.0);
        assert!(!s.launch_at_login);
    }

    #[test]
    fn load_missing_file_returns_defaults() {
        let dir = TempDir::new("missing");
        assert_eq!(SettingsStore::new(dir.file()).load(), AppSettings::default());
    }

    #[test]
    fn load_corrupt_file_returns_defaults() {
        let dir = TempDir::new("corrupt");
        dir.write("{pas du json");
        assert_eq!(SettingsStore::new(dir.file()).load(), AppSettings::default());
    }

    #[test]
    fn load_empty_file_returns_defaults() {
        let dir = TempDir::new("empty");
        dir.write("");
        assert_eq!(SettingsStore::new(dir.file()).load(), AppSettings::default());
    }

    #[test]
    fn save_then_load_round_trips() {
        let dir = TempDir::new("roundtrip");
        let store = SettingsStore::new(dir.file());
        let changed = AppSettings { hover_delay_seconds: 0.5, launch_at_login: true, ..Default::default() };
        store.save(&changed).unwrap();
        assert_eq!(store.load(), changed);
        // Le remplacement fonctionne aussi quand le fichier existe déjà.
        store.save(&AppSettings::default()).unwrap();
        assert_eq!(store.load(), AppSettings::default());
    }

    #[test]
    fn load_partial_file_keeps_defaults_for_missing_keys() {
        let dir = TempDir::new("partial");
        dir.write(r#"{"LowBatteryThreshold":10}"#);
        let s = SettingsStore::new(dir.file()).load();
        assert_eq!(s.low_battery_threshold, 10);
        assert_eq!(s.hover_delay_seconds, 0.2);
    }

    // Fichier écrit par la version C# : tous les réglages sont repris.
    #[test]
    fn load_reads_the_csharp_file() {
        let dir = TempDir::new("csharp");
        dir.write(
            r#"{
  "HoverDelaySeconds": 0.4,
  "QuickPeekEnabled": false,
  "QuickPeekSeconds": 5,
  "ChargeAlertEnabled": false,
  "LowBatteryAlertEnabled": true,
  "LowBatteryThreshold": 15,
  "BatteryAlertSeconds": 4,
  "LaunchAtLogin": true
}"#,
        );
        let expected = AppSettings {
            hover_delay_seconds: 0.4,
            quick_peek_enabled: false,
            quick_peek_seconds: 5.0,
            charge_alert_enabled: false,
            low_battery_alert_enabled: true,
            low_battery_threshold: 15,
            battery_alert_seconds: 4.0,
            launch_at_login: true,
        };
        assert_eq!(SettingsStore::new(dir.file()).load(), expected);
    }
}
