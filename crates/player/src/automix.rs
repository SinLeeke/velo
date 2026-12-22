//! «Auto» de Mezclar: decide la transición de un par de canciones con criterio de DJ, a partir
//! del análisis de Spotify (pulso, tono Camelot y onda de 3 bandas). Funciones puras y sin
//! reservar memoria en `plan` (también corre en el hilo de audio, desde los eventos del sink).

use crate::{
    analysis::{TrackAnalysis, WAVEFORM_POINTS, Waveform},
    mix::{MixConfig, TransitionRecipe},
};

/// Topes del recorte: cola de A que no suena e introducción de B que se salta.
const MAX_CUT_A_MS: u32 = 12_000;
const MAX_SKIP_B_MS: u32 = 8_000;
const MAX_FADE_MS: u32 = MixConfig::MAX_SECONDS * 1000;
const MIN_FADE_MS: u32 = 1_000;
/// Lo más lejos de su final físico que A puede empezar a salir.
pub const MAX_LEAD_MS: u32 = MAX_CUT_A_MS + MAX_FADE_MS;
/// Por debajo de esto una canción (interludio, skit) se respeta entera.
const SHORT_MS: u32 = 60_000;
/// Cola e introducción «muertas»: por debajo de esta fracción del nivel habitual (percentil 75).
const DEAD_TAIL: f32 = 0.2;
const DEAD_INTRO: f32 = 0.15;
/// Si el primer beat de B llega más tarde que esto tras empezar la música, no hay pulso al que
/// alinearse: la introducción se conserva.
const MAX_BEAT_WAIT_MS: u32 = 4_000;
const TEMPO_TOLERANCE: f32 = 0.08;
const CLASH_MS: u32 = 4_000;
const OFFBEAT_MS: u32 = 4_000;
const OFFBEAT_INTENSE_MS: u32 = 3_000;
/// Desfase tolerable entre los pulsos cuando B ya volvió a su velocidad (85 % del cruce).
const MAX_DRIFT_MS: f32 = 45.0;
const CALM: f32 = 0.38;
const INTENSE: f32 = 0.6;
const ENERGY_STEP: f32 = 0.22;

pub const NO_ANALYSIS: &str = "Sin análisis: fundido clásico";

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct AutoPlan {
    /// Incluye dónde empieza a salir A (`start_a_ms`, 0 = lo justo para acabar con su final
    /// físico) y dónde entra B (`start_b_ms`).
    pub recipe: TransitionRecipe,
    /// Motivo legible, en español.
    pub reason: &'static str,
}

impl AutoPlan {
    /// El fundido de siempre: el sink no necesita DSP ni puntos propios.
    pub fn is_classic(&self) -> bool {
        self.recipe.start_a_ms == 0
    }
}

