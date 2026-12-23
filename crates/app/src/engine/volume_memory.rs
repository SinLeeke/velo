//! Remember audible volume before watch channels can coalesce successive UI states, and tell
//! apart a late echo of our own orders from a change made on another device.
use std::time::Duration;

/// After the user moves the volume, source reports do not overwrite it for this long.
pub const VOLUME_HOLD: Duration = Duration::from_millis(1500);
/// How long a value Velo sent can still come back late (Connect cluster, a slow device).
pub const VOLUME_ECHO_WINDOW: Duration = Duration::from_secs(10);

/// Los valores que Velo mandó hace poco: cuando vuelven tarde o desordenados son ecos, no
/// órdenes. El valor del usuario manda y ningún reporte se reenvía.
#[derive(Debug, Default)]
pub struct VolumeEchoes {
    sent: Vec<u8>,
    target: u8,
}

impl VolumeEchoes {
    /// El usuario pidió `volume`; `idle` es lo que llevaba sin tocarlo (`None`: nunca).
    pub fn sent(&mut self, volume: u8, idle: Option<Duration>) {
        if idle.is_none_or(|idle| idle >= VOLUME_ECHO_WINDOW) {
            self.sent.clear();
        }
        if !self.sent.contains(&volume) {
            self.sent.push(volume);
        }
        self.target = volume;
    }

    /// ¿Se muestra lo que reporta la fuente, `idle` después del último gesto?
    pub fn accepts(&self, report: u8, idle: Option<Duration>) -> bool {
        match idle {
            None => true,
            Some(idle) if idle < VOLUME_HOLD => false,
            Some(idle) => {
                idle >= VOLUME_ECHO_WINDOW || report == self.target || !self.sent.contains(&report)
            }
        }
    }

    /// Otro dispositivo pasó a mandar: lo enviado al anterior no dice nada de él.
    pub fn forget(&mut self) {
        self.sent.clear();
    }
}
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct VolumeMemory(i32);

impl Default for VolumeMemory {
    fn default() -> Self {
        Self(50)
    }
}

impl VolumeMemory {
    pub fn observe(&mut self, volume: i32) {
        if volume > 0 {
            self.0 = volume.min(100);
        }
    }
    pub fn audible(self) -> i32 {
        self.0
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn mute_keeps_latest_audible_value_even_before_ui_observes_it() {
        let mut memory = VolumeMemory::default();
        assert_eq!(memory.audible(), 50);
        memory.observe(27);
        memory.observe(0);
        memory.observe(-1);
        assert_eq!(memory.audible(), 27);
        memory.observe(83);
        memory.observe(0);
        assert_eq!(memory.audible(), 83);
        memory.observe(200);
        assert_eq!(memory.audible(), 100);
    }
}
