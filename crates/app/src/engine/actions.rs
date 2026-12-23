//! M1 context-menu actions shared by every list (`Actions` singleton, docs/CONTRATO.md):
//! library membership of any URI, "add album/playlist to queue", "go to artist/album" of the
//! song that is playing, and the sleep timer. Network work runs on tokio; results reach QML as
//! eventos. Minutos usan un sleep; fin local usa EOF/PCM; remoto sigue los eventos del transporte.

use std::collections::HashMap;
use std::sync::atomic::{AtomicBool, AtomicU64, Ordering};
use std::sync::{Arc, Mutex, Weak};
use std::time::{Duration, Instant};

use velo_domain::{Artist, MusicProvider, Result, SearchItem, SearchResults, Track, VeloError};

use super::player::PlayerCtl;
use super::{Bus, Env};
use crate::bridge::source::SourceState;
use crate::bridge::source::{activate_device, retry_device_action};
use tokio::task::AbortHandle;
use velo_player::{Engine, discover::Discover, dj_mood, dj_request, session_api::catalog};

/// Tracks queued by "Añadir a la cola" on an album or playlist (one Web API call each).
const CONTEXT_QUEUE_MAX: usize = 50;
/// `sleep_minutes` value meaning "at the end of this song".
pub const SLEEP_END_OF_TRACK: i32 = -1;
/// Vigencia de la caché en memoria para `is_saved` al abrir menús contextuales repetidamente.
const SAVED_CACHE_TTL: Duration = Duration::from_secs(60);
const SAVED_CACHE_MAX: usize = 512;

#[derive(Clone, Copy, Debug, Default, PartialEq, Eq)]
pub enum DjRequestState {
    #[default]
    Idle,
    Searching,
    Playing,
    NoResults,
    Error,
}

impl DjRequestState {
    pub fn as_str(self) -> &'static str {
        match self {
            Self::Idle => "",
            Self::Searching => "buscando",
            Self::Playing => "sonando",
            Self::NoResults => "sin_resultados",
            Self::Error => "error",
        }
    }
}

pub enum ActionsUi {
    /// Answer to `inspect_saved`: `None` while Spotify has not answered (or failed).
    Inspected {
        generation: u64,
        uri: String,
        saved: Option<bool>,
    },
    /// A `set_saved` succeeded; every row showing `uri` can update its heart.
    Saved { uri: String, saved: bool },
    /// "Ir al artista / álbum" of the playing song, resolved through `/me/player`.
    Navigate {
        kind: &'static str,
        id: String,
        generation: u64,
    },
    /// Sleep timer state: 0 off, `SLEEP_END_OF_TRACK`, or the minutes chosen.
    Sleep {
        generation: u64,
        minutes: i32,
        /// Unix ms when the minutes timer fires; 0 when there is no deadline.
        ends_at_ms: f64,
    },
    /// Créditos parciales de la URI solicitada; JSON documentado en CONTRATO.
    Credits { uri: String, json: String },
    DjRequest {
        generation: u64,
        state: DjRequestState,
        label: String,
        /// Clave del ánimo pedido (`velo_player::dj_mood`), "" si se pidió otra cosa.
        mood: &'static str,
    },
}

pub struct ActionsCtl {
    env: Arc<Env>,
    player: Arc<PlayerCtl>,
    pub ui: Bus<ActionsUi>,
    /// Bumped by every set/cancel; a sleeping task only fires if it is still current.
    sleep_task: Mutex<SleepTask>,
    inspection: Mutex<Inspection>,
    saved_cache: Mutex<SavedCache>,
    credits_generation: AtomicU64,
    dj_busy: AtomicBool,
    dj_request: Mutex<DjRequestTask>,
    /// Sube con cada voz elegida: solo se oye la muestra de la última.
    voice_sample: AtomicU64,
}

/// `spotify:track:ID` → ("track", "ID").
pub fn parse_uri(uri: &str) -> Option<(&str, &str)> {
    let mut parts = uri.split(':');
    match (parts.next(), parts.next(), parts.next(), parts.next()) {
        (Some("spotify"), Some(kind), Some(id), None) if !kind.is_empty() && !id.is_empty() => {
            Some((kind, id))
        }
        _ => None,
    }
}

/// Public link for "Compartir → Copiar enlace".
pub fn share_url(uri: &str) -> Option<String> {
    parse_uri(uri).map(|(kind, id)| format!("https://open.spotify.com/{kind}/{id}"))
}

impl ActionsCtl {
    pub fn start(env: &Arc<Env>, player: &Arc<PlayerCtl>) -> Arc<Self> {
        Arc::new(Self {
            env: env.clone(),
            player: player.clone(),
            ui: Bus::new(),
            sleep_task: Mutex::new(SleepTask::default()),
            inspection: Mutex::new(Inspection::default()),
            saved_cache: Mutex::new(SavedCache::default()),
            credits_generation: AtomicU64::new(0),
            dj_busy: AtomicBool::new(false),
            dj_request: Mutex::new(DjRequestTask::default()),
            voice_sample: AtomicU64::new(0),
        })
    }

    fn api(&self) -> Option<Arc<dyn MusicProvider>> {
        self.env.account.api()
    }

    /// Idioma efectivo del DJ según `dj_language`, el idioma de la app y el del sistema.
    fn dj_language(&self) -> String {
        let settings = self.env.prefs.settings();
        velo_player::dj::expected_language_for(
            &settings.playback.dj_language,
            &settings.appearance.language,
        )
    }

    pub fn request_credits(self: &Arc<Self>, uri: String) {
        let generation = self.credits_generation.fetch_add(1, Ordering::SeqCst) + 1;
        let Some(engine) = self.env.audio.engine() else {
            let _ = self
                .env
                .errors
                .send("Activa la reproducción en Velo para consultar créditos.".into());
            return;
        };
        let this = self.clone();
        self.env.rt.spawn(async move {
            let result = velo_player::extras::credits(engine.session(), &uri).await;
            if this.credits_generation.load(Ordering::SeqCst) != generation
                || !this
                    .env
                    .audio
                    .engine()
                    .is_some_and(|current| Arc::ptr_eq(&current, &engine))
            {
                return;
            }
            match result {
                Ok(value) => this.ui.send(ActionsUi::Credits {
                    uri,
                    json: value.to_string(),
                }),
                Err(_) => {
                    let _ = this
                        .env
                        .errors
                        .send("Spotify no entregó créditos para esta canción.".into());
                }
            }
        });
    }