pub fn plan(
    a: &TrackAnalysis,
    dur_a_ms: u32,
    b: &TrackAnalysis,
    dur_b_ms: u32,
    seconds: u32,
) -> AutoPlan {
    let seconds = seconds.clamp(MixConfig::MIN_SECONDS, MixConfig::MAX_SECONDS);
    let cap = MAX_FADE_MS.min(dur_a_ms.min(dur_b_ms) / 3);
    let wanted = (seconds * 1000).min(cap);
    let mut recipe = TransitionRecipe {
        mode: "auto",
        preset: "auto",
        duration_ms: wanted,
        start_a_ms: 0,
        start_b_ms: 0,
        volume: "smooth_crossfade",
        eq: "none",
        filter: "none",
        effect: "none",
        loop_beats: 0,
        beat_sync: false,
        curve: "lineal",
    };
    if (a.is_empty() && b.is_empty()) || cap < MIN_FADE_MS {
        return AutoPlan {
            recipe,
            reason: NO_ANALYSIS,
        };
    }

    let end_a = music_end(a, dur_a_ms);
    let intro_b = music_start(b, dur_b_ms);
    let near_end = end_a.saturating_sub(MAX_FADE_MS);
    let energy_a = section_energy(a, dur_a_ms, near_end, end_a);
    let energy_b = section_energy(b, dur_b_ms, intro_b, intro_b + MAX_FADE_MS);
    let intense_a = energy_a.is_some_and(|e| e >= INTENSE);
    let pair = energy_a.zip(energy_b);
    let calm = pair.is_some_and(|(a, b)| a <= CALM && b <= CALM);
    let rising = pair.is_some_and(|(a, b)| b - a > ENERGY_STEP);
    let falling = pair.is_some_and(|(a, b)| a - b > ENERGY_STEP);
    let keys = keys_match(a.camelot_key, b.camelot_key);
    let clash = keys == Some(false);

    let beat_b = entry_beat(b, dur_b_ms, intro_b);
    let ratio = tempo_ratio(a.tempo_at(near_end), b.tempo_at(intro_b));
    let same_tempo = ratio.map(|r| (r - 1.0).abs() <= TEMPO_TOLERANCE);

    let mut target = wanted;
    if clash {
        target = target.min(CLASH_MS);
    }
    if same_tempo == Some(false) && !calm {
        target = target.min(if intense_a {
            OFFBEAT_INTENSE_MS
        } else {
            OFFBEAT_MS
        });
    }
    // Con sincronía B vuelve a su velocidad dentro del cruce: cuanto más se estira, más breve.
    let synced_cap = ratio.map_or(cap, |r| {
        cap.min((MAX_DRIFT_MS / ((r - 1.0).abs() * 0.125).max(1e-4)) as u32)
    });
    let wants_sync = same_tempo == Some(true) && beat_b.is_some();
    let mut exit = exit_beats(
        a,
        dur_a_ms,
        end_a,
        target,
        if wants_sync { synced_cap } else { cap },
    );
    let synced = wants_sync && exit.is_some();
    if exit.is_none() && wants_sync {
        exit = exit_beats(a, dur_a_ms, end_a, target, cap);
    }
    let (start_a, duration) = exit.unwrap_or_else(|| (end_a.saturating_sub(target).max(1), target));
    recipe.start_a_ms = start_a;
    recipe.duration_ms = duration;
    recipe.start_b_ms = beat_b.unwrap_or(intro_b);
    recipe.beat_sync = synced;

    // Dos bajos a la vez embarran; solo dos canciones tranquilas se funden enteras.
    if synced || !calm {
        recipe.eq = "bass_swap_center";
        recipe.curve = "graves";
    }
    if same_tempo == Some(false) && !calm {
        recipe.filter = if intense_a {
            "highpass_out"
        } else {
            "lowpass_out"
        };
        if intense_a {
            recipe.effect = "echo_half_end_out";
        }
    } else if clash {
        // A pierde cuerpo mientras entra B: las melodías no se pisan.
        recipe.filter = "highpass_out";
    } else if rising {
        recipe.filter = "lowpass_in";
    } else if falling {
        recipe.filter = "lowpass_out";
        recipe.effect = "reverb_end_out";
    }

    let reason = match (synced, same_tempo, keys) {
        (true, _, Some(true)) => "Mismo pulso y tonos compatibles",
        (true, _, Some(false)) => "Mismo pulso, pero los tonos chocan: cruce breve con filtro",
        (true, _, None) => "Mismo pulso",
        _ if calm => "Dos canciones tranquilas: fundido suave",
        (_, Some(false), _) if intense_a => "Pulsos distintos: salida corta con eco",
        (_, Some(false), _) => "Pulsos distintos: cruce corto y limpio",
        (_, _, Some(false)) => "Los tonos chocan: cruce breve con filtro",
        _ if rising => "De calma a intensa: entra creciendo",
        _ if falling => "De intensa a calma: sale con reverberación",
        (_, _, Some(true)) => "Tonos compatibles",
        _ if end_a < dur_a_ms || intro_b > 0 => "Sin silencios entre canciones",
        _ => "Fundido suave",
    };
    AutoPlan { recipe, reason }
}

/// Cota de lo que A puede necesitar en cola cuando aún no se sabe qué canción sigue.
pub fn max_lead_ms(a: &TrackAnalysis, dur_a_ms: u32) -> u32 {
    if a.is_empty() {
        return 0;
    }
    let trimmed = dur_a_ms - music_end(a, dur_a_ms);
    let bar = if a.beats_ms.is_empty() {
        0
    } else {
        MAX_BEAT_WAIT_MS
    };
    (trimmed + bar).min(MAX_CUT_A_MS) + MAX_FADE_MS.min(dur_a_ms / 3)
}

/// Nivel por tramo (media de las bandas), sin reservar: la onda tiene como mucho 256 puntos.
struct Envelope {
    points: [f32; WAVEFORM_POINTS],
    len: usize,
}

