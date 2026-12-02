//! EQ por bandas (graves 200 Hz / medios 2,5 kHz) y filtros barridos (biquads RBJ, Q ≈ 0,707).
//! Los coeficientes se recalculan cada bloque, no por muestra; el estado va por canal.

use librespot_playback::SAMPLE_RATE;

use super::{FS, volume::smooth};
use crate::mix::BassBand;

const Q: f64 = 0.707;
const BLOCK: usize = 32;
const MID_CROSSOVER_HZ: f32 = 2500.0;

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Kind {
    Low,
    High,
}

#[derive(Debug, Clone, Copy, Default)]
struct Coef {
    b0: f32,
    b1: f32,
    b2: f32,
    a1: f32,
    a2: f32,
}

impl Coef {
    fn new(kind: Kind, hz: f32) -> Self {
        let w =
            std::f64::consts::TAU * f64::from(hz.clamp(10.0, 0.45 * FS)) / f64::from(SAMPLE_RATE);
        let (sin, cos) = w.sin_cos();
        let alpha = sin / (2.0 * Q);
        let a0 = 1.0 + alpha;
        let (b0, b1) = match kind {
            Kind::Low => ((1.0 - cos) / 2.0, 1.0 - cos),
            Kind::High => ((1.0 + cos) / 2.0, -(1.0 + cos)),
        };
        Self {
            b0: (b0 / a0) as f32,
            b1: (b1 / a0) as f32,
            b2: (b0 / a0) as f32,
            a1: (-2.0 * cos / a0) as f32,
            a2: ((1.0 - alpha) / a0) as f32,
        }
    }
}

#[derive(Debug, Clone, Copy, Default)]
struct Biquad {
    z: [f32; 2],
}

impl Biquad {
    /// Forma transpuesta II: tolera cambiar los coeficientes entre bloques sin saltos.
    fn step(&mut self, c: &Coef, x: f32) -> f32 {
        let y = c.b0 * x + self.z[0];
        self.z[0] = c.b1 * x - c.a1 * y + self.z[1];
        self.z[1] = c.b2 * x - c.a2 * y;
        y
    }
}

/// Barrido de un filtro: `from → to` Hz en escala logarítmica entre `start` y el final.
#[derive(Debug, Clone, Copy)]
pub struct Sweep {
    pub kind: Kind,
    pub from: f32,
    pub to: f32,
    pub start: f32,
}

pub struct Filter {
    sweep: Option<Sweep>,
    coef: Coef,
    state: [Biquad; 2],
    countdown: usize,
}

impl Default for Filter {
    fn default() -> Self {
        Self {
            sweep: None,
            coef: Coef::default(),
            state: Default::default(),
            countdown: 0,
        }
    }
}

impl Filter {
    pub fn set(&mut self, sweep: Option<Sweep>) {
        *self = Self {
            sweep,
            ..Self::default()
        };
    }
    pub fn process(&mut self, x: [f32; 2], t: f32) -> [f32; 2] {
        let Some(sweep) = self.sweep else { return x };
        if self.countdown == 0 {
            let s = ((t - sweep.start) / (1.0 - sweep.start).max(1e-6)).clamp(0.0, 1.0);
            let hz = sweep.from * (sweep.to / sweep.from).powf(s);
            self.coef = Coef::new(sweep.kind, hz);
            self.countdown = BLOCK;
        }
        self.countdown -= 1;
        [
            self.state[0].step(&self.coef, x[0]),
            self.state[1].step(&self.coef, x[1]),
        ]
    }
}

/// `*_in` es el filtro de B (entra) y `*_out` el de A (sale).
#[derive(Default, Clone, Copy)]
pub struct FilterPlan {
    pub a: Option<Sweep>,
    pub b: Option<Sweep>,
    pub riser: bool,
}

pub fn filter_plan(id: &str) -> FilterPlan {
    let low = |from, to| {
        Some(Sweep {
            kind: Kind::Low,
            from,
            to,
            start: 0.0,
        })
    };
    let high = |from, to| {
        Some(Sweep {
            kind: Kind::High,
            from,
            to,
            start: 0.0,
        })
    };
    let (low_out, low_in) = (low(20_000.0, 300.0), low(300.0, 20_000.0));
    let (high_out, high_in) = (high(20.0, 1500.0), high(1500.0, 20.0));
    let plan = |a, b| FilterPlan { a, b, riser: false };
    match id {
        "lowpass_out" => plan(low_out, None),
        "lowpass_in" => plan(None, low_in),
        "lowpass_in_lowpass_out" => plan(low_out, low_in),
        "lowpass_in_highpass_out" => plan(high_out, low_in),
        "highpass_out" => plan(high_out, None),
        "highpass_in" => plan(None, high_in),
        "highpass_in_highpass_out" => plan(high_out, high_in),
        "highpass_in_lowpass_out" => plan(low_out, high_in),
        "highpass_mid_out" => plan(high(20.0, 1500.0).map(|s| Sweep { start: 0.5, ..s }), None),
        "noise_riser_out" => FilterPlan {
            riser: true,
            ..FilterPlan::default()
        },
        _ => FilterPlan::default(),
    }
}

