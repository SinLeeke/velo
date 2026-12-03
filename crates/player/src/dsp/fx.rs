//! Efectos de la salida de A: reverb (Freeverb reducido), eco/retraso a BPM y ruido ascendente.
//! Todos los búferes se reservan una vez en `new`; `begin` solo los pone a cero.

use librespot_playback::SAMPLE_RATE;

use super::{
    bands::{Filter, Kind, Sweep},
    volume::{edge, smooth},
};

const COMBS: [usize; 4] = [1116, 1188, 1277, 1356];
const ALLPASSES: [usize; 2] = [556, 441];
const STEREO_SPREAD: usize = 23;
const REVERB_FEEDBACK: f32 = 0.84;
const REVERB_DAMP: f32 = 0.2;
const REVERB_INPUT: f32 = 0.03;
const REVERB_WET: f32 = 1.2;
const ECHO_WET: f32 = 0.8;
/// 1 beat a 40 BPM (1,5 s): tope del búfer de retardo.
const MAX_DELAY: usize = SAMPLE_RATE as usize * 3 / 2;
const DEFAULT_BPM: u32 = 120;
const RISER_LEVEL: f32 = 0.12;

#[derive(Clone)]
struct Comb {
    buf: Vec<f32>,
    pos: usize,
    store: f32,
}

impl Comb {
    fn new(len: usize) -> Self {
        Self {
            buf: vec![0.0; len],
            pos: 0,
            store: 0.0,
        }
    }
    fn step(&mut self, x: f32) -> f32 {
        let out = self.buf[self.pos];
        self.store = out * (1.0 - REVERB_DAMP) + self.store * REVERB_DAMP;
        self.buf[self.pos] = x + self.store * REVERB_FEEDBACK;
        self.pos = (self.pos + 1) % self.buf.len();
        out
    }
}

#[derive(Clone)]
struct Allpass {
    buf: Vec<f32>,
    pos: usize,
}

impl Allpass {
    fn new(len: usize) -> Self {
        Self {
            buf: vec![0.0; len],
            pos: 0,
        }
    }
    fn step(&mut self, x: f32) -> f32 {
        let held = self.buf[self.pos];
        self.buf[self.pos] = x + held * 0.5;
        self.pos = (self.pos + 1) % self.buf.len();
        held - x
    }
}

/// 4 combs + 2 allpass por canal; el canal derecho con un pequeño desfase para abrir el estéreo.
struct Reverb {
    combs: Vec<Comb>,
    allpasses: Vec<Allpass>,
}

impl Reverb {
    fn new() -> Self {
        let combs = (0..2)
            .flat_map(|ch| COMBS.map(|len| Comb::new(len + ch * STEREO_SPREAD)))
            .collect();
        let allpasses = (0..2)
            .flat_map(|ch| ALLPASSES.map(|len| Allpass::new(len + ch * STEREO_SPREAD)))
            .collect();
        Self { combs, allpasses }
    }
    fn clear(&mut self) {
        for comb in &mut self.combs {
            comb.buf.fill(0.0);
            comb.store = 0.0;
        }
        for allpass in &mut self.allpasses {
            allpass.buf.fill(0.0);
        }
    }
    fn step(&mut self, x: [f32; 2]) -> [f32; 2] {
        let input = (x[0] + x[1]) * 0.5 * REVERB_INPUT;
        std::array::from_fn(|ch| {
            let combs = &mut self.combs[ch * COMBS.len()..(ch + 1) * COMBS.len()];
            let mut out: f32 = combs.iter_mut().map(|c| c.step(input)).sum();
            for allpass in &mut self.allpasses[ch * ALLPASSES.len()..(ch + 1) * ALLPASSES.len()] {
                out = allpass.step(out);
            }
            out * REVERB_WET
        })
    }
}

/// Sala de la salida. El límite deja caer la realimentación por debajo del ruido audible.
pub(crate) struct LiveReverb {
    room: Reverb,
    remaining: usize,
}

impl LiveReverb {
    const TAIL: usize = SAMPLE_RATE as usize * 7 / 4;
    const RELEASE: usize = SAMPLE_RATE as usize / 20;

    pub fn new() -> Self {
        Self {
            room: Reverb::new(),
            remaining: 0,
        }
    }

    pub fn ringing(&self) -> bool {
        self.remaining != 0
    }

    pub fn clear(&mut self) {
        if self.ringing() {
            self.room.clear();
            self.remaining = 0;
        }
    }

    pub fn process(&mut self, input: Option<[f32; 2]>, wet: f32) -> [f32; 2] {
        let dry = input.unwrap_or([0.0; 2]);
        if wet == 0.0 {
            self.clear();
            return dry;
        }
        if dry != [0.0; 2] {
            self.remaining = Self::TAIL;
        }
        if !self.ringing() {
            return dry;
        }
        let room = self.room.step(dry);
        let release = (self.remaining as f32 / Self::RELEASE as f32).min(1.0);
        if self.remaining == 1 {
            self.clear();
        } else {
            self.remaining -= 1;
        }
        std::array::from_fn(|ch| {
            crate::mix::limit_blend(dry[ch] * (1.0 - 0.45 * wet) + room[ch] * wet * release, wet)
        })
    }
}

struct Echo {
    buf: Vec<f32>,
    pos: usize,
    delay: usize,
    feedback: f32,
}