impl Envelope {
    fn new(wave: &Waveform) -> Option<Self> {
        let bands = [&wave.low, &wave.mid, &wave.high];
        let len = bands.iter().map(|b| b.len()).max()?.min(WAVEFORM_POINTS);
        let used = bands.iter().filter(|b| !b.is_empty()).count();
        if len == 0 {
            return None;
        }
        let mut points = [0.0; WAVEFORM_POINTS];
        for (i, point) in points[..len].iter_mut().enumerate() {
            let sum: f32 = bands
                .iter()
                .filter(|b| !b.is_empty())
                .map(|b| b[i * b.len() / len])
                .sum();
            *point = sum / used as f32;
        }
        Some(Self { points, len })
    }
    fn levels(&self) -> &[f32] {
        &self.points[..self.len]
    }
    /// Percentil 75: el nivel habitual de la canción, inmune a picos sueltos y a silencios.
    fn usual(&self) -> f32 {
        let mut sorted = self.points;
        let sorted = &mut sorted[..self.len];
        sorted.sort_unstable_by(f32::total_cmp);
        sorted[(self.len * 3 / 4).min(self.len - 1)]
    }
    fn at(&self, index: usize, dur_ms: u32) -> u32 {
        (index as u64 * u64::from(dur_ms) / self.len as u64) as u32
    }
}

/// Dónde acaba la música de A: antes de su silencio o de la cola del fade.
fn music_end(track: &TrackAnalysis, dur_ms: u32) -> u32 {
    let Some(wave) = Envelope::new(&track.waveform).filter(|_| dur_ms >= SHORT_MS) else {
        return dur_ms;
    };
    let floor = wave.usual() * DEAD_TAIL;
    let last = wave.levels().iter().rposition(|&v| v > floor);
    last.map_or(dur_ms, |i| {
        wave.at(i + 1, dur_ms).max(dur_ms - MAX_CUT_A_MS)
    })
}

/// Dónde empieza la música de B: tras su introducción muerta.
fn music_start(track: &TrackAnalysis, dur_ms: u32) -> u32 {
    let Some(wave) = Envelope::new(&track.waveform).filter(|_| dur_ms >= SHORT_MS) else {
        return 0;
    };
    let floor = wave.usual() * DEAD_INTRO;
    let first = wave.levels().iter().position(|&v| v > floor);
    first.map_or(0, |i| wave.at(i, dur_ms).min(MAX_SKIP_B_MS))
}

/// Energía de un tramo: la de la canción, corregida por lo fuerte que suena ahí.
fn section_energy(track: &TrackAnalysis, dur_ms: u32, from: u32, to: u32) -> Option<f32> {
    let energy = track.energy()?;
    let wave = Envelope::new(&track.waveform)?;
    let index = |ms: u32| (u64::from(ms) * wave.len as u64 / u64::from(dur_ms.max(1))) as usize;
    let start = index(from).min(wave.len - 1);
    let section = &wave.levels()[start..index(to).clamp(start + 1, wave.len)];
    let mean = |values: &[f32]| values.iter().sum::<f32>() / values.len() as f32;
    Some((energy * mean(section) / mean(wave.levels()).max(1e-6)).clamp(0.0, 1.0))
}

/// Cruce de 4, 8 o 16 beats de A, el más cercano a `target`, que acaba lo más tarde posible antes
/// del final de su música; mejor si empieza en un primer tiempo (cuatro por cuatro contado desde
/// el primer beat). `None` sin beats ahí o si habría que cortar demasiado.
fn exit_beats(
    a: &TrackAnalysis,
    dur_ms: u32,
    end_ms: u32,
    target: u32,
    cap: u32,
) -> Option<(u32, u32)> {
    if dur_ms < SHORT_MS {
        return None;
    }
    let beats = &a.beats_ms;
    // Con el recorte en su tope no queda sitio detrás: buscar en el compás siguiente.
    let floor = beats.partition_point(|&ms| ms < dur_ms.saturating_sub(MAX_CUT_A_MS));
    let last = beats
        .partition_point(|&ms| ms <= end_ms)
        .max((floor + 4).min(beats.len()))
        .checked_sub(1)?;
    [4, 8, 16]
        .into_iter()
        .filter_map(|count| {
            let latest = last.checked_sub(count)?;
            let fits = |&i: &usize| {
                let (from, to) = (beats[i], beats[i + count]);
                dur_ms - to <= MAX_CUT_A_MS && (MIN_FADE_MS..=cap).contains(&(to - from))
            };
            let near = || (latest.saturating_sub(3)..=latest).rev();
            let i = near()
                .filter(|i| i % 4 == 0)
                .find(fits)
                .or_else(|| near().find(fits))?;
            Some((beats[i], beats[i + count] - beats[i]))
        })
        .min_by_key(|(_, ms)| ms.abs_diff(target))
}

