//! Bucle de beats de A y remuestreo de B (beatSync).

use librespot_playback::SAMPLE_RATE;

use super::FS;

/// Micro-fundido en los bordes del bucle (≈4 ms).
const MICRO: usize = SAMPLE_RATE as usize / 250;
/// Un bucle más largo (8 s) se ignora: el búfer del bucle se reserva en `begin`.
const MAX_LOOP: usize = SAMPLE_RATE as usize * 8;
/// El bucle debe sonar al menos 200 ms para merecer la pena.
const MIN_LOOPING: usize = SAMPLE_RATE as usize / 5;

/// Repite durante el cruce el tramo de `N` beats de A que empieza en el primer beat del cruce.
#[derive(Default)]
pub struct Looper {
    buf: Vec<f32>,
    active: bool,
    start: usize,
    len: usize,
    n: usize,
    /// Posición dentro del bucle una vez enganchado.
    i: usize,
}

impl Looper {
    /// `beats_ms` son los beats de A; `fade_start_ms`, la posición de A al empezar el cruce.
    /// Sin beats suficientes, el bucle se ignora. Es la única reserva (solo la primera vez).
    pub fn begin(&mut self, beats_ms: &[u32], beats: u8, fade_start_ms: f32, frames: usize) {
        *self = Self {
            buf: std::mem::take(&mut self.buf),
            ..Self::default()
        };
        let beats = usize::from(beats);
        let first = beats_ms.partition_point(|&ms| (ms as f32) < fade_start_ms);
        let (Some(&from), Some(&to)) = (beats_ms.get(first), beats_ms.get(first + beats)) else {
            return;
        };
        if beats == 0 {
            return;
        }
        let to_frames = |ms: f32| (ms.max(0.0) * FS / 1000.0) as usize;
        let start = to_frames(from as f32 - fade_start_ms);
        let len = to_frames((to - from) as f32);
        if len < MICRO * 4 || len > MAX_LOOP || start + len + MIN_LOOPING > frames {
            return;
        }
        self.buf.clear();
        self.buf.resize(len * 2, 0.0);
        (self.active, self.start, self.len) = (true, start, len);
    }

    pub fn process(&mut self, a: [f32; 2]) -> [f32; 2] {
        if !self.active {
            return a;
        }
        let n = self.n;
        self.n += 1;
        if n < self.start {
            return a;
        }
        let engage = self.start + self.len;
        if n < engage {
            self.buf[(n - self.start) * 2..][..2].copy_from_slice(&a);
            return a;
        }
        let i = self.i;
        self.i = (i + 1) % self.len;
        let edge = (i.min(self.len - 1 - i) as f32 / MICRO as f32).min(1.0);
        let looped = [self.buf[i * 2] * edge, self.buf[i * 2 + 1] * edge];
        // Al engancharse, el audio real de A se funde con el bucle en lugar de saltar a él.
        let q = ((n - engage) as f32 / MICRO as f32).min(1.0);
        [
            a[0] * (1.0 - q) + looped[0] * q,
            a[1] * (1.0 - q) + looped[1] * q,
        ]
    }
}

/// Remuestreo lineal de B a velocidad `rate` (1 = sin cambio). Cambia el tono (aceptado).
#[derive(Default)]
pub struct Resampler {
    prev: [f32; 2],
    next: [f32; 2],
    phase: f32,
    primed: u8,
}

impl Resampler {
    /// Hace falta otro frame de B antes de producir la siguiente salida.
    pub fn wants(&self) -> bool {
        self.primed < 2 || self.phase >= 1.0
    }
    pub fn feed(&mut self, frame: [f32; 2]) {
        if self.primed < 2 {
            self.primed += 1;
        } else {
            self.phase -= 1.0;
        }
        self.prev = self.next;
        self.next = frame;
    }
    pub fn phase(&self) -> f32 {
        self.phase
    }
    /// Produce la salida en la fase actual y avanza `rate` frames de entrada.
    pub fn output(&mut self, rate: f32) -> [f32; 2] {
        let p = self.phase;
        self.phase += rate;
        std::array::from_fn(|c| self.prev[c] + (self.next[c] - self.prev[c]) * p)
    }
}

/// Remuestreo de la mezcla completa, con retorno a paso directo en un frame entero.
#[derive(Default)]
pub(crate) struct LiveSpeed(Option<Resampler>);

impl LiveSpeed {
    pub fn pending(&self) -> bool {
        self.0.is_some()
    }

    pub fn process(
        &mut self,
        rate: f32,
        mut pull: impl FnMut() -> Option<[f32; 2]>,
    ) -> Option<[f32; 2]> {
        if rate == 1.0 && self.0.is_none() {
            return pull();
        }
        let rs = self.0.get_or_insert_with(Resampler::default);
        while rs.wants() {
            // A 1×, entregar la última muestra retenida antes de volver al paso directo.
            let next = if rate == 1.0 && rs.phase == 1.0 {
                None
            } else {
                pull()
            };
            let Some(next) = next else {
                return self.0.take().filter(|rs| rs.primed != 0).map(|rs| rs.next);
            };
            rs.feed(next);
        }
        if rate == 1.0 && rs.phase != 0.0 {
            // Corregir la fracción pendiente en ≤50 ms y sin saltar una muestra.
            let remaining = 1.0 - rs.phase;
            let adjust = 1.0 / (SAMPLE_RATE as f32 * 0.05);
            let frame = rs.output(1.0 + remaining.min(adjust));
            if remaining <= adjust {
                rs.phase = 2.0;
            }
            // phase=2 significa que next quedó entre dos salidas. Hay que consumir un frame
            // adicional para llegar al entero antes de soltar el remuestreador.
            return Some(frame);
        }
        Some(rs.output(rate))
    }
}
