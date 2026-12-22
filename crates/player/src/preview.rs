use std::sync::{Arc, Mutex, Weak};
use std::time::Duration;

use librespot_core::{Session, SpotifyUri};
use librespot_metadata::audio::item::AudioItem;
use librespot_playback::{
    audio_backend::{Sink, SinkResult},
    config::PlayerConfig,
    convert::Converter,
    decoder::AudioPacket,
    mixer::NoOpVolume,
    player::{Player, PlayerEvent},
};
use tokio::sync::{broadcast, oneshot, watch};

use super::Engine;
use crate::analysis::TrackAnalysis;
use crate::automix;
use crate::dsp::{MixPlan, Resampler, TransitionDsp};
use crate::mix::{self, TransitionRecipe};
use crate::pcm::{AnalysisLookup, VoiceClip};

const NO_SESSION: &str = "Activa el audio de Velo para escuchar la transición.";
const REMOTE: &str = "Escucha la transición desde Velo. Hay otro dispositivo activo.";
const DJ: &str = "Detén el DJ para escuchar la transición.";
const DECODE: &str = "No se pudo cargar el audio de la transición.";
const OUTPUT: &str = "No se pudo reproducir la transición en la salida de audio.";

type Outcome = Result<(), &'static str>;
type Status = Option<Outcome>;

pub(super) struct Run {
    status: watch::Sender<Status>,
    was_playing: Option<bool>,
}

impl Engine {
    pub fn transition_previewing(&self) -> bool {
        self.preview
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .is_some()
    }

    pub(super) fn preview_was_playing(&self) -> Option<bool> {
        self.preview
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .as_ref()?
            .was_playing
    }

    pub fn preview_transition(
        self: &Arc<Self>,
        uri_a: &str,
        uri_b: &str,
        recipe: TransitionRecipe,
    ) -> Result<watch::Receiver<Status>, &'static str> {
        let mut slot = self.preview.lock().unwrap_or_else(|e| e.into_inner());
        self.check_preview()?;
        if slot.is_some() {
            return Err("Ya hay una transición en preescucha.");
        }
        let parse = |uri| {
            crate::parse_track_uri(uri)
                .map_err(|_| "Elige dos canciones de Spotify para escuchar la transición.")
        };
        let (a, b) = (parse(uri_a)?, parse(uri_b)?);
        let (status, receiver) = watch::channel(None);
        let task_status = receiver.clone();
        let engine = Arc::downgrade(self);
        let session = self.session.clone();
        let config = self.preview_config.clone();
        let analysis = self.output_control.preview_analysis();
        let events = self.playback_events();
        *slot = Some(Run {
            status,
            was_playing: None,
        });
        self.session.spawn(async move {
            let audio = prepare(session, config, a, b, recipe, analysis);
            run(engine, task_status, events, audio).await;
        });
        Ok(receiver)
    }

    pub fn stop_preview(&self) {
        self.finish_preview(None, true, Ok(()));
    }

    /// Corta la preescucha cuando otra acción toma el control del transporte.
    pub fn discard_preview(&self) -> Option<bool> {
        self.finish_preview(None, false, Ok(()))
    }

    fn check_preview(&self) -> Outcome {
        if *self.stopped.borrow()
            || self.session.is_invalid()
            || self.player.as_ref().is_none_or(|p| p.is_invalid())
        {
            return Err(NO_SESSION);
        }
        if self.state.borrow().dj.active || self.output_control.voice_active() {
            return Err(DJ);
        }
        if crate::queue::connect_snapshot::cluster_state(&self.session).is_some_and(|c| {
            c.devices
                .iter()
                .any(|d| d.is_active && d.id.as_deref() != Some(c.local_device_id.as_str()))
        }) {
            return Err(REMOTE);
        }
        Ok(())
    }

    fn finish_preview(
        &self,
        expected: Option<&watch::Receiver<Status>>,
        restore: bool,
        mut result: Outcome,
    ) -> Option<bool> {
        let mut slot = self.preview.lock().unwrap_or_else(|e| e.into_inner());
        let run = slot.as_ref()?;
        if expected.is_some_and(|expected| !run.status.subscribe().same_channel(expected)) {
            return None;
        }
        let run = slot.take()?;
        self.output_control.stop_preview();
        if restore && run.was_playing == Some(true) && self.spirc.play().is_err() {
            result = Err(NO_SESSION);
        }
        run.status.send_replace(Some(result));
        run.was_playing
    }

    fn start_preview_audio(
        &self,
        status: &watch::Receiver<Status>,
        clip: VoiceClip,
    ) -> Result<Option<(bool, impl Future<Output = bool> + use<>)>, &'static str> {
        let mut slot = self.preview.lock().unwrap_or_else(|e| e.into_inner());
        let Some(run) = slot
            .as_mut()
            .filter(|run| run.status.subscribe().same_channel(status))
        else {
            return Ok(None);
        };
        self.check_preview()?;
        let playing = self.state.borrow().playing;
        if playing {
            self.spirc.pause().map_err(|_| NO_SESSION)?;
        }
        run.was_playing = Some(playing);
        let finished = self
            .output_control
            .play_preview(
                clip,
                self.eq_control.clone(),
                self.output_switch.buffer_ms(),
            )
            .ok_or(OUTPUT)?;
        Ok(Some((playing, finished)))
    }
}

