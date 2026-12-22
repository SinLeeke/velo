use std::path::{Path, PathBuf};
use std::sync::Mutex;

use serde::{Deserialize, Serialize};
use velo_domain::{MixConfig, Result};

use crate::{atomic_write, error, project_dirs};

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
#[serde(rename_all = "lowercase")]
pub enum Curve {
    Lineal,
    Graves,
}

macro_rules! options {
    ($name:ident { $($variant:ident => $id:literal),+ $(,)? }) => {
        #[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize, Deserialize)]
        pub enum $name {
            $(#[serde(rename = $id)] $variant),+
        }

        impl $name {
            pub const fn id(self) -> &'static str {
                match self { $(Self::$variant => $id),+ }
            }
        }
    };
}

options!(Mode { Auto => "auto", Manual => "manual" });
options!(Preset {
    Auto => "auto", Fade => "fade", Crescendo => "crescendo", Fusion => "fusion",
    Custom => "custom",
});
options!(Volume {
    SmoothCrossfade => "smooth_crossfade", Overlap => "overlap",
    FadeInFadeOut => "fade_in_fade_out", CutFadeOut => "cut_fade_out",
    CutFadeIn => "cut_fade_in", CenterCut => "center_cut", Crossfade => "crossfade",
    FadeInFastOut => "fade_in_fast_out", Custom => "custom",
});
options!(Eq {
    BassSwapCenter => "bass_swap_center", BassSwapEnd => "bass_swap_end",
    BassSwapStart => "bass_swap_start", ThreeBandFade => "three_band_fade",
    BassCutFast => "bass_cut_fast", BassCutLong => "bass_cut_long",
    FadeOutStart => "fade_out_start", BassFadeOut => "bass_fade_out", None => "none",
    Custom => "custom",
});
options!(Filter {
    LowpassOut => "lowpass_out", LowpassIn => "lowpass_in",
    LowpassInLowpassOut => "lowpass_in_lowpass_out",
    LowpassInHighpassOut => "lowpass_in_highpass_out", HighpassOut => "highpass_out",
    HighpassIn => "highpass_in", HighpassInHighpassOut => "highpass_in_highpass_out",
    HighpassInLowpassOut => "highpass_in_lowpass_out", HighpassMidOut => "highpass_mid_out",
    NoiseRiserOut => "noise_riser_out", None => "none",
});
options!(Effect {
    ReverbCenterOut => "reverb_center_out", ReverbEndCut => "reverb_end_cut",
    ReverbEndOut => "reverb_end_out", DelayHalfEndCut => "delay_half_end_cut",
    DelayThreeQuarterEndCut => "delay_three_quarter_end_cut", EchoHalfEndCut => "echo_half_end_cut",
    EchoHalfEndOut => "echo_half_end_out", EchoThreeQuarterEndCut => "echo_three_quarter_end_cut",
    EchoThreeQuarterEndOut => "echo_three_quarter_end_out", EchoOneEndCut => "echo_one_end_cut",
    EchoOneEndOut => "echo_one_end_out", None => "none",
});

#[derive(Debug, Clone, Copy, PartialEq, Eq, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct Recipe {
    pub mode: Mode,
    pub preset: Preset,
    pub duration_ms: u32,
    /// Dónde empieza a salir A; 0 (no se guarda) = el cruce acaba con su final físico.
    #[serde(rename = "startAMs", skip_serializing_if = "is_zero")]
    pub start_a_ms: u32,
    #[serde(rename = "startBMs")]
    pub start_b_ms: u32,
    pub volume: Volume,
    pub eq: Eq,
    pub filter: Filter,
    pub effect: Effect,
    #[serde(rename = "loop")]
    pub loop_beats: u8,
    pub beat_sync: bool,
    pub curve: Curve,
}

fn is_zero(value: &u32) -> bool {
    *value == 0
}

impl Recipe {
    fn defaults(mode: Mode, preset: Preset) -> Self {
        let mut recipe = Self {
            mode,
            preset,
            duration_ms: MixConfig::DEFAULT_SECONDS * 1000,
            start_a_ms: 0,
            start_b_ms: 0,
            volume: Volume::SmoothCrossfade,
            eq: Eq::None,
            filter: Filter::None,
            effect: Effect::None,
            loop_beats: 0,
            beat_sync: false,
            curve: Curve::Lineal,
        };
        match preset {
            Preset::Fade => recipe.volume = Volume::FadeInFadeOut,
            Preset::Crescendo => {
                recipe.duration_ms = 8000;
                recipe.volume = Volume::FadeInFastOut;
                recipe.filter = Filter::NoiseRiserOut;
                recipe.effect = Effect::ReverbEndOut;
            }
            Preset::Fusion => {
                recipe.eq = Eq::BassSwapCenter;
                recipe.filter = Filter::LowpassInHighpassOut;
                recipe.beat_sync = true;
                recipe.curve = Curve::Graves;
            }
            Preset::Auto | Preset::Custom => {}
        }
        recipe
    }