/// Ganancia propia de una banda; `None` sigue la curva de volumen.
#[derive(Debug, Clone, Copy, Default)]
pub struct BandGain {
    pub a: Option<f32>,
    pub b: Option<f32>,
}

#[derive(Debug, Clone, Copy, PartialEq)]
pub enum Eq {
    None,
    /// Los graves cambian de A a B en ese punto (0..1) del cruce.
    BassSwap(f32),
    ThreeBand,
    /// A pierde los graves en ese punto; B sigue el volumen.
    BassCut(f32),
    FadeOutStart,
    BassFadeOut,
}

impl Eq {
    /// `custom` y los ids desconocidos suenan como `bass_swap_center`.
    pub fn parse(id: &str) -> Self {
        match id {
            "none" => Self::None,
            "bass_swap_end" => Self::BassSwap(0.75),
            "bass_swap_start" => Self::BassSwap(0.25),
            "three_band_fade" => Self::ThreeBand,
            "bass_cut_fast" => Self::BassCut(0.15),
            "bass_cut_long" => Self::BassCut(0.6),
            "fade_out_start" => Self::FadeOutStart,
            "bass_fade_out" => Self::BassFadeOut,
            _ => Self::BassSwap(0.5),
        }
    }

    fn needs_mids(self) -> bool {
        matches!(self, Self::ThreeBand | Self::FadeOutStart)
    }

    /// Ganancias de graves, medios y agudos en `t`. `ramp` es la rampa del escalón de graves.
    fn gains(self, t: f32, ramp: f32) -> [BandGain; 3] {
        let swap = |at: f32, width: f32| {
            let up = super::volume::edge(t, at, width);
            BandGain {
                a: Some(1.0 - up),
                b: Some(up),
            }
        };
        let none = BandGain::default();
        match self {
            Self::None => [none; 3],
            Self::BassSwap(at) => [swap(at, ramp), none, none],
            Self::ThreeBand => [swap(0.7, ramp), swap(0.5, 0.1), swap(0.3, 0.2)],
            Self::BassCut(at) => {
                let cut = super::volume::edge(t, at, ramp);
                [
                    BandGain {
                        a: Some(1.0 - cut),
                        b: None,
                    },
                    none,
                    none,
                ]
            }
            Self::FadeOutStart => {
                let out = BandGain {
                    a: Some(1.0 - smooth(t / 0.25)),
                    b: None,
                };
                [out; 3]
            }
            Self::BassFadeOut => [
                BandGain {
                    a: Some(1.0 - smooth(t)),
                    b: None,
                },
                none,
                none,
            ],
        }
    }
}

struct Deck {
    low: [BassBand; 2],
    mid: [Biquad; 2],
}

impl Deck {
    fn new() -> Self {
        Self {
            low: Default::default(),
            mid: Default::default(),
        }
    }
    /// `x·gh + graves·(gl − gh) + medios·(gm − gh)`: con `gm = gh` es la fórmula de M1.
    fn band(
        &mut self,
        ch: usize,
        x: f32,
        g: f32,
        [lo, mid, hi]: [Option<f32>; 3],
        mids: Option<&Coef>,
    ) -> f32 {
        let hi = hi.unwrap_or(g);
        let low = self.low[ch].step(x);
        let mut out = x * hi + low * (lo.unwrap_or(g) - hi);
        if let Some(coef) = mids {
            let low_mid = self.mid[ch].step(coef, x);
            out += (low_mid - low) * (mid.unwrap_or(g) - hi);
        }
        out
    }
}

pub struct EqState {
    a: Deck,
    b: Deck,
    mid_coef: Coef,
}

impl EqState {
    pub fn new() -> Self {
        Self {
            a: Deck::new(),
            b: Deck::new(),
            mid_coef: Coef::new(Kind::Low, MID_CROSSOVER_HZ),
        }
    }

    pub fn blend(
        &mut self,
        eq: Eq,
        a: [f32; 2],
        b: Option<[f32; 2]>,
        (ga, gb): (f32, f32),
        t: f32,
        ramp: f32,
    ) -> [f32; 2] {
        let [lo, mid, hi] = eq.gains(t, ramp);
        let mids = eq.needs_mids().then_some(self.mid_coef);
        std::array::from_fn(|ch| {
            let mut sum = self
                .a
                .band(ch, a[ch], ga, [lo.a, mid.a, hi.a], mids.as_ref());
            if let Some(b) = b {
                sum += self
                    .b
                    .band(ch, b[ch], gb, [lo.b, mid.b, hi.b], mids.as_ref());
            }
            sum
        })
    }
}