/// Beat por el que entra B: el primero de su música, mejor un primer tiempo.
fn entry_beat(b: &TrackAnalysis, dur_ms: u32, intro_ms: u32) -> Option<u32> {
    if dur_ms < SHORT_MS {
        return None;
    }
    let within = b.beats_ms.partition_point(|&ms| ms <= MAX_SKIP_B_MS);
    let first = b
        .beats_ms
        .partition_point(|&ms| ms < intro_ms)
        .min(within.saturating_sub(4));
    let limit = MAX_SKIP_B_MS.min(intro_ms + MAX_BEAT_WAIT_MS);
    let near = || {
        (first..b.beats_ms.len())
            .take(4)
            .filter(|&i| b.beats_ms[i] <= limit)
    };
    near()
        .find(|i| i % 4 == 0)
        .or_else(|| near().next())
        .map(|i| b.beats_ms[i])
}

/// Cociente de tempos A/B, con el doble y la mitad plegados. `None` si falta alguno.
fn tempo_ratio(a: f32, b: f32) -> Option<f32> {
    if a <= 0.0 || b <= 0.0 {
        return None;
    }
    let mut ratio = a / b;
    while ratio > std::f32::consts::SQRT_2 {
        ratio /= 2.0;
    }
    while ratio < std::f32::consts::FRAC_1_SQRT_2 {
        ratio *= 2.0;
    }
    Some(ratio)
}

fn camelot(key: &str) -> Option<(u8, bool)> {
    let major = key.ends_with('B');
    let number = key.strip_suffix(['A', 'B'])?.parse().ok()?;
    (1..=12).contains(&number).then_some((number, major))
}

fn wheel_steps(a: (u8, bool), b: (u8, bool)) -> u8 {
    let around = a.0.abs_diff(b.0);
    around.min(12 - around) + u8::from(a.1 != b.1)
}

/// Mismo tono, vecino en la rueda o relativo: a lo sumo un paso.
fn keys_match(a: &str, b: &str) -> Option<bool> {
    Some(wheel_steps(camelot(a)?, camelot(b)?) <= 1)
}

fn step_cost(a: &TrackAnalysis, b: &TrackAnalysis) -> f32 {
    let tempo = tempo_ratio(a.bpm as f32, b.bpm as f32).map_or(1.0, |r| {
        // A doble o mitad cuadra, pero se nota: mejor el mismo tempo si lo hay.
        let folded = (a.bpm as f32 / b.bpm as f32 - r).abs() > 1e-3;
        (r - 1.0).abs() / TEMPO_TOLERANCE + if folded { 0.25 } else { 0.0 }
    });
    let key = camelot(a.camelot_key)
        .zip(camelot(b.camelot_key))
        .map_or(1.0, |(a, b)| f32::from(wheel_steps(a, b)) * 0.5);
    tempo + key
}

