//! DSP de la receta de transición (M3b): volumen, EQ, filtro, efectos, bucle y beatSync, sobre el
//! fundido de `pcm.rs`. Todo lo que cuesta se reserva en `new`/`begin` (al empezar la transición,
//! no por muestra): `process` no reserva, no bloquea y lleva su estado por canal.

mod bands;
mod fx;
mod time;
pub mod volume;

use std::sync::Arc;

use librespot_playback::SAMPLE_RATE;

use crate::{analysis::TrackAnalysis, mix::TransitionRecipe};
pub(crate) use fx::LiveReverb;
pub(crate) use time::{LiveSpeed, Resampler};

const FS: f32 = SAMPLE_RATE as f32;
/// Rampa de los cortes de volumen.
const CUT_RAMP_MS: f32 = 20.0;
/// Rampa del escalón de graves (la de M1).
const BASS_RAMP_MS: f32 = 75.0;
/// Límite del cambio de velocidad de B con beatSync.
const MAX_SYNC: f32 = 0.08;

/// Lo que el motor sabe del par al planificar la mezcla.
#[derive(Clone)]
pub(crate) struct MixPlan {
    pub recipe: TransitionRecipe,
    pub a: Option<Arc<TrackAnalysis>>,
    pub b: Option<Arc<TrackAnalysis>>,
    pub a_duration_ms: u32,
}

pub(crate) struct TransitionDsp {
    volume: volume::Volume,
    eq: bands::Eq,
    eq_state: bands::EqState,
    filter_a: bands::Filter,
    filter_b: bands::Filter,
    fx: fx::Effects,
    looper: time::Looper,
    cut_ramp: f32,
    bass_ramp: f32,
    /// Velocidad de B con beatSync (1 = sin cambio).
    sync: f32,
}

impl TransitionDsp {
    /// Reserva todos los búferes (reverb, retardo); se reutiliza entre transiciones.
    pub fn new() -> Self {
        Self {
            volume: volume::Volume::Smooth,
            eq: bands::Eq::None,
            eq_state: bands::EqState::new(),
            filter_a: bands::Filter::default(),
            filter_b: bands::Filter::default(),
            fx: fx::Effects::new(),
            looper: time::Looper::default(),
            cut_ramp: 0.0,
            bass_ramp: 0.0,
            sync: 1.0,
        }
    }

    /// Arranca una transición de `frames` frames de A (coeficientes y tablas, sin reservar
    /// salvo el búfer del bucle la primera vez).
    pub fn begin(&mut self, plan: &MixPlan, frames: usize) {
        let recipe = &plan.recipe;
        let total = frames.max(1) as f32;
        let fraction = |ms: f32| ms * FS / 1000.0 / total;
        self.cut_ramp = fraction(CUT_RAMP_MS).min(0.25);
        self.bass_ramp = fraction(BASS_RAMP_MS).min(1.0);
        self.volume = volume::Volume::parse(recipe.volume);
        self.eq = bands::Eq::parse(recipe.eq);
        self.eq_state = bands::EqState::new();
        let filters = bands::filter_plan(recipe.filter);
        self.filter_a.set(filters.a);
        self.filter_b.set(filters.b);
        let bpm_a = plan.a.as_ref().map_or(0, |a| a.bpm);
        self.fx.begin(recipe.effect, bpm_a, filters.riser);
        let beats = plan.a.as_ref().map_or(&[][..], |a| &a.beats_ms);
        let fade_start_ms = if recipe.start_a_ms > 0 {
            recipe.start_a_ms as f32
        } else {
            (plan.a_duration_ms as f32 - total * 1000.0 / FS).max(0.0)
        };
        self.looper
            .begin(beats, recipe.loop_beats, fade_start_ms, frames);
        // Tempo local de cada beat y no el BPM redondeado: medio BPM de error ya se oye en 8 s.
        let tempo_a = plan
            .a
            .as_ref()
            .map_or(0.0, |a| a.tempo_at(fade_start_ms as u32));
        let tempo_b = plan
            .b
            .as_ref()
            .map_or(0.0, |b| b.tempo_at(recipe.start_b_ms));
        self.sync = if recipe.beat_sync && tempo_a > 0.0 && tempo_b > 0.0 {
            let mut ratio = tempo_a / tempo_b;
            // Un tempo a doble o mitad se empareja con el beat, no con el compás.
            if ratio > 1.5 {
                ratio /= 2.0;
            } else if ratio < 0.667 {
                ratio *= 2.0;
            }
            ratio.clamp(1.0 - MAX_SYNC, 1.0 + MAX_SYNC)
        } else {
            1.0
        };
    }