async fn run(
    engine: Weak<Engine>,
    mut status: watch::Receiver<Status>,
    mut events: broadcast::Receiver<PlayerEvent>,
    audio: impl Future<Output = Result<VoiceClip, &'static str>>,
) {
    let finish = |status: &watch::Receiver<Status>, restore, result| {
        if let Some(engine) = engine.upgrade() {
            engine.finish_preview(Some(status), restore, result);
        }
    };
    let clip = tokio::select! {
        biased;
        _ = status.changed() => return,
        restore = interrupted(&mut events, false) => return finish(&status, restore, Ok(())),
        clip = tokio::time::timeout(Duration::from_secs(20), audio) => clip.unwrap_or(Err(DECODE)),
    };
    let ready = clip.and_then(|clip| {
        let duration = Duration::from_millis(clip.duration_ms()) + Duration::from_secs(5);
        let Some(engine) = engine.upgrade() else {
            return Ok(None);
        };
        engine
            .start_preview_audio(&status, clip)
            .map(|started| started.map(|(playing, done)| (playing, done, duration)))
    });
    let (playing, done, duration) = match ready {
        Ok(Some(started)) => started,
        Ok(None) => return,
        Err(error) => return finish(&status, true, Err(error)),
    };
    let (restore, result) = tokio::select! {
        biased;
        _ = status.changed() => return,
        restore = interrupted(&mut events, playing) => (restore, Ok(())),
        done = tokio::time::timeout(duration, done) => (
            true,
            if matches!(done, Ok(true)) { Ok(()) } else { Err(OUTPUT) },
        ),
    };
    finish(&status, restore, result);
}

async fn interrupted(
    events: &mut broadcast::Receiver<PlayerEvent>,
    mut expect_pause: bool,
) -> bool {
    loop {
        match events.recv().await {
            Ok(PlayerEvent::Paused { .. }) if expect_pause => expect_pause = false,
            Ok(PlayerEvent::EndOfTrack { .. } | PlayerEvent::Seeked { .. })
            | Err(broadcast::error::RecvError::Lagged(_)) => return true,
            Ok(
                PlayerEvent::Paused { .. }
                | PlayerEvent::Playing { .. }
                | PlayerEvent::PlayRequestIdChanged { .. }
                | PlayerEvent::SessionDisconnected { .. }
                | PlayerEvent::Stopped { .. },
            )
            | Err(broadcast::error::RecvError::Closed) => return false,
            _ => {}
        }
    }
}

fn frames(ms: u32) -> usize {
    mix::frames_from_ms(u64::from(ms))
}

struct Sections {
    start_a_ms: u32,
    start_b_ms: u32,
    capture_a_frames: usize,
    capture_b_frames: usize,
    fade_frames: usize,
}