    /// DJ Livi siempre en el motor local, con la misma activación asíncrona de audio.
    pub fn start_dj(self: &Arc<Self>) {
        if self.dj_busy.swap(true, Ordering::SeqCst) {
            return;
        }
        let generation = self.player.begin_playback();
        let this = self.clone();
        self.env.rt.spawn(async move {
            let result: Result<()> = async {
                let account = this.env.account.snapshot();
                if !account.signed_in {
                    return Err(VeloError::NotAuthenticated);
                }
                if account.premium_missing() {
                    return Err(VeloError::PremiumRequired);
                }
                if !this.env.audio.ensure_ready().await || !this.player.playback_current(generation)
                {
                    return Ok(());
                }
                let engine = this.env.audio.engine().ok_or(VeloError::NoActiveDevice)?;
                let settings = this.env.prefs.settings();
                velo_player::dj::set_language_override(
                    &settings.playback.dj_language,
                    &settings.appearance.language,
                );
                this.env.audio.set_chosen_device(None);
                let result = engine.start_dj().await;
                if !this.player.playback_current(generation) {
                    engine.stop_dj();
                    return Ok(());
                }
                if result.is_ok() {
                    this.player.set_context("", "");
                }
                result.map_err(|error| VeloError::Other(super::audio::audio_message(&error)))
            }
            .await;
            this.dj_busy.store(false, Ordering::SeqCst);
            if let Err(error) = result {
                this.env.report(&error);
            }
        });
    }

    pub fn dj_request(self: &Arc<Self>, text: String) {
        let input = dj_request::validate(&text)
            .map(
                |query| match dj_mood::from_request(&super::tracklist::fold(query)) {
                    Some(mood) => DjRequestInput::Mood(mood),
                    None => DjRequestInput::Text(query.to_owned()),
                },
            )
            .ok_or("Escribe un pedido de 1 a 120 caracteres, sin caracteres de control.");
        self.begin_dj_request(input);
    }

    pub fn start_dj_for_playlist(self: &Arc<Self>, playlist_id: String) {
        self.begin_dj_request(Ok(DjRequestInput::Playlist(playlist_id)));
    }

    pub fn start_dj_mood(self: &Arc<Self>, key: &str) {
        if let Some(mood) = dj_mood::find(key) {
            self.begin_dj_request(Ok(DjRequestInput::Mood(mood)));
        }
    }

    fn begin_dj_request(self: &Arc<Self>, input: std::result::Result<DjRequestInput, &str>) {
        let mut request = self.dj_request.lock().unwrap_or_else(|e| e.into_inner());
        let generation = request.begin();
        request.mood = match &input {
            Ok(DjRequestInput::Mood(mood)) => mood.key,
            _ => "",
        };
        self.ui.send(ActionsUi::DjRequest {
            generation,
            state: request.state,
            label: String::new(),
            mood: request.mood,
        });
        let input = match input {
            Ok(input) => input,
            Err(message) => {
                self.finish_dj_request(
                    &mut request,
                    generation,
                    DjRequestState::Error,
                    String::new(),
                    Some(message.into()),
                );
                return;
            }
        };
        let playback = self.player.begin_playback();
        let this = self.clone();
        request.running = Some(
            self.env
                .rt
                .spawn(async move { this.run_dj_request(input, generation, playback).await })
                .abort_handle(),
        );
    }

    pub fn dj_request_current(&self, generation: u64) -> bool {
        self.dj_request
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .generation
            == generation
    }

    async fn run_dj_request(&self, input: DjRequestInput, generation: u64, playback: u64) {
        let result = self.prepare_dj_request(input).await;
        let (engine, first_uri, previous_occurrence, announcement, language) = {
            let mut request = self.dj_request.lock().unwrap_or_else(|e| e.into_inner());
            if request.generation != generation {
                return;
            }
            let (engine, plan) = match result {
                Ok(Some(prepared)) => prepared,
                result => {
                    let (state, message) = match result {
                        Err(message) => (DjRequestState::Error, Some(message)),
                        _ => (DjRequestState::NoResults, None),
                    };
                    self.finish_dj_request(&mut request, generation, state, String::new(), message);
                    return;
                }
            };
            if !self.dj_request_playback_current(&engine, playback) {
                self.finish_dj_request(
                    &mut request,
                    generation,
                    DjRequestState::Idle,
                    String::new(),
                    None,
                );
                return;
            }
            let first_uri = plan.uris[0].clone();
            let previous_occurrence = engine.state().borrow().occurrence;
            self.env.audio.set_chosen_device(None);
            if let Err(error) = engine.load_radio(plan.uris, plan.radio_start, false) {
                self.finish_dj_request(
                    &mut request,
                    generation,
                    DjRequestState::Error,
                    String::new(),
                    Some(super::audio::audio_message(&error)),
                );
                return;
            }
            self.player.set_context("", "");
            self.finish_dj_request(
                &mut request,
                generation,
                DjRequestState::Playing,
                plan.label,
                None,
            );
            (
                engine,
                first_uri,
                previous_occurrence,
                plan.announcement,
                plan.language,
            )
        };

        let Some(phrase) = announcement else { return };
        let Ok(Ok(clip)) = tokio::time::timeout(
            Duration::from_secs(8),
            velo_player::dj::fetch_phrase_voice_in(engine.session(), &phrase, &language),
        )
        .await
        else {
            return;
        };
        let first_is_playing = |state: &velo_player::EngineState| {
            state.occurrence != previous_occurrence
                && state.active
                && state.playing
                && state.loading.is_none()
                && state
                    .track
                    .as_ref()
                    .is_some_and(|track| track.uri == first_uri)
        };
        let mut state = engine.state();
        if !matches!(
            tokio::time::timeout(Duration::from_secs(3), state.wait_for(first_is_playing)).await,
            Ok(Ok(_))
        ) {
            return;
        }
        let request = self.dj_request.lock().unwrap_or_else(|e| e.into_inner());
        if request.generation == generation
            && self.dj_request_playback_current(&engine, playback)
            && first_is_playing(&state.borrow())
            && velo_player::dj::same_language(&language, &self.dj_language())
        {
            engine.dj_announce(clip);
        }
    }

    async fn prepare_dj_request(
        &self,
        input: DjRequestInput,
    ) -> std::result::Result<Option<(Arc<Engine>, DjRequestPlan)>, String> {
        let account = self.env.account.snapshot();
        if !account.signed_in {
            return Err(super::user_message(&VeloError::NotAuthenticated));
        }
        if account.premium_missing() {
            return Err(super::user_message(&VeloError::PremiumRequired));
        }
        if !self.env.audio.ensure_ready().await {
            return Err("Activa la reproducción en Velo para pedirle música al DJ.".into());
        }
        let engine = self.env.audio.engine().ok_or_else(|| {
            "La sesión de audio cambió. Vuelve a pedirle música al DJ.".to_owned()
        })?;
        let language = self.dj_language();
        let result = match input {
            DjRequestInput::Text(query) => plan_dj_request(&engine, &query, &language).await?,
            DjRequestInput::Playlist(id) => {
                Some(self.plan_playlist_dj(&engine, &id, &language).await?)
            }
            DjRequestInput::Mood(mood) => self.plan_mood_dj(&engine, mood, &language).await?,
        };
        Ok(result.map(|plan| (engine, plan)))
    }