/// «Reordenar por mezcla»: índices de `tracks` en un orden en el que el BPM y el tono fluyen
/// desde `current` (la que suena, si se conoce). Vecino más cercano y mejora local 2-opt;
/// determinista. Las que no tienen BPM van al final, en su orden relativo.
pub fn mix_order(current: Option<&TrackAnalysis>, tracks: &[Option<&TrackAnalysis>]) -> Vec<usize> {
    let known = |t: &TrackAnalysis| t.bpm > 0;
    let analysed = |i: &usize| tracks[*i].is_some_and(known);
    let (mut pending, rest): (Vec<usize>, Vec<usize>) = (0..tracks.len()).partition(analysed);
    let track = |i: usize| tracks[i].expect("solo pistas con análisis");
    let current = current.filter(|t| known(t));
    let mut order = Vec::with_capacity(tracks.len());
    let mut last = current;
    while !pending.is_empty() {
        let mut nearest = 0;
        if let Some(last) = last {
            let mut best = f32::INFINITY;
            for (at, &i) in pending.iter().enumerate() {
                let cost = step_cost(last, track(i));
                if cost < best {
                    (nearest, best) = (at, cost);
                }
            }
        }
        let next = pending.remove(nearest);
        last = Some(track(next));
        order.push(next);
    }
    // Invertir un tramo solo cambia sus dos bordes. Sin canción actual, la primera queda fija.
    let first = usize::from(current.is_none());
    for _ in 0..32 {
        let mut improved = false;
        for from in first..order.len() {
            for to in from + 1..order.len() {
                let edges = |head: usize, tail: usize| {
                    let before = from.checked_sub(1).map(|i| track(order[i])).or(current);
                    let after = order.get(to + 1).map(|&i| track(i));
                    before.map_or(0.0, |t| step_cost(t, track(head)))
                        + after.map_or(0.0, |t| step_cost(track(tail), t))
                };
                if edges(order[to], order[from]) + 1e-4 < edges(order[from], order[to]) {
                    order[from..=to].reverse();
                    improved = true;
                }
            }
        }
        if !improved {
            break;
        }
    }
    order.extend(rest);
    order
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::dsp::volume::{Volume, gains};

    const MINUTES_3: u32 = 180_000;

    /// Canción con beats regulares desde `first_ms` y onda plana salvo lo que calle `quiet`.
    fn song(bpm: u32, key: &'static str, level: f32) -> TrackAnalysis {
        let step = 60_000.0 / bpm as f32;
        TrackAnalysis {
            bpm,
            camelot_key: key,
            beats_ms: (0..)
                .map(|i| (200.0 + i as f32 * step).round() as u32)
                .take_while(|&ms| ms < MINUTES_3)
                .collect(),
            waveform: Waveform {
                low: vec![level; 256],
                mid: vec![level * 0.8; 256],
                high: vec![level * 0.5; 256],
            },
        }
    }
    fn mute(track: &mut TrackAnalysis, range: std::ops::Range<usize>) {
        for band in [
            &mut track.waveform.low,
            &mut track.waveform.mid,
            &mut track.waveform.high,
        ] {
            band[range.clone()].fill(0.0);
        }
    }
    fn auto(a: &TrackAnalysis, b: &TrackAnalysis, seconds: u32) -> AutoPlan {
        plan(a, MINUTES_3, b, MINUTES_3, seconds)
    }
    fn beats_in(track: &TrackAnalysis, from: u32, length: u32) -> usize {
        let at = |ms| {
            track
                .beats_ms
                .binary_search(&ms)
                .expect("alineado a un beat")
        };
        at(from + length) - at(from)
    }

    #[test]
    fn compatible_pair_locks_the_beat_and_swaps_the_bass() {
        let (a, b) = (song(120, "8A", 0.8), song(122, "9A", 0.8));
        let plan = auto(&a, &b, 6);
        let r = plan.recipe;
        assert!(r.beat_sync && r.eq == "bass_swap_center" && r.filter == "none");
        assert_eq!(plan.reason, "Mismo pulso y tonos compatibles");
        // 6 s a 120 BPM son 12 beats: gana 8 (4 s) o 16 (8 s), nunca algo intermedio.
        assert!(matches!(beats_in(&a, r.start_a_ms, r.duration_ms), 8 | 16));
        assert_eq!(a.beats_ms.binary_search(&r.start_a_ms).unwrap() % 4, 0);
        assert_eq!(r.start_b_ms, b.beats_ms[0]);
        assert!(MINUTES_3 - (r.start_a_ms + r.duration_ms) < 3_000);
    }

    #[test]
    fn half_and_double_time_also_lock() {
        for (a, b) in [(70, 140), (140, 70), (87, 172)] {
            assert!(
                auto(&song(a, "8A", 0.8), &song(b, "8A", 0.8), 6)
                    .recipe
                    .beat_sync
            );
        }
    }

    #[test]
    fn a_wider_stretch_gets_a_shorter_overlap() {
        let a = song(120, "8A", 0.8);
        let near = auto(&a, &song(120, "8A", 0.8), 8).recipe.duration_ms;
        let far = auto(&a, &song(129, "8A", 0.8), 8).recipe;
        assert!(far.beat_sync && far.duration_ms < near && far.duration_ms <= 5_200);
    }

    #[test]
    fn different_tempos_cross_briefly_without_sync() {
        let intense = auto(&song(150, "8A", 0.95), &song(100, "8A", 0.95), 12);
        assert!(!intense.recipe.beat_sync && intense.recipe.duration_ms <= 3_500);
        assert_eq!(intense.recipe.effect, "echo_half_end_out");
        assert_eq!(intense.recipe.filter, "highpass_out");
        let mild = auto(&song(110, "8A", 0.5), &song(85, "8A", 0.7), 12).recipe;
        assert!(!mild.beat_sync && mild.duration_ms <= 4_500 && mild.effect == "none");
    }

    #[test]
    fn clashing_keys_shorten_and_filter_the_overlap() {
        let a = song(120, "8A", 0.8);
        let good = auto(&a, &song(120, "8B", 0.8), 8).recipe;
        let clash = auto(&a, &song(120, "2A", 0.8), 8).recipe;
        assert!(clash.duration_ms < good.duration_ms && clash.duration_ms <= 4_000);
        assert_eq!(clash.filter, "highpass_out");
        assert_eq!(keys_match("12A", "1A"), Some(true));
        assert_eq!(keys_match("8A", "9B"), Some(false));
        assert_eq!(keys_match("8A", ""), None);
    }

    #[test]
    fn silent_tail_and_dead_intro_are_skipped_within_the_caps() {
        let bucket = MINUTES_3 / 256;
        let (mut a, mut b) = (song(120, "8A", 0.8), song(120, "8A", 0.8));
        mute(&mut a, 256 - 11..256); // ≈ 7,7 s de silencio
        mute(&mut b, 0..6); // ≈ 4,2 s
        let r = auto(&a, &b, 6).recipe;
        let end = r.start_a_ms + r.duration_ms;
        assert!(end <= MINUTES_3 - 10 * bucket && end > MINUTES_3 - MAX_CUT_A_MS);
        assert!((5 * bucket..=MAX_SKIP_B_MS).contains(&r.start_b_ms));
        // Silencios enormes: el recorte se detiene en su tope.
        mute(&mut a, 200..256);
        mute(&mut b, 0..60);
        let r = auto(&a, &b, 6).recipe;
        assert!(MINUTES_3 - (r.start_a_ms + r.duration_ms) <= MAX_CUT_A_MS);
        assert!(r.start_b_ms <= MAX_SKIP_B_MS);
    }

    #[test]
    fn short_songs_are_never_trimmed() {
        let (mut a, mut b) = (song(120, "8A", 0.8), song(120, "8A", 0.8));
        mute(&mut a, 200..256);
        mute(&mut b, 0..60);
        let r = plan(&a, 50_000, &b, 50_000, 6).recipe;
        assert_eq!((r.start_a_ms + r.duration_ms, r.start_b_ms), (50_000, 0));
        assert!(!r.beat_sync);
    }

    #[test]
    fn without_beats_the_silence_still_goes_but_nothing_syncs() {
        let (mut a, mut b) = (song(120, "8A", 0.8), song(120, "8A", 0.8));
        a.beats_ms.clear();
        b.beats_ms.clear();
        mute(&mut a, 246..256);
        let r = auto(&a, &b, 6).recipe;
        assert!(!r.beat_sync && r.duration_ms == 6_000);
        assert_eq!(r.start_a_ms + r.duration_ms, 246 * MINUTES_3 / 256);
    }

    #[test]
    fn energy_shapes_the_entry_and_the_exit() {
        let calm = |bpm| TrackAnalysis {
            beats_ms: vec![],
            ..song(bpm, "8A", 0.2)
        };
        let loud = |bpm| TrackAnalysis {
            beats_ms: vec![],
            ..song(bpm, "8A", 0.95)
        };
        assert_eq!(auto(&calm(80), &loud(80), 8).recipe.filter, "lowpass_in");
        let down = auto(&loud(80), &calm(80), 8).recipe;
        assert_eq!(
            (down.filter, down.effect),
            ("lowpass_out", "reverb_end_out")
        );
        let soft = auto(&calm(80), &calm(100), 8).recipe;
        assert_eq!(
            (soft.eq, soft.filter, soft.duration_ms),
            ("none", "none", 8_000)
        );
    }

    #[test]
    fn without_analysis_it_is_the_classic_fade() {
        let none = TrackAnalysis::default();
        for (a, b, seconds) in [(180_000, 200_000, 6), (20_000, 9_000, 12), (180_000, 1, 40)] {
            let plan = plan(&none, a, &none, b, seconds);
            assert!(plan.is_classic() && plan.reason == NO_ANALYSIS);
            assert_eq!(
                crate::mix::frames_from_ms(u64::from(plan.recipe.duration_ms)),
                crate::mix::window_frames(seconds, u64::from(a.min(b)))
            );
            assert_eq!(
                TransitionRecipe {
                    duration_ms: 0,
                    ..plan.recipe
                },
                TransitionRecipe {
                    mode: "auto",
                    preset: "auto",
                    duration_ms: 0,
                    start_a_ms: 0,
                    start_b_ms: 0,
                    volume: "smooth_crossfade",
                    eq: "none",
                    filter: "none",
                    effect: "none",
                    loop_beats: 0,
                    beat_sync: false,
                    curve: "lineal",
                }
            );
        }
    }

    #[test]
    fn every_plan_stays_in_range_on_the_beat_and_without_gain_jumps() {
        let keys = ["8A", "3B", ""];
        for bpm_a in (60..=200).step_by(14) {
            for bpm_b in (60..=200).step_by(17) {
                for seconds in 1..=12 {
                    for muted in [0, 5, 30] {
                        let level = if seconds % 2 == 0 { 0.9 } else { 0.25 };
                        let mut a = song(bpm_a, keys[seconds as usize % 3], level);
                        let mut b = song(bpm_b, keys[muted % 3], 0.6);
                        mute(&mut a, 256 - muted..256);
                        mute(&mut b, 0..muted);
                        let r = auto(&a, &b, seconds).recipe;
                        let end = r.start_a_ms + r.duration_ms;
                        assert!((MIN_FADE_MS..=MAX_FADE_MS).contains(&r.duration_ms));
                        assert!(end <= MINUTES_3 && MINUTES_3 - end <= MAX_CUT_A_MS);
                        assert!(MINUTES_3 - r.start_a_ms <= max_lead_ms(&a, MINUTES_3));
                        assert!(r.start_b_ms <= MAX_SKIP_B_MS);
                        let count = beats_in(&a, r.start_a_ms, r.duration_ms);
                        assert!(matches!(count, 4 | 8 | 16), "{count}");
                        assert!(b.beats_ms.binary_search(&r.start_b_ms).is_ok());
                        let ramp = 20.0 / r.duration_ms as f32;
                        let volume = Volume::parse(r.volume);
                        assert_eq!(gains(volume, 0.0, ramp).0, 1.0);
                        for step in 1..=1000 {
                            let at = |s| gains(volume, s as f32 / 1000.0, ramp);
                            let (was, now) = (at(step - 1), at(step));
                            assert!((was.0 - now.0).abs() < 0.01 && (was.1 - now.1).abs() < 0.01);
                        }
                    }
                }
            }
        }
    }

    #[test]
    fn mix_order_flows_is_a_permutation_and_leaves_the_unknown_last() {
        let tracks: Vec<_> = [
            (128, "8A"),
            (90, "3B"),
            (126, "8B"),
            (92, "4B"),
            (124, "9A"),
        ]
        .map(|(bpm, key)| song(bpm, key, 0.5))
        .into();
        let blank = TrackAnalysis::default();
        let list = [
            Some(&tracks[0]),
            None,
            Some(&tracks[1]),
            Some(&tracks[2]),
            Some(&blank),
            Some(&tracks[3]),
            Some(&tracks[4]),
        ];
        let current = song(91, "3B", 0.5);
        let order = mix_order(Some(&current), &list);
        assert_eq!(order, mix_order(Some(&current), &list), "determinista");
        assert_eq!(order[5..], [1, 4], "sin análisis, al final y en su orden");
        let mut sorted = order.clone();
        sorted.sort_unstable();
        assert_eq!(sorted, (0..7).collect::<Vec<_>>());
        assert!(order[..2].iter().all(|i| [2, 5].contains(i)), "{order:?}");
        let cost = |order: &[usize]| {
            order
                .windows(2)
                .map(|w| step_cost(list[w[0]].unwrap(), list[w[1]].unwrap()))
                .sum::<f32>()
        };
        assert!(cost(&order[..5]) < cost(&[0, 2, 3, 5, 6]));
        assert_eq!(mix_order(None, &[]), Vec::<usize>::new());
        assert_eq!(
            mix_order(None, &list)[0],
            0,
            "sin canción actual, la primera se queda"
        );
    }
}