impl Echo {
    fn new() -> Self {
        Self {
            buf: vec![0.0; MAX_DELAY * 2],
            pos: 0,
            delay: 1,
            feedback: 0.0,
        }
    }
    fn step(&mut self, x: [f32; 2]) -> [f32; 2] {
        let read = (self.pos + MAX_DELAY - self.delay) % MAX_DELAY;
        let echoed = [self.buf[read * 2], self.buf[read * 2 + 1]];
        self.buf[self.pos * 2] = x[0] + echoed[0] * self.feedback;
        self.buf[self.pos * 2 + 1] = x[1] + echoed[1] * self.feedback;
        self.pos = (self.pos + 1) % MAX_DELAY;
        echoed
    }
}

#[derive(Debug, Clone, Copy, PartialEq)]
enum Fx {
    None,
    Reverb,
    /// Fracción de beat y realimentación.
    Echo(f32, f32),
}

/// `(efecto, corte, inicio del envío)`: `corte` es el punto donde A se corta y queda la cola;
/// en las variantes de salida A baja con su volumen y el envío entra desde `inicio`.
fn parse(id: &str) -> (Fx, Option<f32>, f32) {
    const CUT: Option<f32> = Some(0.75);
    match id {
        "reverb_center_out" => (Fx::Reverb, None, 0.5),
        "reverb_end_cut" => (Fx::Reverb, CUT, 0.67),
        "reverb_end_out" => (Fx::Reverb, None, 0.7),
        "delay_half_end_cut" => (Fx::Echo(0.5, 0.35), CUT, 0.67),
        "delay_three_quarter_end_cut" => (Fx::Echo(0.75, 0.35), CUT, 0.67),
        "echo_half_end_cut" => (Fx::Echo(0.5, 0.5), CUT, 0.67),
        "echo_half_end_out" => (Fx::Echo(0.5, 0.5), None, 0.7),
        "echo_three_quarter_end_cut" => (Fx::Echo(0.75, 0.5), CUT, 0.67),
        "echo_three_quarter_end_out" => (Fx::Echo(0.75, 0.5), None, 0.7),
        "echo_one_end_cut" => (Fx::Echo(1.0, 0.5), CUT, 0.67),
        "echo_one_end_out" => (Fx::Echo(1.0, 0.5), None, 0.7),
        _ => (Fx::None, None, 0.0),
    }
}

pub struct Effects {
    kind: Fx,
    cut: Option<f32>,
    send_from: f32,
    reverb: Reverb,
    echo: Echo,
    riser: Riser,
}

impl Effects {
    pub fn new() -> Self {
        Self {
            kind: Fx::None,
            cut: None,
            send_from: 0.0,
            reverb: Reverb::new(),
            echo: Echo::new(),
            riser: Riser::default(),
        }
    }

    /// Prepara el efecto con el BPM de A (si no hay, 120) y limpia las colas anteriores.
    pub fn begin(&mut self, id: &str, bpm: u32, riser: bool) {
        (self.kind, self.cut, self.send_from) = parse(id);
        match self.kind {
            Fx::Reverb => self.reverb.clear(),
            Fx::Echo(beats, feedback) => {
                let bpm = if bpm == 0 { DEFAULT_BPM } else { bpm }.clamp(40, 240);
                self.echo.buf.fill(0.0);
                self.echo.delay = ((beats * 60.0 / bpm as f32 * SAMPLE_RATE as f32) as usize)
                    .clamp(1, MAX_DELAY - 1);
                self.echo.feedback = feedback;
            }
            Fx::None => {}
        }
        self.riser.begin(riser);
    }

    /// Multiplicador del seco de A: 1, o la rampa de corte en las variantes `*_cut`.
    pub fn cut_gain(&self, t: f32, ramp: f32) -> f32 {
        self.cut.map_or(1.0, |at| 1.0 - edge(t, at, ramp))
    }

    /// Cola (mojado) que se suma a la mezcla, más el ruido ascendente.
    pub fn process(&mut self, a: [f32; 2], t: f32, ramp: f32) -> [f32; 2] {
        let noise = self.riser.process(t);
        if self.kind == Fx::None {
            return noise;
        }
        let send = edge(t, self.send_from, 0.06) * self.cut_gain(t, ramp);
        let input = [a[0] * send, a[1] * send];
        let wet = match self.kind {
            Fx::Reverb => self.reverb.step(input),
            Fx::Echo(..) => self.echo.step(input).map(|x| x * ECHO_WET),
            Fx::None => [0.0; 2],
        };
        // La cola se apaga con suavidad hacia el final: tras el cruce ya no queda nada que la sostenga.
        let release = 1.0 - edge(t, 0.95, 0.1);
        [wet[0] * release + noise[0], wet[1] * release + noise[1]]
    }
}

/// Ruido blanco (xorshift32, sin asignar) con un paso alto que sube de 300 Hz a 9 kHz.
#[derive(Default)]
struct Riser {
    on: bool,
    seed: u32,
    filter: Filter,
}

impl Riser {
    fn begin(&mut self, on: bool) {
        self.on = on;
        self.seed = 0x9E37_79B9;
        self.filter.set(on.then_some(Sweep {
            kind: Kind::High,
            from: 300.0,
            to: 9000.0,
            start: 0.0,
        }));
    }
    fn white(&mut self) -> f32 {
        self.seed ^= self.seed << 13;
        self.seed ^= self.seed >> 17;
        self.seed ^= self.seed << 5;
        self.seed as f32 / u32::MAX as f32 * 2.0 - 1.0
    }
    fn process(&mut self, t: f32) -> [f32; 2] {
        if !self.on {
            return [0.0; 2];
        }
        // Sube desde el 10 % y se apaga en el último 10 %: nunca termina de golpe.
        let level = RISER_LEVEL * smooth((t - 0.1) / 0.8) * (1.0 - smooth((t - 0.9) / 0.1));
        let noise = [self.white(), self.white()];
        self.filter.process(noise, t).map(|x| x * level)
    }
}