    async fn plan_playlist_dj(
        &self,
        engine: &Engine,
        id: &str,
        language: &str,
    ) -> std::result::Result<DjRequestPlan, String> {
        use super::sidebar::HistoryReader;

        let (name, tracks) = super::library::LibraryCtl::dj_playlist_tracks(&self.env, engine, id)
            .await
            .map_err(|e| super::user_message(&e))?;
        let history = super::player::history::LocalHistoryReader(self.player.history.clone());
        let most_played: Vec<_> = history
            .top(usize::MAX)
            .into_iter()
            .map(|track| track.uri)
            .collect();
        let seeds = dj_request::playlist_seeds(tracks, &most_played);
        let Some(first) = seeds.first() else {
            return Err("Esta playlist no tiene canciones para el DJ.".into());
        };
        let station = dj_request::playlist_radio(engine, &seeds).await;
        if station.is_empty() {
            return Err("Spotify no pudo preparar la radio para esta playlist.".into());
        }
        Ok(DjRequestPlan {
            uris: dj_request::track_list(Some(first), station),
            announcement: Some(dj_request::playlist_announcement_for(language, &name)),
            language: language.to_owned(),
            label: name,
            radio_start: 1,
        })
    }

    /// Radio sembrada con canciones que el usuario ya escucha y que tienen ese ánimo; Velo descarta
    /// lo que lo contradice y ordena por energía, BPM y tono.
    async fn plan_mood_dj(
        &self,
        engine: &Engine,
        mood: &'static dj_mood::Mood,
        language: &str,
    ) -> std::result::Result<Option<DjRequestPlan>, String> {
        use super::sidebar::HistoryReader;
        use std::{
            collections::HashSet,
            hash::{BuildHasher, RandomState},
        };
        const SEEDS: usize = 5;
        const HISTORY: usize = 100;
        const RECENT: usize = 25;

        let mix = RandomState::new().hash_one(());
        let uris = |tracks: Vec<Track>| tracks.into_iter().map(|track| track.uri);
        let history = super::player::history::LocalHistoryReader(self.player.history.clone());
        let played: Vec<String> = uris(history.top(HISTORY)).collect();
        let known: HashSet<String> = if mood.is_surprise() {
            uris(history.top(usize::MAX)).collect()
        } else {
            uris(history.recent(RECENT)).collect()
        };

        let mut seeds = mood.seeds(
            &self.mood_songs(engine, played, false).await.songs(),
            SEEDS,
            mix,
        );
        if seeds.len() < 2 {
            // Historial corto o sin nada de ese ánimo: se parte de playlists de Spotify.
            let found = match catalog::search(engine.session(), mood.search, 0, 5).await {
                Ok(found) => found.playlists.items,
                // Con una semilla propia ya hay radio.
                Err(_) if !seeds.is_empty() => Vec::new(),
                Err(_) => return Err("No se pudo buscar música para ese ánimo.".into()),
            };
            let mut pool = Vec::new();
            for playlist in found.iter().take(2) {
                if let Ok(items) =
                    velo_player::playlist::playlist_items(engine, &playlist.uri).await
                {
                    pool.extend(items.into_iter().take(60).map(|item| item.uri));
                }
            }
            let tagged = self.mood_songs(engine, pool.clone(), false).await;
            let mut more = mood.seeds(&tagged.songs(), SEEDS, mix);
            if more.is_empty() {
                more = dj_request::playlist_seeds(pool, &[]);
            }
            more.retain(|uri| !seeds.contains(uri));
            seeds.extend(more);
            seeds.truncate(SEEDS);
        }
        if seeds.is_empty() {
            return Ok(None);
        }
        let station = dj_request::playlist_radio(engine, &seeds).await;
        if station.is_empty() {
            return Err("Spotify no pudo preparar la radio para ese ánimo.".into());
        }
        let mut order = mood.arrange(
            &self.mood_songs(engine, station, true).await.songs(),
            &known,
        );
        // Abre una canción conocida, salvo cuando se piden sorpresas.
        let opening = (!mood.is_surprise()).then(|| seeds[0].clone());
        order = dj_request::track_list(opening.as_deref(), order);
        let Some(first) = order.first() else {
            return Ok(None);
        };
        let announcement = dj_request::track_details(engine.session(), first)
            .await
            .map(|(title, artist)| mood.announcement_for(language, &title, &artist, mix));
        Ok(Some(DjRequestPlan {
            uris: order,
            label: mood.label.into(),
            announcement,
            language: language.to_owned(),
            radio_start: usize::from(opening.is_some()),
        }))
    }

    /// Etiquetas y, si se pide, análisis de cada canción. Lo que no llegue queda en blanco.
    async fn mood_songs(&self, engine: &Engine, uris: Vec<String>, sound: bool) -> MoodSongs {
        let analysis = async {
            if !sound {
                return HashMap::new();
            }
            let fetch = self.player.analysis.fetch(engine.session(), &uris);
            tokio::time::timeout(Duration::from_secs(6), fetch)
                .await
                .unwrap_or_default()
        };
        let tags = velo_player::descriptors::track_tags(engine.session(), &uris);
        let (tags, analysis) = tokio::join!(tags, analysis);
        MoodSongs {
            uris,
            tags,
            analysis,
        }
    }

    fn dj_request_playback_current(&self, engine: &Arc<Engine>, playback: u64) -> bool {
        self.player.playback_current(playback)
            && self
                .env
                .audio
                .engine()
                .is_some_and(|active| Arc::ptr_eq(&active, engine))
    }

    fn finish_dj_request(
        &self,
        request: &mut DjRequestTask,
        generation: u64,
        state: DjRequestState,
        label: String,
        error: Option<String>,
    ) {
        if request.finish(generation, state) {
            self.ui.send(ActionsUi::DjRequest {
                generation,
                state,
                label,
                mood: request.mood,
            });
            if let Some(message) = error {
                let _ = self.env.errors.send(message);
            }
        }
    }

    /// La voz recién elegida se presenta, para saber cuál es sin esperar a la próxima narración.
    /// No interrumpe al DJ si está hablando; sin motor de audio no hay dónde oírla.
    pub fn preview_dj_voice(self: &Arc<Self>) {
        let sample = self.voice_sample.fetch_add(1, Ordering::SeqCst) + 1;
        let this = self.clone();
        self.env.rt.spawn(async move {
            // Recorrer las voces con las flechas no pide una muestra por cada una.
            tokio::time::sleep(Duration::from_millis(350)).await;
            let current = || this.voice_sample.load(Ordering::SeqCst) == sample;
            let Some(engine) = this.env.audio.engine().filter(|_| current()) else {
                return;
            };
            let speaking =
                |engine: &velo_player::Engine| engine.state().borrow().dj.speech.is_some();
            if speaking(&engine) {
                return;
            }
            let language = this.dj_language();
            let clip = tokio::time::timeout(
                Duration::from_secs(8),
                velo_player::dj::fetch_sample_voice(engine.session(), &language),
            )
            .await;
            if !current()
                || speaking(&engine)
                || !velo_player::dj::same_language(&language, &this.dj_language())
            {
                return;
            }
            match clip {
                Ok(Ok(clip)) => engine.dj_announce(clip),
                _ => {
                    let _ = this
                        .env
                        .errors
                        .send("Spotify no entregó esa voz. Prueba con otra.".into());
                }
            }
        });
    }