impl Sections {
    fn new(a_ms: u32, b_ms: u32, recipe: TransitionRecipe) -> Result<Self, &'static str> {
        let start_b_ms = recipe.start_b_ms.min(30_000);
        let b_remaining = b_ms.saturating_sub(start_b_ms);
        let fade_ms = recipe
            .duration_ms
            .clamp(1000, 12_000)
            .min(a_ms)
            .min(b_remaining.saturating_sub(1000));
        if fade_ms == 0 {
            return Err("No hay suficiente audio para escuchar este cruce.");
        }
        let fade_frames = frames(fade_ms);
        // Dónde acaba el cruce: el final de A, salvo que la receta la haga salir antes.
        let end_a_ms = match recipe.start_a_ms {
            0 => a_ms,
            start => start.saturating_add(fade_ms).min(a_ms),
        };
        let start_a_ms = end_a_ms.saturating_sub(fade_ms + 4000);
        // BeatSync puede consumir hasta un 8 % más muestras de B durante el cruce.
        let b_margin = if recipe.beat_sync {
            fade_frames * 8 / 100 + 2
        } else {
            0
        };
        Ok(Self {
            start_a_ms,
            start_b_ms,
            capture_a_frames: frames(end_a_ms - start_a_ms),
            capture_b_frames: (fade_frames + b_margin + frames(3000)).min(frames(b_remaining)),
            fade_frames,
        })
    }
}

async fn prepare(
    session: Session,
    config: PlayerConfig,
    a: SpotifyUri,
    b: SpotifyUri,
    mut recipe: TransitionRecipe,
    analysis: Option<AnalysisLookup>,
) -> Result<VoiceClip, &'static str> {
    let (item_a, item_b) = tokio::try_join!(
        AudioItem::get_file(&session, a.clone()),
        AudioItem::get_file(&session, b.clone())
    )
    .map_err(|_| DECODE)?;
    let lookup = |uri: &str| analysis.as_ref().and_then(|find| find(uri));
    let (known_a, known_b) = (lookup(&item_a.uri), lookup(&item_b.uri));
    if recipe.mode == "auto" {
        // La misma decisión que tomará el sink; `duration_ms` trae los segundos del usuario.
        recipe = automix::plan(
            known_a.as_deref().unwrap_or(&TrackAnalysis::default()),
            item_a.duration_ms,
            known_b.as_deref().unwrap_or(&TrackAnalysis::default()),
            item_b.duration_ms,
            recipe.duration_ms / 1000,
        )
        .recipe;
    }
    let sections = Sections::new(item_a.duration_ms, item_b.duration_ms, recipe)?;
    let (a, b) = tokio::try_join!(
        capture(
            session.clone(),
            config.clone(),
            a,
            sections.start_a_ms,
            sections.capture_a_frames
        ),
        capture(
            session,
            config,
            b,
            sections.start_b_ms,
            sections.capture_b_frames
        ),
    )?;
    let plan = MixPlan {
        recipe,
        a: known_a,
        b: known_b,
        a_duration_ms: item_a.duration_ms,
    };
    render(&plan, sections, a, b)
}

fn render(
    plan: &MixPlan,
    sections: Sections,
    mut a: Vec<f32>,
    b: Vec<f32>,
) -> Result<VoiceClip, &'static str> {
    let fade = sections.fade_frames;
    if a.len() / 2 < fade || a.len() / 2 + frames(250) < sections.capture_a_frames {
        return Err(DECODE);
    }
    let mut dsp = TransitionDsp::new();
    dsp.begin(plan, fade);
    let mut resampler = dsp.beat_sync().then(Resampler::default);
    let mut b = b.chunks_exact(2).map(|s| [s[0], s[1]]);
    let fade_start = a.len() / 2 - fade;
    for (n, a) in a[fade_start * 2..].chunks_exact_mut(2).enumerate() {
        let progress = (n as f32 + 0.5) / fade as f32;
        let incoming = if let Some(resampler) = &mut resampler {
            while resampler.wants() {
                resampler.feed(b.next().ok_or(DECODE)?);
            }
            let rate = dsp.b_rate(progress, fade - n - 1, resampler.phase());
            resampler.output(rate)
        } else {
            b.next().ok_or(DECODE)?
        };
        let weight = ((n + 1) as f32 / mix::LIMITER_RAMP_FRAMES as f32).min(1.0);
        let mixed = dsp.process([a[0], a[1]], Some(incoming), progress);
        a.copy_from_slice(&mixed.map(|s| mix::limit_blend(s, weight)));
    }
    for (n, frame) in b.take(frames(3000)).enumerate() {
        let weight = (1.0 - (n + 1) as f32 / mix::LIMITER_RAMP_FRAMES as f32).max(0.0);
        a.extend(frame.map(|s| mix::limit_blend(s, weight)));
    }
    let edge = frames(8) * 2;
    for (i, sample) in a.iter_mut().take(edge).enumerate() {
        *sample *= (i / 2) as f32 / (edge / 2) as f32;
    }
    for (i, sample) in a.iter_mut().rev().take(edge).enumerate() {
        *sample *= (i / 2) as f32 / (edge / 2) as f32;
    }
    VoiceClip::new(a, 2).ok_or(DECODE)
}

