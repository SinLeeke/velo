//! Curvas de volumen de la receta: `gains(volume, t, ramp) → (gA, gB)` con `t` en 0..=1.
//! Función pura; `ramp` es la fracción de la ventana que dura una rampa de corte (≈20 ms).

use std::f32::consts::FRAC_PI_2;

use crate::mix;

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Volume {
    Smooth,
    Overlap,
    FadeInFadeOut,
    CutFadeOut,
    CutFadeIn,
    CenterCut,
    Linear,
    FadeInFastOut,
}

impl Volume {
    /// `custom` y los ids desconocidos suenan como el crossfade suave.
    pub fn parse(id: &str) -> Self {
        match id {
            "overlap" => Self::Overlap,
            "fade_in_fade_out" => Self::FadeInFadeOut,
            "cut_fade_out" => Self::CutFadeOut,
            "cut_fade_in" => Self::CutFadeIn,
            "center_cut" => Self::CenterCut,
            "crossfade" => Self::Linear,
            "fade_in_fast_out" => Self::FadeInFastOut,
            _ => Self::Smooth,
        }
    }
}

pub(super) fn smooth(x: f32) -> f32 {
    let x = x.clamp(0.0, 1.0);
    x * x * (3.0 - 2.0 * x)
}

/// Escalón suave 0→1 centrado en `at` y de ancho `width` (en unidades de `t`).
pub(super) fn edge(t: f32, at: f32, width: f32) -> f32 {
    smooth((t - at) / width.max(1e-6) + 0.5)
}

fn quarter_down(x: f32) -> f32 {
    (FRAC_PI_2 * x.clamp(0.0, 1.0)).cos()
}

fn quarter_up(x: f32) -> f32 {
    (FRAC_PI_2 * x.clamp(0.0, 1.0)).sin()
}

pub fn gains(volume: Volume, t: f32, ramp: f32) -> (f32, f32) {
    let t = t.clamp(0.0, 1.0);
    match volume {
        Volume::Smooth => mix::gains(t),
        Volume::Linear => (1.0 - t, t),
        // Ambas a plena hasta el final: B entra con una rampa corta y A se corta al acabar.
        Volume::Overlap | Volume::CutFadeIn => (
            1.0 - edge(t, 1.0 - ramp, ramp),
            if volume == Volume::Overlap {
                edge(t, ramp / 2.0, ramp)
            } else {
                quarter_up(t)
            },
        ),
        Volume::FadeInFadeOut => (quarter_down(t * 2.0), quarter_up(t * 2.0 - 1.0)),
        Volume::CutFadeOut => (quarter_down(t), edge(t, ramp / 2.0, ramp)),
        Volume::CenterCut => (1.0 - edge(t, 0.5, ramp), edge(t, 0.5, ramp)),
        Volume::FadeInFastOut => (quarter_down(t * 2.0), quarter_up(t)),
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    const ALL: [Volume; 8] = [
        Volume::Smooth,
        Volume::Overlap,
        Volume::FadeInFadeOut,
        Volume::CutFadeOut,
        Volume::CutFadeIn,
        Volume::CenterCut,
        Volume::Linear,
        Volume::FadeInFastOut,
    ];
    /// 20 ms de una ventana de 6 s.
    const RAMP: f32 = 0.02 / 6.0;

    #[test]
    fn every_preset_starts_with_a_ends_with_b_and_stays_in_range() {
        for volume in ALL {
            let (a0, b0) = gains(volume, 0.0, RAMP);
            let (a1, b1) = gains(volume, 1.0, RAMP);
            assert!(
                (a0 - 1.0).abs() < 1e-6 && b0.abs() < 1e-6,
                "{volume:?} inicio"
            );
            assert!(
                a1.abs() < 1e-6 && (b1 - 1.0).abs() < 1e-6,
                "{volume:?} final"
            );
            for step in 0..=1000 {
                let (a, b) = gains(volume, step as f32 / 1000.0, RAMP);
                assert!(
                    (-1e-6..=1.0).contains(&a) && (-1e-6..=1.0).contains(&b),
                    "{volume:?}"
                );
            }
        }
    }

    #[test]
    fn gains_change_without_jumps_even_in_the_cuts() {
        // Una rampa de 20 ms en 6 s a 44,1 kHz son 882 muestras: el paso por muestra es ≈ 1/882.
        let steps = 6 * 44_100;
        for volume in ALL {
            let mut previous = gains(volume, 0.0, RAMP);
            for step in 1..=steps {
                let now = gains(volume, step as f32 / steps as f32, RAMP);
                assert!(
                    (now.0 - previous.0).abs() < 0.004 && (now.1 - previous.1).abs() < 0.004,
                    "{volume:?} en {step}: {previous:?} -> {now:?}"
                );
                previous = now;
            }
        }
    }

    #[test]
    fn smooth_is_the_m1_equal_power_curve_and_custom_falls_back_to_it() {
        for step in 0..=100 {
            let t = step as f32 / 100.0;
            assert_eq!(gains(Volume::Smooth, t, RAMP), mix::gains(t));
        }
        assert_eq!(Volume::parse("custom"), Volume::Smooth);
        assert_eq!(Volume::parse("smooth_crossfade"), Volume::Smooth);
    }

    #[test]
    fn linear_overlap_and_fade_shapes() {
        assert_eq!(gains(Volume::Linear, 0.25, RAMP), (0.75, 0.25));
        // overlap: A y B a plena durante casi todo el cruce.
        assert_eq!(gains(Volume::Overlap, 0.5, RAMP), (1.0, 1.0));
        assert_eq!(gains(Volume::Overlap, 0.9, RAMP), (1.0, 1.0));
        // fade in/out: A llega a 0 antes de que B suba.
        assert!(gains(Volume::FadeInFadeOut, 0.5, RAMP).0 < 1e-6);
        assert!(gains(Volume::FadeInFadeOut, 0.45, RAMP).1 < 1e-6);
        assert!(gains(Volume::FadeInFadeOut, 0.75, RAMP).1 > 0.5);
        // corte central: A plena antes del centro, B plena después.
        assert_eq!(gains(Volume::CenterCut, 0.4, RAMP), (1.0, 0.0));
        assert_eq!(gains(Volume::CenterCut, 0.6, RAMP), (0.0, 1.0));
        // corte con fade out: B entra de golpe y A baja.
        let (a, b) = gains(Volume::CutFadeOut, 0.1, RAMP);
        assert!((b - 1.0).abs() < 1e-6 && a < 1.0 && a > 0.5);
        // corte con fade in: A sigue plena y B sube.
        let (a, b) = gains(Volume::CutFadeIn, 0.5, RAMP);
        assert!((a - 1.0).abs() < 1e-6 && b < 0.9);
        // salida rápida: A ya no suena a mitad del cruce y B sube suave.
        let (a, b) = gains(Volume::FadeInFastOut, 0.5, RAMP);
        assert!(a < 1e-6 && b < 0.8);
    }
}