    pub fn dj_next_segment(self: &Arc<Self>) {
        let this = self.clone();
        self.env.rt.spawn(async move {
            let result = this
                .env
                .audio
                .engine()
                .ok_or(velo_player::PlayerError::DjInactive)
                .and_then(|engine| engine.dj_next_segment());
            if let Err(error) = result {
                let _ = this.env.errors.send(super::audio::audio_message(&error));
            }
        });
    }

    /// Compatibilidad E5: reemplazado por start_dj(), conserva el envío al dispositivo elegido.
    pub fn start_dj_on(self: &Arc<Self>, device_id: String) {
        let (Some(api), Some(engine)) = (self.api(), self.env.audio.engine()) else {
            let _ = self.env.errors.send(
                "Inicia sesión y activa el audio de Velo para enviar DJ al dispositivo oficial."
                    .into(),
            );
            return;
        };
        if self.dj_busy.swap(true, Ordering::SeqCst) {
            return;
        }
        let this = self.clone();
        self.env.rt.spawn(async move {
            let result: Result<()> = async {
                let devices = api.devices().await?;
                if device_id == engine.device_id()
                    || !devices
                        .iter()
                        .any(|d| d.id.as_deref() == Some(&device_id) && d.is_active)
                {
                    return Err(VeloError::Other(
                        "Selecciona primero un dispositivo oficial activo para el DJ.".into(),
                    ));
                }
                if !this
                    .env
                    .audio
                    .engine()
                    .is_some_and(|current| Arc::ptr_eq(&current, &engine))
                {
                    return Err(VeloError::Other(
                        "La sesión de audio cambió; vuelve a intentarlo.".into(),
                    ));
                }
                velo_player::extras::start_dj(engine.session(), &device_id)
                    .await
                    .map_err(|_| {
                        VeloError::Other(
                            "Spotify no aceptó el arranque experimental del DJ.".into(),
                        )
                    })
            }
            .await;
            this.dj_busy.store(false, Ordering::SeqCst);
            if let Err(error) = result {
                this.env.report(&error);
            }
        });
    }

    /// Asks Spotify whether `uri` is in the user's library (menus ask when they open).
    pub fn inspect_saved(self: &Arc<Self>, uri: String) {
        let user_id = self.env.account.snapshot().user_id;
        let cached = self
            .saved_cache
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .get(&user_id, &uri, Instant::now());
        let generation = {
            let mut inspection = self.inspection.lock().unwrap_or_else(|e| e.into_inner());
            let generation = inspection.begin(uri.clone());
            self.ui.send(ActionsUi::Inspected {
                generation,
                uri: uri.clone(),
                saved: cached,
            });
            generation
        };
        if cached.is_some() {
            return;
        }
        let Some(api) = self.api() else { return };
        let this = self.clone();
        self.env.rt.spawn(async move {
            let saved = api.is_saved(&uri).await.ok();
            if let Some(value) = saved {
                let current_user = this.env.account.snapshot().user_id;
                if current_user == user_id && !user_id.is_empty() {
                    this.saved_cache
                        .lock()
                        .unwrap_or_else(|e| e.into_inner())
                        .put(&user_id, uri.clone(), value, Instant::now());
                }
            }
            this.inspected(generation, uri, saved);
        });
    }

    fn inspected(&self, generation: u64, uri: String, saved: Option<bool>) {
        let inspection = self.inspection.lock().unwrap_or_else(|e| e.into_inner());
        if inspection.accepts(generation, &uri) {
            self.ui.send(ActionsUi::Inspected {
                generation,
                uri,
                saved,
            });
        }
    }
    pub fn inspection_current(&self, generation: u64, uri: &str) -> bool {
        self.inspection
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .accepts(generation, uri)
    }

    /// Guardar invalida inspecciones anteriores de la misma URI, incluso ya encoladas en Qt.
    pub fn set_saved(self: &Arc<Self>, uri: String, saved: bool) {
        let Some(api) = self.api() else { return };
        let generation = {
            let mut inspection = self.inspection.lock().unwrap_or_else(|e| e.into_inner());
            if inspection.uri == uri {
                Some(inspection.begin(uri.clone()))
            } else {
                None
            }
        };
        let this = self.clone();
        self.env.rt.spawn(async move {
            match api.set_saved(&uri, saved).await {
                Ok(()) => {
                    let user_id = this.env.account.snapshot().user_id;
                    if !user_id.is_empty() {
                        this.saved_cache
                            .lock()
                            .unwrap_or_else(|e| e.into_inner())
                            .put(&user_id, uri.clone(), saved, Instant::now());
                    }
                    this.ui.send(ActionsUi::Saved {
                        uri: uri.clone(),
                        saved,
                    });
                    if let Some(generation) = generation {
                        this.inspected(generation, uri.clone(), Some(saved));
                    }
                    if parse_uri(&uri).is_some_and(|(kind, _)| kind == "playlist") {
                        super::core().library.refresh_playlists();
                    }
                    this.player.refresh_liked_if_current(&uri, saved);
                }
                Err(e) => this.env.report(&e),
            }
        });
    }
    /// Queues the tracks of an album or playlist (first CONTEXT_QUEUE_MAX), or one track.
    pub fn add_context_to_queue(self: &Arc<Self>, uri: String) {
        let Some(api) = self.api() else { return };
        let this = self.clone();
        self.env.rt.spawn(async move {
            let result: Result<()> = async {
                let uris = context_tracks(&*api, &uri).await?;
                for track in uris {
                    let call = || {
                        let api = api.clone();
                        let track = track.clone();
                        async move { api.add_to_queue(&track).await }
                    };
                    match call().await {
                        Err(VeloError::NoActiveDevice) => {
                            activate_device(&this.env, &*api, true).await?;
                            retry_device_action(call).await?;
                        }
                        other => other?,
                    }
                }
                Ok(())
            }
            .await;
            // A later failure in the batch must still reveal already accepted additions.
            this.player.refresh_queue();
            if let Err(e) = result {
                this.env.report(&e);
            }
        });
    }

