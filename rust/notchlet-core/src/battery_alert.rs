#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum BatteryAlert {
    Charging(u8),
    Low(u8),
}

/// Décide quand alerter, à partir des relevés successifs de la batterie.
#[derive(Default)]
pub struct BatteryAlertMonitor {
    was_plugged_in: Option<bool>,
    low_alert_shown: bool,
}

impl BatteryAlertMonitor {
    /// `level` vaut `None` sans batterie (PC de bureau) : jamais d'alerte, l'état ne bouge pas.
    pub fn update(&mut self, level: Option<u8>, is_plugged_in: bool, threshold: u8) -> Option<BatteryAlert> {
        let level = level?;
        let previous = self.was_plugged_in.replace(is_plugged_in);

        if is_plugged_in {
            self.low_alert_shown = false;
            // Au tout premier relevé, `previous` vaut `None` : lancer l'app n'est pas un branchement.
            return (previous == Some(false)).then_some(BatteryAlert::Charging(level));
        }
        if level > threshold {
            self.low_alert_shown = false;
            return None;
        }
        if self.low_alert_shown {
            return None;
        }
        self.low_alert_shown = true;
        Some(BatteryAlert::Low(level))
    }
}

#[cfg(test)]
mod tests {
    use super::BatteryAlert::*;
    use super::*;

    fn read(monitor: &mut BatteryAlertMonitor, level: Option<u8>, plugged_in: bool) -> Option<BatteryAlert> {
        monitor.update(level, plugged_in, 20)
    }

    #[test]
    fn first_reading_plugged_in_no_alert() {
        assert_eq!(read(&mut BatteryAlertMonitor::default(), Some(50), true), None);
    }

    #[test]
    fn plugging_gives_charging() {
        let mut m = BatteryAlertMonitor::default();
        read(&mut m, Some(50), false);
        assert_eq!(read(&mut m, Some(50), true), Some(Charging(50)));
        assert_eq!(read(&mut m, Some(51), true), None);
    }

    #[test]
    fn crossing_threshold_gives_low_once() {
        let mut m = BatteryAlertMonitor::default();
        assert_eq!(read(&mut m, Some(21), false), None);
        assert_eq!(read(&mut m, Some(20), false), Some(Low(20)));
        assert_eq!(read(&mut m, Some(19), false), None);
    }

    #[test]
    fn recharging_rearms_low_alert() {
        let mut m = BatteryAlertMonitor::default();
        read(&mut m, Some(20), false);
        read(&mut m, Some(20), true);
        assert_eq!(read(&mut m, Some(18), false), Some(Low(18)));
    }

    #[test]
    fn no_battery_never_alerts() {
        let mut m = BatteryAlertMonitor::default();
        assert_eq!(read(&mut m, None, false), None);
        assert_eq!(read(&mut m, None, true), None);
        assert_eq!(read(&mut m, None, false), None);
    }
}