    pub fn beat_sync(&self) -> bool {
        (self.sync - 1.0).abs() > 1e-3
    }

    /// Velocidad de lectura de B: `sync` hasta el 60 % del cruce, de vuelta a 1 hacia el 85 % y,
    /// desde ahí, un ajuste mínimo para que la fase de lectura termine en un frame entero de B
    /// justo cuando A se acaba (`remaining` frames de A tras este): B continúa sin salto.
    pub fn b_rate(&self, t: f32, remaining: usize, phase: f32) -> f32 {
        if !self.beat_sync() {
            return 1.0;
        }
        if t < 0.85 {
            return 1.0 + (self.sync - 1.0) * (1.0 - volume::smooth((t - 0.6) / 0.25));
        }
        1.0 + (1.0 - phase).clamp(0.0, 1.0) / (remaining + 1) as f32
    }

    /// Un frame del cruce: `a` y `b` crudos y el progreso `t` (0..1).
    pub fn process(&mut self, a: [f32; 2], b: Option<[f32; 2]>, t: f32) -> [f32; 2] {
        let a = self.looper.process(a);
        let a = self.filter_a.process(a, t);
        let b = b.map(|b| self.filter_b.process(b, t));
        let (ga, gb) = volume::gains(self.volume, t, self.cut_ramp);
        let ga = ga * self.fx.cut_gain(t, self.cut_ramp);
        let mut out = if self.eq == bands::Eq::None {
            let b = b.unwrap_or([0.0; 2]);
            [a[0] * ga + b[0] * gb, a[1] * ga + b[1] * gb]
        } else {
            self.eq_state
                .blend(self.eq, a, b, (ga, gb), t, self.bass_ramp)
        };
        let wet = self.fx.process(a, t, self.cut_ramp);
        out[0] += wet[0];
        out[1] += wet[1];
        out
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::mix;

    const SECOND: usize = SAMPLE_RATE as usize;
    const BASE: TransitionRecipe = TransitionRecipe {
        mode: "manual",
        preset: "custom",
        duration_ms: 1000,
        start_a_ms: 0,
        start_b_ms: 0,
        volume: "overlap",
        eq: "none",
        filter: "none",
        effect: "none",
        loop_beats: 0,
        beat_sync: false,
        curve: "lineal",
    };

    fn sine(n: usize, hz: f64, amp: f32) -> f32 {
        (f64::from(amp) * (std::f64::consts::TAU * hz * n as f64 / SECOND as f64).sin()) as f32
    }
    fn plan(recipe: TransitionRecipe, bpm: u32, beats: Vec<u32>, frames: usize) -> MixPlan {
        MixPlan {
            recipe,
            a: Some(Arc::new(TrackAnalysis {
                bpm,
                beats_ms: beats,
                ..Default::default()
            })),
            b: None,
            a_duration_ms: (frames * 1000 / SECOND) as u32,
        }
    }
    fn render_with(
        plan: &MixPlan,
        frames: usize,
        a: impl Fn(usize) -> [f32; 2],
        b: impl Fn(usize) -> [f32; 2],
    ) -> Vec<[f32; 2]> {
        let mut dsp = TransitionDsp::new();
        dsp.begin(plan, frames);
        (0..frames)
            .map(|n| dsp.process(a(n), Some(b(n)), (n as f32 + 0.5) / frames as f32))
            .collect()
    }
    fn render(
        recipe: TransitionRecipe,
        frames: usize,
        a: impl Fn(usize) -> [f32; 2],
        b: impl Fn(usize) -> [f32; 2],
    ) -> Vec<[f32; 2]> {
        render_with(&plan(recipe, 0, vec![], frames), frames, a, b)
    }
    /// Amplitud de `hz` en el canal `ch`, entre las fracciones `from` y `to` de la salida.
    fn amp(out: &[[f32; 2]], from: f32, to: f32, ch: usize, hz: f64) -> f64 {
        let (start, end) = (
            (out.len() as f32 * from) as usize,
            (out.len() as f32 * to) as usize,
        );
        let (mut re, mut im) = (0.0, 0.0);
        for (i, frame) in out[start..end].iter().enumerate() {
            let phase = std::f64::consts::TAU * hz * (start + i) as f64 / SECOND as f64;
            re += f64::from(frame[ch]) * phase.cos();
            im += f64::from(frame[ch]) * phase.sin();
        }
        re.hypot(im) * 2.0 / (end - start) as f64
    }
    fn max_jump(out: &[[f32; 2]]) -> f32 {
        out.windows(2)
            .flat_map(|p| [(p[1][0] - p[0][0]).abs(), (p[1][1] - p[0][1]).abs()])
            .fold(0.0, f32::max)
    }
    fn rms(out: &[[f32; 2]], from: f32, to: f32) -> f32 {
        let (start, end) = (
            (out.len() as f32 * from) as usize,
            (out.len() as f32 * to) as usize,
        );
        let sum: f32 = out[start..end]
            .iter()
            .map(|f| f[0] * f[0] + f[1] * f[1])
            .sum();
        (sum / (2 * (end - start)) as f32).sqrt()
    }
    /// A en el canal izquierdo, B en el derecho, cada uno con `hz` a 0,2 de amplitud.
    fn tones(hz: &'static [f64]) -> (impl Fn(usize) -> [f32; 2], impl Fn(usize) -> [f32; 2]) {
        let tone = move |n| hz.iter().map(|&h| sine(n, h, 0.2)).sum::<f32>();
        (move |n| [tone(n), 0.0], move |n| [0.0, tone(n)])
    }

    #[test]
    fn default_recipe_is_the_m1_blend_bit_for_bit() {
        let base = TransitionRecipe {
            volume: "smooth_crossfade",
            ..BASE
        };
        let frames = SECOND;
        let a = |n| [sine(n, 300.0, 0.5), sine(n, 70.0, 0.4)];
        let b = |n| [sine(n, 900.0, 0.3), sine(n, 1100.0, 0.5)];
        let out = render(base, frames, a, b);
        for (n, got) in out.iter().enumerate() {
            let (ga, gb) = mix::gains((n as f32 + 0.5) / frames as f32);
            let (a, b) = (a(n), b(n));
            assert_eq!(
                *got,
                [a[0] * ga + b[0] * gb, a[1] * ga + b[1] * gb],
                "frame {n}"
            );
        }
    }

    #[test]
    fn eq_presets_move_each_band_to_where_they_promise() {
        let (a, b) = tones(&[60.0, 1000.0, 6000.0]);
        let run = |eq| render(TransitionRecipe { eq, ..BASE }, SECOND, &a, &b);
        let rel = |out: &[[f32; 2]], from, to, ch, hz| amp(out, from, to, ch, hz) / 0.2;

        let center = run("bass_swap_center");
        assert!(rel(&center, 0.1, 0.25, 0, 60.0) > 0.9 && rel(&center, 0.1, 0.25, 1, 60.0) < 0.15);
        assert!(rel(&center, 0.75, 0.9, 0, 60.0) < 0.15 && rel(&center, 0.75, 0.9, 1, 60.0) > 0.9);
        for hz in [1000.0, 6000.0] {
            for (from, to) in [(0.1, 0.25), (0.75, 0.9)] {
                assert!(
                    (rel(&center, from, to, 0, hz) - 1.0).abs() < 0.1,
                    "agudos de A {hz}"
                );
            }
        }
        // custom = bass_swap_center.
        assert_eq!(run("custom"), center);

        let end = run("bass_swap_end");
        assert!(rel(&end, 0.4, 0.6, 0, 60.0) > 0.9 && rel(&end, 0.82, 0.92, 0, 60.0) < 0.15);
        let start = run("bass_swap_start");
        assert!(rel(&start, 0.05, 0.15, 0, 60.0) > 0.9 && rel(&start, 0.4, 0.6, 0, 60.0) < 0.15);

        let three = run("three_band_fade");
        // agudos primero (0,3), medios (0,5) y graves (0,7).
        let band = |from, to, hz| rel(&three, from, to, 0, hz);
        // Los 6 kHz se cuelan un 15 % por la banda de medios (paso bajo de 2,5 kHz de segundo orden).
        assert!(
            band(0.42, 0.46, 6000.0) < 0.2
                && band(0.42, 0.46, 1000.0) > 0.8
                && band(0.42, 0.46, 60.0) > 0.9
        );
        // La banda de graves de M1 es el complemento de un paso alto: a 1 kHz deja pasar ≈ 28 %.
        assert!(band(0.58, 0.62, 1000.0) < 0.35 && band(0.58, 0.62, 60.0) > 0.9);
        assert!(band(0.8, 0.9, 60.0) < 0.15 && rel(&three, 0.8, 0.9, 1, 60.0) > 0.9);

        let fast = run("bass_cut_fast");
        assert!(rel(&fast, 0.28, 0.34, 0, 60.0) < 0.15 && rel(&fast, 0.28, 0.34, 0, 1000.0) > 0.9);
        let long = run("bass_cut_long");
        assert!(rel(&long, 0.3, 0.4, 0, 60.0) > 0.9 && rel(&long, 0.7, 0.8, 0, 60.0) < 0.15);

        let early = run("fade_out_start");
        for hz in [60.0, 1000.0, 6000.0] {
            assert!(rel(&early, 0.35, 0.45, 0, hz) < 0.1, "A conserva {hz}");
        }
        let fade = run("bass_fade_out");
        assert!((rel(&fade, 0.45, 0.55, 0, 60.0) - 0.5).abs() < 0.15);
        assert!(rel(&fade, 0.85, 0.95, 0, 60.0) < 0.1);

        // none no toca nada: A y B siguen solo el volumen (overlap = plena).
        let none = run("none");
        assert!((rel(&none, 0.4, 0.6, 0, 60.0) - 1.0).abs() < 0.05);
    }

    #[test]
    fn eq_presets_do_not_click() {
        let (a, b) = tones(&[60.0, 1000.0]);
        // El paso natural de 60 Hz + 1 kHz a 0,2 de amplitud es ≈ 0,03.
        for eq in [
            "bass_swap_center",
            "bass_swap_end",
            "bass_swap_start",
            "three_band_fade",
            "bass_cut_fast",
            "bass_cut_long",
            "fade_out_start",
            "bass_fade_out",
            "none",
        ] {
            let out = render(TransitionRecipe { eq, ..BASE }, SECOND, &a, &b);
            assert!(max_jump(&out) < 0.06, "{eq}: salto {}", max_jump(&out));
        }
    }

    #[test]
    fn filters_sweep_the_band_they_name_and_never_click() {
        let (a, b) = tones(&[200.0, 8000.0]);
        let run = |filter| render(TransitionRecipe { filter, ..BASE }, SECOND, &a, &b);
        let rel = |out: &[[f32; 2]], from, to, ch, hz| amp(out, from, to, ch, hz) / 0.2;
        let (early, late) = ((0.02, 0.1), (0.85, 0.95));

        let low_out = run("lowpass_out");
        assert!(rel(&low_out, early.0, early.1, 0, 8000.0) > 0.8);
        assert!(rel(&low_out, late.0, late.1, 0, 8000.0) < 0.15);
        assert!(rel(&low_out, late.0, late.1, 0, 200.0) > 0.8);
        let low_in = run("lowpass_in");
        assert!(rel(&low_in, early.0, early.1, 1, 8000.0) < 0.3);
        assert!(rel(&low_in, late.0, late.1, 1, 8000.0) > 0.7);
        let high_out = run("highpass_out");
        assert!(rel(&high_out, early.0, early.1, 0, 200.0) > 0.9);
        assert!(rel(&high_out, late.0, late.1, 0, 200.0) < 0.15);
        assert!(rel(&high_out, late.0, late.1, 0, 8000.0) > 0.9);
        let high_in = run("highpass_in");
        assert!(rel(&high_in, early.0, early.1, 1, 200.0) < 0.1);
        assert!(rel(&high_in, late.0, late.1, 1, 200.0) > 0.9);

        // `X_in_Y_out`: X es el filtro de B y Y el de A.
        let combo = run("lowpass_in_highpass_out");
        assert!(
            rel(&combo, early.0, early.1, 1, 8000.0) < 0.3
                && rel(&combo, late.0, late.1, 0, 200.0) < 0.15
        );
        let combo = run("highpass_in_lowpass_out");
        assert!(
            rel(&combo, early.0, early.1, 1, 200.0) < 0.1
                && rel(&combo, late.0, late.1, 0, 8000.0) < 0.15
        );
        let combo = run("lowpass_in_lowpass_out");
        assert!(
            rel(&combo, early.0, early.1, 1, 8000.0) < 0.3
                && rel(&combo, late.0, late.1, 0, 8000.0) < 0.15
        );
        let combo = run("highpass_in_highpass_out");
        assert!(
            rel(&combo, early.0, early.1, 1, 200.0) < 0.1
                && rel(&combo, late.0, late.1, 0, 200.0) < 0.15
        );

        let mid = run("highpass_mid_out");
        assert!(rel(&mid, 0.3, 0.45, 0, 200.0) > 0.9 && rel(&mid, late.0, late.1, 0, 200.0) < 0.25);
        assert_eq!(run("none"), render(BASE, SECOND, &a, &b));

        let slow = |n| [sine(n, 440.0, 0.3), sine(n, 440.0, 0.3)];
        for filter in [
            "lowpass_out",
            "lowpass_in",
            "lowpass_in_lowpass_out",
            "lowpass_in_highpass_out",
            "highpass_out",
            "highpass_in",
            "highpass_in_highpass_out",
            "highpass_in_lowpass_out",
            "highpass_mid_out",
        ] {
            let out = render(TransitionRecipe { filter, ..BASE }, SECOND, slow, slow);
            assert!(max_jump(&out) < 0.2, "{filter}: salto {}", max_jump(&out));
            assert!(out.iter().flatten().all(|x| x.is_finite() && x.abs() < 1.0));
        }
    }

    #[test]
    fn noise_riser_rises_stays_low_and_ends_silent() {
        let silent = |_| [0.0; 2];
        let recipe = TransitionRecipe {
            filter: "noise_riser_out",
            ..BASE
        };
        let out = render(recipe, SECOND * 2, silent, silent);
        let (low, mid, high) = (
            rms(&out, 0.1, 0.2),
            rms(&out, 0.4, 0.5),
            rms(&out, 0.7, 0.8),
        );
        assert!(low < mid && mid < high, "{low} {mid} {high}");
        assert!(out.iter().flatten().all(|x| x.abs() <= 0.2));
        assert!(rms(&out, 0.99, 1.0) < 0.01 && out[0] == [0.0; 2]);
        // Ascendente: más energía de agudos que de graves al final.
        assert!(amp(&out, 0.7, 0.8, 0, 8000.0) > 2.0 * amp(&out, 0.7, 0.8, 0, 100.0));
    }

    #[test]
    fn echo_repeats_at_the_beat_distance_of_a_with_its_feedback() {
        let frames = SECOND * 4;
        let impulse_at = |n0: usize| move |n: usize| if n == n0 { [0.5, 0.0] } else { [0.0; 2] };
        let silent = |_| [0.0; 2];
        // (efecto, BPM de A, retardo esperado en frames, realimentación, instante del impulso).
        for (id, bpm, delay, feedback, at) in [
            ("echo_one_end_cut", 240, 11_025, 0.5, 0.70),
            ("echo_half_end_cut", 120, 11_025, 0.5, 0.70),
            ("delay_half_end_cut", 120, 11_025, 0.35, 0.70),
            ("echo_three_quarter_end_cut", 120, 16_537, 0.5, 0.70),
            ("echo_half_end_out", 120, 11_025, 0.5, 0.75),
            ("echo_one_end_out", 0, 22_050, 0.5, 0.75), // sin BPM: 120
        ] {
            let n0 = (frames as f32 * at) as usize;
            let recipe = TransitionRecipe { effect: id, ..BASE };
            let with = render_with(
                &plan(recipe, bpm, vec![], frames),
                frames,
                impulse_at(n0),
                silent,
            );
            let without = render(BASE, frames, impulse_at(n0), silent);
            let wet = |n: usize| with[n][0] - without[n][0];
            assert!(
                wet(n0 - 1).abs() < 1e-6 && wet(n0).abs() < 1e-6,
                "{id}: nada antes del eco"
            );
            let first = wet(n0 + delay);
            assert!(
                (first - 0.5 * 0.8).abs() < 0.01,
                "{id}: eco a {delay}: {first}"
            );
            assert!(
                wet(n0 + delay - 1).abs() < 1e-6 && wet(n0 + delay + 1).abs() < 1e-6,
                "{id}"
            );
            if n0 + 2 * delay < frames * 9 / 10 {
                let second = wet(n0 + 2 * delay);
                assert!(
                    (second - first * feedback).abs() < 0.01,
                    "{id}: realimentación {second}"
                );
            }
        }
    }

    #[test]
    fn reverb_leaves_a_decaying_tail_only_after_its_send_starts() {
        let frames = SECOND * 3;
        let a = |n| [sine(n, 440.0, 0.3), sine(n, 440.0, 0.3)];
        let silent = |_| [0.0; 2];
        for (id, from) in [
            ("reverb_end_cut", 0.62),
            ("reverb_end_out", 0.65),
            ("reverb_center_out", 0.45),
        ] {
            let with = render(TransitionRecipe { effect: id, ..BASE }, frames, a, silent);
            let without = render(BASE, frames, a, silent);
            let wet: Vec<_> = with
                .iter()
                .zip(&without)
                .map(|(w, d)| [w[0] - d[0], w[1] - d[1]])
                .collect();
            assert!(
                rms(&wet[..(frames as f32 * from) as usize], 0.0, 1.0) < 1e-6,
                "{id}: solo desde su envío"
            );
            assert!(rms(&wet, 0.8, 0.85) > 0.01, "{id}: hay reverberación");
            assert!(*wet.last().unwrap() == [0.0; 2] || rms(&wet, 0.995, 1.0) < 0.01);
            assert!(max_jump(&with) < 0.15, "{id}: salto {}", max_jump(&with));
        }
        // El corte deja una cola que decae; la variante de salida sigue alimentada.
        let cut = render(
            TransitionRecipe {
                effect: "reverb_end_cut",
                ..BASE
            },
            frames,
            a,
            silent,
        );
        let plain = render(BASE, frames, a, silent);
        let tail: Vec<_> = cut
            .iter()
            .zip(&plain)
            .map(|(w, d)| [w[0] - d[0], 0.0])
            .collect();
        assert!(rms(&tail, 0.86, 0.89) > 0.0);
        let dry = |out: &[[f32; 2]]| rms(out, 0.85, 0.89);
        assert!(dry(&cut) < dry(&plain) + 0.5, "sanity");
    }

    #[test]
    fn effects_cut_a_only_in_their_cut_variants() {
        let mut fx = fx::Effects::new();
        fx.begin("echo_half_end_cut", 120, false);
        assert_eq!((fx.cut_gain(0.6, 0.01), fx.cut_gain(0.9, 0.01)), (1.0, 0.0));
        fx.begin("echo_half_end_out", 120, false);
        assert_eq!(fx.cut_gain(0.9, 0.01), 1.0);
        fx.begin("none", 120, false);
        assert_eq!(fx.cut_gain(0.9, 0.01), 1.0);
    }

    #[test]
    fn loop_repeats_the_chosen_beats_of_a_and_ignores_missing_beats() {
        let frames = SECOND * 4;
        let beats: Vec<u32> = (0..8).map(|k| k * 500).collect();
        // Ruido determinista sin periodicidad propia.
        let noise = |n: usize| {
            [
                (((n * 2_654_435_761) >> 7) & 1023) as f32 / 1024.0 - 0.5,
                0.0,
            ]
        };
        let silent = |_| [0.0; 2];
        let looped = |loop_beats, beats: Vec<u32>, a_duration: usize| {
            let recipe = TransitionRecipe { loop_beats, ..BASE };
            let mut plan = plan(recipe, 120, beats, frames);
            plan.a_duration_ms = a_duration as u32;
            render_with(&plan, frames, noise, silent)
        };
        for (beats_n, length) in [(1, 22_050), (2, 44_100), (4, 88_200)] {
            let out = looped(beats_n, beats.clone(), 4000);
            let engage = length;
            assert!(
                (0..engage).all(|n| out[n] == noise(n)),
                "{beats_n}: antes del bucle suena A"
            );
            // Tras el micro-fundido de enganche, cada vuelta es idéntica y copia el tramo capturado.
            for n in engage + 200..frames - length - 1500 {
                assert_eq!(out[n], out[n + length], "{beats_n} beats: {n}");
            }
            for i in 200..(length - 200).min(frames - 1600 - engage) {
                assert_eq!(out[engage + i], noise(i), "{beats_n} beats: copia {i}");
            }
            if engage + length + 5000 < frames - 2000 {
                assert!(out[engage + length + 5000] != noise(engage + length + 5000));
            }
            let sine_out = {
                let recipe = TransitionRecipe {
                    loop_beats: beats_n,
                    ..BASE
                };
                let sine = |n| [sine(n, 100.0, 0.5), 0.0];
                render_with(&plan_for(recipe, &beats, frames), frames, sine, silent)
            };
            assert!(
                max_jump(&sine_out) < 0.05,
                "{beats_n}: los bordes del bucle no hacen clic"
            );
        }
        // El primer beat tras el inicio del cruce (300 ms de A ya sonaron): el bucle empieza en 500 ms.
        let late = looped(2, beats.clone(), 4300);
        let (start, length) = (8_820, 44_100);
        assert!((0..start + length).all(|n| late[n] == noise(n)));
        assert_eq!(late[start + length + 3000], noise(start + 3000));
        // Demasiado largo para caber, sin beats o sin análisis: A pasa tal cual.
        for out in [looped(16, beats, 4000), looped(2, vec![], 4000)] {
            assert!((0..frames - 1600).all(|n| out[n] == noise(n)));
        }
    }

    fn plan_for(recipe: TransitionRecipe, beats: &[u32], frames: usize) -> MixPlan {
        plan(recipe, 120, beats.to_vec(), frames)
    }

    #[test]
    fn beat_sync_speeds_b_up_to_a_and_lands_on_a_whole_frame() {
        let frames = SECOND * 2;
        let b_plan = |bpm_a, bpm_b, sync| {
            let mut plan = plan(
                TransitionRecipe {
                    beat_sync: sync,
                    ..BASE
                },
                bpm_a,
                vec![],
                frames,
            );
            plan.b = Some(Arc::new(TrackAnalysis {
                bpm: bpm_b,
                ..Default::default()
            }));
            let mut dsp = TransitionDsp::new();
            dsp.begin(&plan, frames);
            dsp
        };
        // Rapidez = BPM de A / BPM de B, limitada a ±8 %; a doble tempo se empareja con el beat.
        assert!((b_plan(120, 118, true).sync - 120.0 / 118.0).abs() < 1e-6);
        assert!((b_plan(120, 100, true).sync - 1.08).abs() < 1e-6);
        assert!((b_plan(100, 120, true).sync - 0.92).abs() < 1e-6);
        assert!(!b_plan(120, 240, true).beat_sync());
        assert!(!b_plan(120, 118, false).beat_sync());
        assert!(!b_plan(0, 118, true).beat_sync());

        // Como en pcm.rs: B se lee a `rate` y A manda cuánto dura el cruce.
        let dsp = b_plan(120, 111, true);
        let source = |n: usize| [sine(n, 441.0, 0.5), 0.0];
        let (mut pulled, mut out, mut rs) = (0usize, Vec::new(), Resampler::default());
        for n in 0..frames {
            while rs.wants() {
                rs.feed(source(pulled));
                pulled += 1;
            }
            let t = (n as f32 + 0.5) / frames as f32;
            let rate = dsp.b_rate(t, frames - 1 - n, rs.phase());
            if n == frames / 4 {
                assert!(
                    (rate - dsp.sync).abs() < 1e-6,
                    "velocidad plena a mitad del cruce"
                );
            }
            out.push(rs.output(rate));
        }
        let crossings = |range: std::ops::Range<usize>| {
            out[range]
                .windows(2)
                .filter(|w| w[0][0] <= 0.0 && w[1][0] > 0.0)
                .count()
        };
        // 441 Hz: 100 frames por periodo en B; con rapidez 1,0811 el periodo medido es 92,5.
        let fast = crossings(SECOND / 4..SECOND * 3 / 4);
        let expected = (SECOND / 2) as f32 * dsp.sync / 100.0;
        assert!(
            (fast as f32 - expected).abs() <= 2.0,
            "{fast} vs {expected}"
        );
        let slow = crossings(frames - SECOND / 5..frames);
        assert!(
            (slow as f32 - (SECOND / 5) as f32 / 100.0).abs() <= 2.0,
            "vuelve a 1,0: {slow}"
        );
        // B termina en un frame entero: lo siguiente que lee pcm.rs es la muestra que continúa.
        let end = rs.phase();
        assert!((end - end.round()).abs() < 1e-3, "fase final {end}");
        assert!(max_jump(&out) < 0.07, "salto {}", max_jump(&out));
    }

    /// Receta más cara que cabe a la vez: EQ de 3 bandas, filtro, reverb, bucle y beatSync.
    #[test]
    #[ignore = "benchmark: cargo test --release -p velo-player -- --ignored dsp_cost"]
    fn dsp_cost() {
        let frames = SECOND * 6;
        let beats: Vec<u32> = (0..64).map(|k| k * 500).collect();
        let recipe = TransitionRecipe {
            eq: "three_band_fade",
            filter: "highpass_in_lowpass_out",
            effect: "reverb_end_out",
            loop_beats: 2,
            beat_sync: true,
            volume: "smooth_crossfade",
            ..BASE
        };
        let mut plan = plan(recipe, 120, beats, frames);
        plan.b = Some(Arc::new(TrackAnalysis {
            bpm: 126,
            ..Default::default()
        }));
        let mut dsp = TransitionDsp::new();
        let start = std::time::Instant::now();
        let mut acc = 0.0;
        for _ in 0..10 {
            dsp.begin(&plan, frames);
            let mut rs = Resampler::default();
            let mut pulled = 0usize;
            for n in 0..frames {
                while rs.wants() {
                    rs.feed([sine(pulled, 220.0, 0.3), sine(pulled, 330.0, 0.3)]);
                    pulled += 1;
                }
                let t = (n as f32 + 0.5) / frames as f32;
                let b = rs.output(dsp.b_rate(t, frames - 1 - n, rs.phase()));
                let a = [sine(n, 110.0, 0.3), sine(n, 165.0, 0.3)];
                let out = dsp.process(a, Some(b), t);
                acc += out[0] + out[1];
            }
        }
        let elapsed = start.elapsed().as_secs_f64();
        let ratio = elapsed / 60.0;
        println!(
            "dsp_cost: {elapsed:.3} s para 60 s de audio ({:.3} % del tiempo real) {acc}",
            ratio * 100.0
        );
        assert!(
            ratio < 0.02,
            "el DSP cuesta {:.2} % del tiempo real",
            ratio * 100.0
        );
    }
}