    /// "Ir al artista / álbum" of the song that is playing on any device.
    pub fn open_current(self: &Arc<Self>, kind: String) {
        let kind = match kind.as_str() {
            "artist" => "artist",
            "album" => "album",
            _ => return,
        };
        let generation = self.player.current_metadata_generation();
        let this = self.clone();
        self.env.rt.spawn(async move {
            let mut views = this.player.view.subscribe();
            let target = tokio::time::timeout(Duration::from_secs(12), async {
                loop {
                    if !this.player.metadata_current(generation) {
                        return None;
                    }
                    let v = views.borrow_and_update().clone();
                    let id = if kind == "artist" {
                        v.artist_id
                    } else {
                        v.album_id
                    };
                    if !id.is_empty() {
                        return Some(id);
                    }
                    if v.uri.is_empty() || views.changed().await.is_err() {
                        return None;
                    }
                }
            })
            .await
            .ok()
            .flatten();
            if this.player.metadata_current(generation) {
                if let Some(id) = target {
                    this.ui.send(ActionsUi::Navigate {
                        kind,
                        id,
                        generation,
                    });
                }
            }
        });
    }

    /// 0 cancels; `SLEEP_END_OF_TRACK` pauses when the current song ends; else minutes.
    pub fn set_sleep_timer(self: &Arc<Self>, minutes: i32) {
        let mut task = self.sleep_task.lock().unwrap_or_else(|e| e.into_inner());
        if let Some(engine) = task.engine.take().and_then(|e| e.upgrade()) {
            engine.cancel_track_end_sleep();
        }
        if let Some(previous) = task.abort.take() {
            previous.abort();
        }
        task.generation = task.generation.wrapping_add(1);
        let generation = task.generation;
        let states = self.player.media_state.subscribe();
        let identity = sleep_identity(&states.borrow());
        if minutes == 0
            || minutes < SLEEP_END_OF_TRACK
            || (minutes == SLEEP_END_OF_TRACK && identity.is_none())
        {
            self.ui.send(ActionsUi::Sleep {
                generation,
                minutes: 0,
                ends_at_ms: 0.0,
            });
            return;
        }
        let local = if minutes == SLEEP_END_OF_TRACK && states.borrow().own_engine {
            self.env.audio.engine().and_then(|engine| {
                let uri = states.borrow().track.as_ref()?.uri.clone()?;
                match engine.sleep_at_track_end(&uri) {
                    Ok(timer) => {
                        let weak = Arc::downgrade(&engine);
                        task.engine = Some(weak.clone());
                        Some((weak, timer))
                    }
                    Err(e) => {
                        let _ = self.env.errors.send(super::audio::audio_message(&e));
                        None
                    }
                }
            })
        } else {
            None
        };
        if minutes == SLEEP_END_OF_TRACK && states.borrow().own_engine && local.is_none() {
            self.ui.send(ActionsUi::Sleep {
                generation,
                minutes: 0,
                ends_at_ms: 0.0,
            });
            return;
        }
        self.ui.send(ActionsUi::Sleep {
            generation,
            minutes,
            ends_at_ms: sleep_deadline_ms(unix_now_ms(), minutes),
        });
        let this = self.clone();
        let worker = self.env.rt.spawn(async move {
            let due = if minutes > 0 {
                tokio::time::sleep(Duration::from_secs(minutes as u64 * 60)).await;
                true
            } else {
                match local {
                    Some((engine, mut timer)) => {
                        let mut states = states;
                        loop {
                            if *timer.borrow_and_update() != velo_player::TrackEndTimerState::Armed { break; }
                            tokio::select! {
                                changed = timer.changed() => { if changed.is_err() { break; } }
                                changed = states.changed() => {
                                    if changed.is_err() { break; }
                                    let state = states.borrow().clone();
                                    if let Some(engine) = engine.upgrade() {
                                        if !state.active || !state.own_engine { engine.cancel_track_end_sleep(); break; }
                                        engine.refresh_track_end_sleep();
                                    } else { break; }
                                }
                            }
                        }
                        false // El motor ya paró en el límite del PCM, o canceló por carga manual.
                    }
                    None => wait_track_end(states, identity.clone()).await,
                }
            };
            // Serializar con cancelar/reemplazar; abortar también suelta inmediatamente el Arc.
            let task = this.sleep_task.lock().unwrap_or_else(|e| e.into_inner());
            if task.generation == generation {
                if due
                    && (minutes > 0
                        || sleep_identity(&this.player.media_state.borrow()) == identity)
                {
                    this.player.pause();
                }
                this.ui.send(ActionsUi::Sleep {
                    generation,
                    minutes: 0,
                    ends_at_ms: 0.0,
                });
            }
        });
        task.abort = Some(worker.abort_handle());
    }
    pub fn sleep_current(&self, generation: u64) -> bool {
        self.sleep_task
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .generation
            == generation
    }
}

#[derive(Default)]
struct SleepTask {
    generation: u64,
    abort: Option<AbortHandle>,
    engine: Option<Weak<velo_player::Engine>>,
}
/// Unix ms at which a `minutes` timer fires; 0 for off / end-of-song.
pub fn sleep_deadline_ms(now_ms: f64, minutes: i32) -> f64 {
    if minutes > 0 {
        now_ms + f64::from(minutes) * 60_000.0
    } else {
        0.0
    }
}

fn unix_now_ms() -> f64 {
    std::time::SystemTime::now()
        .duration_since(std::time::UNIX_EPOCH)
        .map_or(0.0, |d| d.as_millis() as f64)
}

type SleepIdentity = Option<(String, String, bool)>;
async fn wait_track_end(
    mut states: tokio::sync::watch::Receiver<SourceState>,
    identity: SleepIdentity,
) -> bool {
    loop {
        let state = states.borrow_and_update().clone();
        if sleep_identity(&state) != identity {
            return false;
        }
        if let Some(deadline) = track_deadline(&state, tokio::time::Instant::now().into_std()) {
            tokio::select! {
                biased;
                changed = states.changed() => { if changed.is_err() { return false; } }
                _ = tokio::time::sleep_until(deadline.into()) => {
                    let latest = states.borrow().clone();
                    let now = tokio::time::Instant::now().into_std();
                    if sleep_identity(&latest) == identity && latest.is_playing
                        && track_deadline(&latest, now).is_some_and(|d| d <= now) { return true; }
                }
            }
        } else if states.changed().await.is_err() {
            return false;
        }
    }
}
#[derive(Default)]
struct SavedCache {
    user_id: String,
    entries: HashMap<String, (bool, Instant)>,
}

impl SavedCache {
    fn sync_user(&mut self, user_id: &str) {
        if self.user_id != user_id {
            self.user_id = user_id.to_owned();
            self.entries.clear();
        }
    }

    fn get(&mut self, user_id: &str, uri: &str, now: Instant) -> Option<bool> {
        if user_id.is_empty() {
            self.entries.clear();
            self.user_id.clear();
            return None;
        }
        self.sync_user(user_id);
        let (saved, at) = self.entries.get(uri).copied()?;
        if now.saturating_duration_since(at) < SAVED_CACHE_TTL {
            Some(saved)
        } else {
            self.entries.remove(uri);
            None
        }
    }

    fn put(&mut self, user_id: &str, uri: String, saved: bool, now: Instant) {
        if user_id.is_empty() {
            return;
        }
        self.sync_user(user_id);
        if self.entries.len() >= SAVED_CACHE_MAX && !self.entries.contains_key(&uri) {
            self.entries
                .retain(|_, (_, at)| now.saturating_duration_since(*at) < SAVED_CACHE_TTL);
            if self.entries.len() >= SAVED_CACHE_MAX {
                self.entries.clear();
            }
        }
        self.entries.insert(uri, (saved, now));
    }
}