    fn validate(mut self) -> Result<Self> {
        if !(1000..=12000).contains(&self.duration_ms) || self.start_b_ms > 30000 {
            return Err(error("Duración o inicio de transición fuera de rango."));
        }
        if !matches!(self.loop_beats, 0 | 1 | 2 | 4 | 8 | 16) {
            return Err(error("Longitud de bucle inválida."));
        }
        self.curve = if self.eq == Eq::BassSwapCenter {
            Curve::Graves
        } else {
            Curve::Lineal
        };
        Ok(self)
    }
}

#[derive(Deserialize)]
#[serde(rename_all = "camelCase")]
struct RecipeInput {
    mode: Option<Mode>,
    preset: Option<Preset>,
    duration_ms: Option<u32>,
    #[serde(rename = "startAMs")]
    start_a_ms: Option<u32>,
    #[serde(rename = "startBMs")]
    start_b_ms: Option<u32>,
    volume: Option<Volume>,
    eq: Option<Eq>,
    filter: Option<Filter>,
    effect: Option<Effect>,
    #[serde(rename = "loop")]
    loop_beats: Option<u8>,
    beat_sync: Option<bool>,
    curve: Option<Curve>,
}

impl RecipeInput {
    fn resolve(self) -> Result<Transition> {
        let mode = self
            .mode
            .or(self.curve.map(|_| Mode::Manual))
            .ok_or_else(|| error("Falta el modo de transición."))?;
        let preset = self.preset.unwrap_or(match mode {
            Mode::Auto => Preset::Auto,
            Mode::Manual => Preset::Custom,
        });
        let mut recipe = Recipe::defaults(mode, preset);
        recipe.duration_ms = self.duration_ms.unwrap_or(recipe.duration_ms);
        recipe.start_a_ms = self.start_a_ms.unwrap_or(recipe.start_a_ms);
        recipe.start_b_ms = self.start_b_ms.unwrap_or(recipe.start_b_ms);
        recipe.volume = self.volume.unwrap_or(recipe.volume);
        recipe.eq = self
            .eq
            .or(self.curve.map(|curve| match curve {
                Curve::Lineal => Eq::None,
                Curve::Graves => Eq::BassSwapCenter,
            }))
            .unwrap_or(recipe.eq);
        recipe.filter = self.filter.unwrap_or(recipe.filter);
        recipe.effect = self.effect.unwrap_or(recipe.effect);
        recipe.loop_beats = self.loop_beats.unwrap_or(recipe.loop_beats);
        recipe.beat_sync = self.beat_sync.unwrap_or(recipe.beat_sync);
        let recipe = recipe.validate()?;
        Ok(match recipe.mode {
            Mode::Auto => Transition::Auto,
            Mode::Manual => Transition::Configured(recipe),
        })
    }
}

#[derive(Debug, Default, Clone, Copy, PartialEq, Eq)]
pub enum Transition {
    #[default]
    Auto,
    /// Proyección que consume el cargador de M1.
    Manual {
        duration_ms: u32,
        start_b_ms: u32,
        curve: Curve,
    },
    Configured(Recipe),
}

impl Transition {
    pub fn from_input(mode: &str, duration_ms: i32, start_b_ms: i32, curve: &str) -> Result<Self> {
        match (mode, curve) {
            ("auto", _) => Ok(Self::Auto),
            ("manual", "lineal" | "graves") => {
                let mut recipe = Recipe::defaults(Mode::Manual, Preset::Custom);
                recipe.duration_ms = duration_ms as u32;
                recipe.start_b_ms = start_b_ms as u32;
                if curve == "graves" {
                    recipe.eq = Eq::BassSwapCenter;
                }
                Ok(Self::Configured(recipe.validate()?))
            }
            _ => Err(error("Modo o curva de transición inválidos.")),
        }
    }

    pub fn from_json(json: &str) -> Result<Self> {
        serde_json::from_str::<RecipeInput>(json)
            .map_err(|_| error("Receta de transición inválida."))?
            .resolve()
    }

    pub fn recipe(self) -> Recipe {
        match self {
            Self::Auto => Recipe::defaults(Mode::Auto, Preset::Auto),
            Self::Manual {
                duration_ms,
                start_b_ms,
                curve,
            } => Recipe {
                duration_ms,
                start_b_ms,
                curve,
                eq: if curve == Curve::Graves {
                    Eq::BassSwapCenter
                } else {
                    Eq::None
                },
                ..Recipe::defaults(Mode::Manual, Preset::Custom)
            },
            Self::Configured(recipe) => recipe,
        }
    }

    pub fn to_json(self) -> String {
        serde_json::to_string(&self.recipe()).expect("la receta contiene valores simples")
    }
}

#[derive(Serialize)]
struct Entry {
    uri_a: String,
    uri_b: String,
    #[serde(flatten)]
    recipe: Recipe,
}