struct CaptureSink {
    samples: Arc<Mutex<Vec<f32>>>,
    remaining: usize,
    ready: Option<oneshot::Sender<()>>,
}

impl Sink for CaptureSink {
    fn write(&mut self, packet: AudioPacket, converter: &mut Converter) -> SinkResult<()> {
        if self.remaining != 0
            && let AudioPacket::Samples(samples) = packet
        {
            let count = self.remaining.min(samples.len());
            self.samples
                .lock()
                .unwrap_or_else(|e| e.into_inner())
                .extend(converter.f64_to_f32(&samples[..count]));
            self.remaining -= count;
            if self.remaining == 0
                && let Some(ready) = self.ready.take()
            {
                let _ = ready.send(());
            }
        }
        Ok(())
    }
}

struct Decoder(Option<Arc<Player>>);

impl Drop for Decoder {
    fn drop(&mut self) {
        if let Some(player) = self.0.take() {
            player.stop();
            // Player::drop espera al hilo de librespot, que puede estar leyendo Spotify.
            tokio::task::spawn_blocking(move || drop(player));
        }
    }
}

async fn capture(
    session: Session,
    config: PlayerConfig,
    track: SpotifyUri,
    start_ms: u32,
    count: usize,
) -> Result<Vec<f32>, &'static str> {
    let count = count * 2;
    let samples = Arc::new(Mutex::new(Vec::with_capacity(count)));
    let (ready, finished) = oneshot::channel();
    let sink = CaptureSink {
        samples: samples.clone(),
        remaining: count,
        ready: Some(ready),
    };
    let decoder = Decoder(Some(Player::new(
        config,
        session,
        Box::new(NoOpVolume),
        move || Box::new(sink),
    )));
    let player = decoder.0.as_ref().unwrap();
    let mut events = player.get_player_event_channel();
    player.load(track, true, start_ms);
    tokio::select! {
        done = finished => done.map_err(|_| DECODE)?,
        end = async {
            loop {
                match events.recv().await {
                    Some(PlayerEvent::EndOfTrack { .. }) => return Ok(()),
                    Some(PlayerEvent::Unavailable { .. } | PlayerEvent::Stopped { .. }) | None => return Err(DECODE),
                    _ => {}
                }
            }
        } => end?,
    }
    let samples = std::mem::take(&mut *samples.lock().unwrap_or_else(|e| e.into_inner()));
    Ok(samples)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn preview_renders_the_intro_recipe_and_outro_for_the_supplied_pair() {
        let plan = MixPlan {
            recipe: TransitionRecipe {
                mode: "manual",
                preset: "custom",
                duration_ms: 2000,
                start_a_ms: 0,
                start_b_ms: 5000,
                volume: "center_cut",
                eq: "none",
                filter: "none",
                effect: "none",
                loop_beats: 0,
                beat_sync: false,
                curve: "lineal",
            },
            a: None,
            b: None,
            a_duration_ms: 60_000,
        };
        let sections = Sections::new(60_000, 20_000, plan.recipe).unwrap();
        assert_eq!(sections.start_a_ms, 54_000);
        assert_eq!(sections.start_b_ms, 5000);
        let early = TransitionRecipe {
            start_a_ms: 50_000,
            ..plan.recipe
        };
        let early = Sections::new(60_000, 20_000, early).unwrap();
        assert_eq!(early.start_a_ms, 46_000);
        assert_eq!(early.capture_a_frames, frames(6000));
        let a = vec![0.25; 2 * frames(6000)];
        let b = vec![0.5; 2 * sections.capture_b_frames];
        let rendered = render(&plan, sections, a, b).unwrap();
        assert_eq!(rendered.frames(), frames(9000));
        assert_eq!(rendered.frame(frames(3000)), [0.25; 2]);
        assert_eq!(rendered.frame(frames(4500)), [0.25; 2]);
        assert_eq!(rendered.frame(frames(5500)), [0.5; 2]);
        assert_eq!(rendered.frame(frames(8000)), [0.5; 2]);
    }
}