#[derive(Default)]
struct Inspection {
    generation: u64,
    uri: String,
}
impl Inspection {
    fn begin(&mut self, uri: String) -> u64 {
        self.generation = self.generation.wrapping_add(1);
        self.uri = uri;
        self.generation
    }
    fn accepts(&self, generation: u64, uri: &str) -> bool {
        self.generation == generation && self.uri == uri
    }
}

fn sleep_identity(state: &SourceState) -> Option<(String, String, bool)> {
    let track = state
        .track
        .as_ref()
        .filter(|t| state.active && t.duration_ms > 0)?;
    let uri = track.uri.clone().unwrap_or_else(|| {
        format!(
            "{}|{}|{}|{}",
            track.title, track.artist, track.album, track.duration_ms
        )
    });
    Some((uri, state.device_name.clone(), state.own_engine))
}

/// Artistas de la respuesta, también los que solo vinieron en `top`.
fn found_artists(results: &SearchResults) -> impl Iterator<Item = &Artist> {
    let only_top = results.top_only.iter().filter_map(|item| match item {
        SearchItem::Artist(artist) => Some(artist),
        _ => None,
    });
    results.artists.items.iter().chain(only_top)
}

fn found_tracks(results: &SearchResults) -> impl Iterator<Item = &Track> {
    let only_top = results.top_only.iter().filter_map(|item| match item {
        SearchItem::Track(track) => Some(track),
        _ => None,
    });
    results.tracks.items.iter().chain(only_top)
}

/// Semilla de un pedido al DJ: el primer artista o canción según el ranking del buscador.
fn dj_request_seed<'a>(query: &str, results: &'a SearchResults) -> Option<&'a str> {
    use super::search::rank;

    let rows: Vec<(&'a str, &'a str, String)> = found_artists(results)
        .map(|a| (a.uri.as_str(), a.name.as_str(), String::new()))
        .chain(found_tracks(results).map(|t| (t.uri.as_str(), t.title.as_str(), t.artist_line())))
        .collect();
    let docs: Vec<_> = rows
        .iter()
        .map(|(uri, title, artists)| rank::Doc {
            uri,
            title,
            artists,
        })
        .collect();
    let best = *rank::order(query, &docs, &results.top).first()?;
    // Sin coincidencia por nombre ni orden de Spotify (un ánimo, una letra): la primera canción.
    if !rank::matches(query, &docs[best]) && !results.top.iter().any(|uri| uri == rows[best].0) {
        if let Some(track) = results.tracks.items.first() {
            return Some(&track.uri);
        }
    }
    Some(rows[best].0)
}

enum DjRequestInput {
    Text(String),
    Playlist(String),
    Mood(&'static dj_mood::Mood),
}

struct MoodSongs {
    uris: Vec<String>,
    tags: HashMap<String, Vec<String>>,
    analysis: HashMap<String, Arc<velo_player::analysis::TrackAnalysis>>,
}

impl MoodSongs {
    fn songs(&self) -> Vec<dj_mood::Song<'_>> {
        self.uris
            .iter()
            .map(|uri| dj_mood::Song {
                uri: uri.clone(),
                tags: self.tags.get(uri).cloned().unwrap_or_default(),
                analysis: self.analysis.get(uri).map(Arc::as_ref),
            })
            .collect()
    }
}

struct DjRequestPlan {
    uris: Vec<String>,
    label: String,
    announcement: Option<String>,
    language: String,
    radio_start: usize,
}

async fn plan_dj_request(
    engine: &Engine,
    query: &str,
    language: &str,
) -> std::result::Result<Option<DjRequestPlan>, String> {
    let results = catalog::search(engine.session(), query, 0, 10)
        .await
        .map_err(|_| "No se pudo buscar el pedido en Spotify.".to_owned())?;
    let Some(seed) = dj_request_seed(query, &results) else {
        return Ok(None);
    };
    let artist = found_artists(&results).find(|artist| artist.uri == seed);
    let track = if let Some(artist) = artist {
        found_tracks(&results).find(|track| {
            track
                .artists
                .iter()
                .any(|credit| credit.id.as_deref() == Some(artist.id.as_str()))
        })
    } else {
        found_tracks(&results).find(|track| track.uri == seed)
    };
    let station = match Discover::new(engine, &[]).radio(seed).await {
        Ok(station) => station.tracks,
        Err(velo_player::discover::DiscoverError::Empty) => Vec::new(),
        Err(_) => return Err("Spotify no pudo preparar la radio para este pedido.".into()),
    };
    let uris = dj_request::track_list(track.map(|track| track.uri.as_str()), station);
    let Some(first) = uris.first() else {
        return Ok(None);
    };
    let details = match track {
        Some(track) => Some((track.title.clone(), track.artist_line())),
        None => dj_request::track_details(engine.session(), first).await,
    };
    let (label, announcement) = match details {
        Some((title, artist)) => {
            let phrase = dj_request::announcement_for(language, query, &title, &artist);
            let label = if artist.is_empty() {
                title
            } else {
                format!("{title} · {artist}")
            };
            (label, Some(phrase))
        }
        None => (
            artist.map_or_else(|| query.to_owned(), |artist| artist.name.clone()),
            None,
        ),
    };
    Ok(Some(DjRequestPlan {
        uris,
        label,
        announcement,
        language: language.to_owned(),
        radio_start: usize::from(track.is_some()),
    }))
}

#[derive(Default)]
struct DjRequestTask {
    generation: u64,
    mood: &'static str,
    state: DjRequestState,
    running: Option<AbortHandle>,
}

impl DjRequestTask {
    fn begin(&mut self) -> u64 {
        if let Some(task) = self.running.take() {
            task.abort();
        }
        self.generation = self.generation.wrapping_add(1);
        self.state = DjRequestState::Searching;
        self.generation
    }

    fn finish(&mut self, generation: u64, state: DjRequestState) -> bool {
        if self.generation != generation || self.state != DjRequestState::Searching {
            return false;
        }
        self.state = state;
        true
    }
}

#[cfg(test)]
mod dj_request_tests {
    use super::*;
    use velo_domain::{Artist, ArtistRef, SearchResults};