#[derive(Deserialize)]
struct EntryInput {
    uri_a: String,
    uri_b: String,
    #[serde(flatten)]
    recipe: RecipeInput,
}

pub struct TransitionStore {
    dir: PathBuf,
    write: Mutex<()>,
}

impl TransitionStore {
    pub fn new() -> Result<Self> {
        Ok(Self::with_config_dir(project_dirs()?.config_dir()))
    }

    pub fn with_config_dir(dir: &Path) -> Self {
        Self {
            dir: dir.join("transitions"),
            write: Mutex::new(()),
        }
    }

    pub fn get(&self, playlist_id: &str, uri_a: &str, uri_b: &str) -> Result<Transition> {
        Ok(Self::read(&self.path(playlist_id)?)?
            .into_iter()
            .find(|entry| entry.uri_a == uri_a && entry.uri_b == uri_b)
            .map_or(Transition::Auto, |entry| {
                Transition::Configured(entry.recipe)
            }))
    }

    pub fn entries(&self, playlist_id: &str) -> Result<Vec<(String, String, Transition)>> {
        Ok(self
            .recipes(playlist_id)?
            .into_iter()
            .map(|(a, b, recipe)| {
                (
                    a,
                    b,
                    Transition::Manual {
                        duration_ms: recipe.duration_ms,
                        start_b_ms: recipe.start_b_ms,
                        curve: recipe.curve,
                    },
                )
            })
            .collect())
    }

    pub fn recipes(&self, playlist_id: &str) -> Result<Vec<(String, String, Recipe)>> {
        Ok(Self::read(&self.path(playlist_id)?)?
            .into_iter()
            .map(|entry| (entry.uri_a, entry.uri_b, entry.recipe))
            .collect())
    }

    pub fn set(
        &self,
        playlist_id: &str,
        uri_a: &str,
        uri_b: &str,
        transition: Transition,
    ) -> Result<bool> {
        let recipe = transition.recipe().validate()?;
        let path = self.path(playlist_id)?;
        let _write = self.write.lock().unwrap_or_else(|e| e.into_inner());
        let mut entries = Self::read(&path)?;
        let index = entries
            .iter()
            .position(|entry| entry.uri_a == uri_a && entry.uri_b == uri_b);
        match (index, recipe.mode) {
            (None, Mode::Auto) => return Ok(false),
            (Some(index), Mode::Auto) => {
                entries.remove(index);
            }
            (Some(index), _) if entries[index].recipe == recipe => return Ok(false),
            (Some(index), _) => entries[index].recipe = recipe,
            (None, _) => entries.push(Entry {
                uri_a: uri_a.into(),
                uri_b: uri_b.into(),
                recipe,
            }),
        }
        atomic_write(&path, &serde_json::to_vec(&entries).map_err(error)?)?;
        Ok(true)
    }

    pub fn clear(&self, playlist_id: &str, uri_a: &str, uri_b: &str) -> Result<bool> {
        self.set(playlist_id, uri_a, uri_b, Transition::Auto)
    }

    fn path(&self, id: &str) -> Result<PathBuf> {
        if id.is_empty()
            || !id
                .bytes()
                .all(|b| b.is_ascii_alphanumeric() || b == b'-' || b == b'_')
        {
            return Err(error("ID de playlist inválido."));
        }
        Ok(self.dir.join(format!("{id}.json")))
    }

    fn read(path: &Path) -> Result<Vec<Entry>> {
        match std::fs::read(path) {
            Ok(bytes) => Ok(serde_json::from_slice::<Vec<serde_json::Value>>(&bytes)
                .unwrap_or_default()
                .into_iter()
                .filter_map(|value| {
                    let entry = serde_json::from_value::<EntryInput>(value).ok()?;
                    let Transition::Configured(recipe) = entry.recipe.resolve().ok()? else {
                        return None;
                    };
                    Some(Entry {
                        uri_a: entry.uri_a,
                        uri_b: entry.uri_b,
                        recipe,
                    })
                })
                .collect()),
            Err(e) if e.kind() == std::io::ErrorKind::NotFound => Ok(Vec::new()),
            Err(e) => Err(error(e)),
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn start_a_is_kept_when_present_and_invisible_when_not() {
        let dir = std::env::temp_dir().join(format!("velo-start-a-{}", std::process::id()));
        let store = TransitionStore::with_config_dir(&dir);
        let json = r#"{"mode":"manual","durationMs":4000,"startAMs":171000}"#;
        let early = Transition::from_json(json).unwrap();
        store.set("p", "a", "b", early).unwrap();
        assert_eq!(store.recipes("p").unwrap()[0].2.start_a_ms, 171_000);
        let plain = Transition::from_json(r#"{"mode":"manual"}"#).unwrap();
        assert!(!plain.to_json().contains("startAMs"));
        std::fs::remove_dir_all(dir).unwrap();
    }
}