    #[test]
    fn dj_request_seed_follows_the_search_ranking() {
        let track = |uri: &str| Track {
            id: None,
            uri: uri.into(),
            title: "Tema".into(),
            artists: vec![],
            album: String::new(),
            album_id: None,
            duration_ms: 1000,
            explicit: false,
            images: vec![],
            added_at: None,
        };
        let mut results = SearchResults::default();
        results.tracks.items = vec![track("spotify:track:first"), track("spotify:track:second")];
        results.artists.items.push(Artist {
            id: "artist".into(),
            uri: "spotify:artist:artist".into(),
            name: "Beyoncé".into(),
            images: vec![],
            genres: vec![],
            followers: None,
        });
        assert_eq!(
            dj_request_seed("BEYONCE", &results),
            Some("spotify:artist:artist")
        );
        assert_eq!(
            dj_request_seed("Beyoncé en vivo", &results),
            Some("spotify:artist:artist")
        );
        // Un ánimo que no nombra nada: la primera canción.
        assert_eq!(
            dj_request_seed("algo tranquilo", &results),
            Some("spotify:track:first")
        );
        results.artists.items.insert(
            0,
            Artist {
                id: "other".into(),
                uri: "spotify:artist:other".into(),
                name: "Gustavo Cerati".into(),
                images: vec![],
                genres: vec![],
                followers: None,
            },
        );
        results.artists.items.push(Artist {
            id: "miller".into(),
            uri: "spotify:artist:miller".into(),
            name: "Mac Miller".into(),
            images: vec![],
            genres: vec![],
            followers: None,
        });
        results.tracks.items[1].artists = vec![ArtistRef {
            id: Some("miller".into()),
            name: "Mac Miller".into(),
        }];
        for query in ["mac miller", "macmiler"] {
            assert_eq!(
                dj_request_seed(query, &results),
                Some("spotify:artist:miller"),
                "{query}"
            );
        }
        assert_eq!(dj_request_seed("otro", &SearchResults::default()), None);
    }

    #[test]
    fn dj_language_uses_dj_setting_or_app_language_when_auto() {
        let rt = super::super::r4b_test_support::runtime();
        let (_dir, env) = super::super::test_env(&rt);
        let player = PlayerCtl::for_test(&env);
        let actions = ActionsCtl::start(&env, &player);
        // App en español.
        env.prefs.update_settings(|s| {
            s.playback.dj_language.clear();
            s.appearance.language = "es".into();
        });
        assert!(velo_player::dj::is_spanish(&actions.dj_language()));
        // App en inglés.
        env.prefs.update_settings(|s| {
            s.playback.dj_language.clear();
            s.appearance.language = "en".into();
        });
        assert!(!velo_player::dj::is_spanish(&actions.dj_language()));
        // App en «Sistema» sigue el idioma del sistema.
        env.prefs.update_settings(|s| {
            s.playback.dj_language.clear();
            s.appearance.language = "system".into();
        });
        assert_eq!(
            actions.dj_language(),
            velo_player::dj::resolve_language("", "system", &velo_player::dj::preferred_locale())
        );
        // Ajuste manual `dj_language` gana sobre el idioma de la app en ambos sentidos.
        env.prefs.update_settings(|s| {
            s.appearance.language = "es".into();
            s.playback.dj_language = "en-US".into();
        });
        assert_eq!(actions.dj_language(), "en-US");
        env.prefs.update_settings(|s| {
            s.appearance.language = "en".into();
            s.playback.dj_language = "es".into();
        });
        assert!(velo_player::dj::is_spanish(&actions.dj_language()));
    }

    #[test]
    fn dj_request_only_finishes_the_latest_pending_request() {
        let mut pending = DjRequestTask::default();
        assert_eq!(pending.state.as_str(), "");
        let first = pending.begin();
        assert_eq!(pending.state.as_str(), "buscando");
        let second = pending.begin();
        assert_ne!(first, second);
        assert!(!pending.finish(first, DjRequestState::Error));
        assert_eq!(pending.state.as_str(), "buscando");
        assert!(pending.finish(second, DjRequestState::Playing));
        assert_eq!(pending.state.as_str(), "sonando");
        assert!(!pending.finish(second, DjRequestState::Error));
        let third = pending.begin();
        assert!(pending.finish(third, DjRequestState::NoResults));
        assert_eq!(pending.state.as_str(), "sin_resultados");
        let fourth = pending.begin();
        assert!(pending.finish(fourth, DjRequestState::Error));
        assert_eq!(pending.state.as_str(), "error");
    }
}

fn track_deadline(state: &SourceState, now: Instant) -> Option<Instant> {
    if !state.is_playing {
        return None;
    }
    let duration = state.track.as_ref()?.duration_ms;
    let elapsed = now.saturating_duration_since(state.position_at).as_millis() as u64;
    Some(
        now + Duration::from_millis(
            duration.saturating_sub(state.position_ms.saturating_add(elapsed)),
        ),
    )
}
async fn context_tracks(api: &dyn MusicProvider, uri: &str) -> Result<Vec<String>> {
    let (kind, id) = parse_uri(uri).ok_or(VeloError::NotFound)?;
    let page: Vec<Track> = match kind {
        "track" | "episode" => return Ok(vec![uri.to_string()]),
        "album" => {
            api.album_tracks(id, 0, CONTEXT_QUEUE_MAX as u32)
                .await?
                .items
        }
        "playlist" => {
            api.playlist_tracks(id, 0, CONTEXT_QUEUE_MAX as u32)
                .await?
                .items
        }
        _ => return Err(VeloError::Forbidden("queue".into())),
    };
    Ok(page
        .into_iter()
        .map(|t| t.uri)
        .filter(|u| !u.is_empty())
        .take(CONTEXT_QUEUE_MAX)
        .collect())
}

#[cfg(test)]
mod tests {
    #[test]
    fn v92_partial_album_add_refreshes_accepted_queue_rows() {
        use super::super::r4b_test_support::{ManualTime, Server, runtime, settle};
        let rt = runtime();
        let (_dir, env) = super::super::test_env(&rt);
        rt.block_on(async {
            let _time = ManualTime::new();
            let mut server = Server::new().await;
            env.account.set_test_provider(server.provider());
            let player = PlayerCtl::for_test(&env);
            let actions = ActionsCtl::start(&env, &player);
            actions.add_context_to_queue("spotify:album:album".into());
            let album = server.next().await;
            assert_eq!(album.path, "/albums/album");
            album.respond(
                200,
                serde_json::json!({"id":"album","uri":"spotify:album:album","name":"Album"}),
            );
            server.next().await.respond(
                200,
                serde_json::json!({"items": [
                {"uri":"spotify:track:a","name":"A"}, {"uri":"spotify:track:b","name":"B"}
            ],"total":2}),
            );
            let first = server.next().await;
            assert!(first.path.starts_with("/me/player/queue"));
            first.respond(204, serde_json::Value::Null);
            server.next().await.respond(
                403,
                serde_json::json!({"error":{"status":403,"message":"rejected"}}),
            );
            let refresh = server.next().await;
            assert_eq!(refresh.path, "/me/player/queue");
            refresh.respond(
                200,
                serde_json::json!({"queue":[{"uri":"spotify:track:a","name":"A"}]}),
            );
            settle().await;
            assert_eq!(player.view.borrow().queue_status, "ready");
        });
    }
    #[test]
    fn sleep_deadline_only_for_minutes() {
        assert_eq!(super::sleep_deadline_ms(1_000.0, 2), 121_000.0);
        assert_eq!(super::sleep_deadline_ms(1_000.0, 0), 0.0);
        assert_eq!(
            super::sleep_deadline_ms(1_000.0, super::SLEEP_END_OF_TRACK),
            0.0
        );
    }

    use super::*;

    #[test]
    fn dj_actions_report_inactive_and_premium_errors_without_opening_audio() {
        let rt = super::super::r4b_test_support::runtime();
        let (_dir, env) = super::super::test_env(&rt);
        let player = PlayerCtl::for_test(&env);
        let actions = ActionsCtl::start(&env, &player);
        rt.block_on(async {
            let mut errors = env.errors.subscribe();
            actions.dj_next_segment();
            assert_eq!(
                errors.recv().await.unwrap(),
                "El DJ no está sonando en Velo."
            );
            env.account.view.send_modify(|v| {
                v.signed_in = true;
                v.user_id = "u".into();
                v.is_premium = false;
            });
            actions.start_dj();
            assert_eq!(
                errors.recv().await.unwrap(),
                "Esta acción requiere Spotify Premium."
            );
            assert!(!env.audio.view.borrow().busy && env.audio.engine().is_none());
            assert!(!actions.dj_busy.load(Ordering::SeqCst));
        });
    }

    #[test]
    fn uris_parse_and_share_as_open_spotify_links() {
        assert_eq!(parse_uri("spotify:album:abc"), Some(("album", "abc")));
        assert_eq!(parse_uri("spotify:user:me:collection"), None);
        assert_eq!(parse_uri("http://x"), None);
        assert_eq!(
            share_url("spotify:track:4cOdK2wGLETKBW3PvgPWqT").as_deref(),
            Some("https://open.spotify.com/track/4cOdK2wGLETKBW3PvgPWqT")
        );
        assert_eq!(share_url("spotify:track:"), None);
    }

    #[test]
    fn m1_end_of_song_follows_pause_seek_and_cancels_on_track_or_device_change() {
        use crate::bridge::source::SourceTrack;
        let now = Instant::now();
        let mut state = SourceState {
            active: true,
            is_playing: true,
            position_ms: 40_000,
            position_at: now,
            track: Some(SourceTrack {
                title: "A".into(),
                artist: "X".into(),
                album: "Y".into(),
                duration_ms: 100_000,
                uri: Some("spotify:track:a".into()),
                thumbnail: None,
                cover_url: None,
            }),
            ..SourceState::default()
        };
        let identity = sleep_identity(&state);
        assert_eq!(
            track_deadline(&state, now),
            Some(now + Duration::from_secs(60))
        );
        state.is_playing = false;
        assert_eq!(track_deadline(&state, now + Duration::from_secs(90)), None);
        assert_eq!(sleep_identity(&state), identity);
        state.is_playing = true;
        state.position_at = now + Duration::from_secs(90);
        assert_eq!(
            track_deadline(&state, state.position_at),
            Some(now + Duration::from_secs(150))
        );
        state.position_ms = 95_000;
        assert_eq!(
            track_deadline(&state, state.position_at),
            Some(now + Duration::from_secs(95))
        );
        state.position_ms = 5_000;
        assert_eq!(
            track_deadline(&state, state.position_at),
            Some(now + Duration::from_secs(185))
        );
        state.track.as_mut().unwrap().uri = Some("spotify:track:b".into());
        assert_ne!(sleep_identity(&state), identity);
        state.track.as_mut().unwrap().uri = Some("spotify:track:a".into());
        state.device_name = "Teléfono".into();
        assert_ne!(sleep_identity(&state), identity);
    }
    #[test]
    fn m2_inverted_inspections_and_save_invalidate_older_responses() {
        let mut state = Inspection::default();
        let a = state.begin("a".into());
        let b = state.begin("b".into());
        assert!(state.accepts(b, "b"));
        assert!(!state.accepts(a, "a"));
        let saved = state.begin("b".into());
        assert!(!state.accepts(b, "b"));
        assert!(state.accepts(saved, "b"));
    }
    #[tokio::test(start_paused = true)]
    async fn m1_watch_waits_without_deadline_in_pause_recomputes_seek_and_aborts_on_change() {
        use crate::bridge::source::SourceTrack;
        let mut state = SourceState {
            active: true,
            is_playing: true,
            position_at: tokio::time::Instant::now().into_std(),
            track: Some(SourceTrack {
                title: "A".into(),
                artist: "X".into(),
                album: "Y".into(),
                duration_ms: 10_000,
                uri: Some("spotify:track:a".into()),
                thumbnail: None,
                cover_url: None,
            }),
            ..SourceState::default()
        };
        let identity = sleep_identity(&state);
        let (tx, rx) = tokio::sync::watch::channel(state.clone());
        let task = tokio::spawn(wait_track_end(rx, identity.clone()));
        tokio::task::yield_now().await;
        state.is_playing = false;
        state.position_ms = 2_000;
        tx.send_replace(state.clone());
        tokio::task::yield_now().await;
        tokio::time::advance(Duration::from_secs(30)).await;
        assert!(!task.is_finished(), "No vence mientras está en pausa");
        state.is_playing = true;
        state.position_at = tokio::time::Instant::now().into_std();
        tx.send_replace(state.clone());
        tokio::task::yield_now().await;
        state.position_ms = 9_000;
        state.position_at = tokio::time::Instant::now().into_std();
        tx.send_replace(state.clone());
        tokio::task::yield_now().await;
        tokio::time::advance(Duration::from_millis(500)).await;
        assert!(!task.is_finished());
        state.position_ms = 1_000;
        state.position_at = tokio::time::Instant::now().into_std();
        tx.send_replace(state.clone());
        tokio::task::yield_now().await;
        tokio::time::advance(Duration::from_secs(2)).await;
        assert!(!task.is_finished(), "Seek atrás extiende el plazo");
        state.track.as_mut().unwrap().uri = Some("spotify:track:b".into());
        tx.send_replace(state.clone());
        assert!(!task.await.unwrap(), "Cambiar cancela, no pausa B");
        let rx = tx.subscribe();
        let identity = sleep_identity(&state);
        let finish = tokio::spawn(wait_track_end(rx, identity));
        tokio::task::yield_now().await;
        tokio::time::advance(Duration::from_secs(10)).await;
        assert!(
            finish.await.unwrap(),
            "La nueva pista vence desde su ancla vigente"
        );
    }
    #[tokio::test(start_paused = true)]
    async fn m1_cancel_aborts_wait_and_releases_captured_state() {
        let held = Arc::new(());
        let weak = Arc::downgrade(&held);
        let task = tokio::spawn(async move {
            let _held = held;
            tokio::time::sleep(Duration::from_secs(900)).await;
        });
        tokio::task::yield_now().await;
        task.abort();
        assert!(task.await.unwrap_err().is_cancelled());
        assert!(weak.upgrade().is_none());
    }
}
