//! F1/F2: búsqueda con tareas cancelables y publicación por generación. Sin Timer de Qt.
use std::{
    collections::{HashMap, HashSet},
    sync::{Arc, Mutex},
    time::Duration,
};

use serde_json::{Value, json};
use tokio::{sync::watch, task::AbortHandle};
use velo_domain::{
    Album, Artist, CoverArtService, MusicProvider, Playlist, SearchItem, SearchResults, Track,
    VeloError,
};
use velo_player::LoadTarget;

use super::{
    Env,
    player::PlayerCtl,
    rows::{file_url, image_of},
};
use crate::{
    bridge::source::{PlayRoute, activate_device, retry_device_action},
    model::ModelOp,
};

pub const SEARCH_ROLES: &str = "kind,objectId,uri,title,subtitle,imageUrl,artistId,albumId,album,year,durationMs,following,followingKnown,followingBusy,artistsJson";
pub const MODELS: usize = 7;
pub const PAGE: u32 = 10;
pub const DEBOUNCE: Duration = Duration::from_millis(250);
/// Filas del desplegable: textos completados arriba y luego entidades.
const COMPLETIONS: usize = 3;
const SUGGESTIONS: usize = 6;

#[derive(Debug, Clone, PartialEq)]
pub struct SearchView {
    pub generation: u64,
    pub query: String,
    pub suggestion_query: String,
    pub kind: String,
    pub loading: bool,
    pub suggesting: bool,
    pub has_more: bool,
    pub error: String,
    pub suggestion_error: String,
    /// Sugerencias, resultados filtrados, canciones, artistas, playlists, álbumes, mejor.
    pub models: [Vec<Value>; MODELS],
    pub followed_artist_id: String,
    pub artist_followed: bool,
    pub artist_followed_known: bool,
    pub artist_follow_busy: bool,
}
impl Default for SearchView {
    fn default() -> Self {
        Self {
            generation: 0,
            query: String::new(),
            suggestion_query: String::new(),
            kind: "all".into(),
            loading: false,
            suggesting: false,
            has_more: false,
            error: String::new(),
            suggestion_error: String::new(),
            models: Default::default(),
            followed_artist_id: String::new(),
            artist_followed: false,
            artist_followed_known: false,
            artist_follow_busy: false,
        }
    }
}

#[derive(Clone)]
struct Hit {
    row: Value,
    image: Option<String>,
}

fn hit(
    kind: &str,
    id: &str,
    uri: &str,
    title: &str,
    subtitle: String,
    image: Option<String>,
) -> Hit {
    Hit {
        row: json!({"kind":kind,"objectId":id,"uri":uri,"title":title,"subtitle":subtitle,
        "imageUrl":"","artistId":"","albumId":"","album":"","year":0,"durationMs":0,
        "following":false,"followingKnown":false,"followingBusy":false,"artistsJson":""}),
        image,
    }
}

fn track_hit(t: &Track) -> Hit {
    let mut h = hit(
        "track",
        t.id.as_deref().unwrap_or_default(),
        &t.uri,
        &t.title,
        t.artist_line(),
        image_of(&t.images),
    );
    h.row["artistId"] = json!(
        t.artists
            .first()
            .and_then(|a| a.id.as_deref())
            .unwrap_or_default()
    );
    h.row["albumId"] = json!(t.album_id.as_deref().unwrap_or_default());
    h.row["album"] = json!(t.album);
    h.row["durationMs"] = json!(t.duration_ms);
    h.row["artistsJson"] = json!(super::rows::artists_json(&t.artists));
    h
}
fn artist_hit(a: &Artist) -> Hit {
    let mut h = hit(
        "artist",
        &a.id,
        &a.uri,
        &a.name,
        String::new(),
        image_of(&a.images),
    );
    h.row["artistId"] = json!(a.id);
    h
}
fn playlist_hit(p: &Playlist) -> Hit {
    hit(
        "playlist",
        &p.id,
        &p.uri,
        &p.name,
        p.owner.clone(),
        image_of(&p.images),
    )
}
fn album_hit(a: &Album) -> Hit {
    let mut h = hit(
        "album",
        &a.id,
        &a.uri,
        &a.name,
        a.artists
            .iter()
            .map(|x| x.name.as_str())
            .collect::<Vec<_>>()
            .join(", "),
        image_of(&a.images),
    );
    h.row["albumId"] = json!(a.id);
    h.row["artistId"] = json!(
        a.artists
            .first()
            .and_then(|x| x.id.as_deref())
            .unwrap_or_default()
    );
    h.row["artistsJson"] = json!(super::rows::artists_json(&a.artists));
    h.row["year"] = json!(super::rows::release_year(&a.release_date));
    h
}

/// Listas por tipo en el orden del servidor: canciones, artistas, playlists, álbumes.
fn lists(results: &SearchResults) -> [Vec<Hit>; 4] {
    [
        results.tracks.items.iter().map(track_hit).collect(),
        results.artists.items.iter().map(artist_hit).collect(),
        results.playlists.items.iter().map(playlist_hit).collect(),
        results.albums.items.iter().map(album_hit).collect(),
    ]
}

/// Orden en que se piden las portadas: el mejor resultado, lo primero de cada sección y el resto,
/// incluido lo que solo vino en `top` y no está en ninguna lista.
fn image_order(all: &[Hit], lists: [Vec<Hit>; 4]) -> Vec<Hit> {
    const FIRST: usize = 5;
    let (first, rest): (Vec<_>, Vec<_>) = lists
        .into_iter()
        .flat_map(|list| list.into_iter().enumerate())
        .partition(|(place, _)| *place < FIRST);
    let mut seen = HashSet::new();
    all.iter()
        .take(1)
        .cloned()
        .chain(first.into_iter().chain(rest).map(|(_, hit)| hit))
        .chain(all.iter().skip(1).cloned())
        .filter(|hit| seen.insert(hit.row["uri"].to_string()))
        .collect()
}

/// Lo comparable de una fila; el dueño de una playlist no es su artista.
fn doc(row: &Value) -> rank::Doc<'_> {
    let text = |key: &str| row[key].as_str().unwrap_or_default();
    rank::Doc {
        uri: text("uri"),
        title: text("title"),
        artists: match text("kind") {
            "track" | "album" => text("subtitle"),
            _ => "",
        },
    }
}

/// Todas las filas de una respuesta en el orden de «Todo» (ver [`rank::order`]).
fn ranked(query: &str, results: &SearchResults) -> Vec<Hit> {
    let [tracks, artists, playlists, albums] = lists(results);
    // A igual puntuación y sin `top`: por puesto en su lista; artista, canción, álbum, playlist.
    let groups = [artists, tracks, albums, playlists];
    let mut all = Vec::new();
    for i in 0..groups.iter().map(Vec::len).max().unwrap_or(0) {
        all.extend(groups.iter().filter_map(|group| group.get(i).cloned()));
    }
    all.extend(results.top_only.iter().map(|item| match item {
        SearchItem::Track(t) => track_hit(t),
        SearchItem::Artist(a) => artist_hit(a),
        SearchItem::Album(a) => album_hit(a),
        SearchItem::Playlist(p) => playlist_hit(p),
    }));
    let docs: Vec<_> = all.iter().map(|h| doc(&h.row)).collect();
    rank::order(query, &docs, &results.top)
        .into_iter()
        .map(|i| all[i].clone())
        .collect()
}

/// Pestañas por tipo: orden del servidor, salvo la guarda de [`rank::guard`].
fn guard_list<T>(query: &str, items: &mut [T], to_hit: fn(&T) -> Hit) {
    let hits: Vec<Hit> = items.iter().map(to_hit).collect();
    let docs: Vec<_> = hits.iter().map(|h| doc(&h.row)).collect();
    if let Some(i) = rank::guard(query, &docs) {
        items[..=i].rotate_right(1);
    }
}

pub fn valid_type(kind: &str) -> bool {
    matches!(kind, "all" | "track" | "artist" | "playlist" | "album")
}
fn type_model(kind: &str) -> Option<usize> {
    match kind {
        "track" => Some(2),
        "artist" => Some(3),
        "playlist" => Some(4),
        "album" => Some(5),
        _ => None,
    }
}

pub fn row_changes(rows: &[Value], old: &[Value]) -> Vec<ModelOp> {
    row_changes_for(
        rows,
        old,
        &[
            "kind",
            "objectId",
            "uri",
            "title",
            "subtitle",
            "artistId",
            "albumId",
            "album",
            "year",
            "durationMs",
            "artistsJson",
        ],
        &["imageUrl", "following", "followingKnown", "followingBusy"],
    )
}

/// Diferencias según los roles del modelo que recibe la publicación.
pub(super) fn row_changes_for(
    rows: &[Value],
    old: &[Value],
    fixed: &[&str],
    fields: &[&'static str],
) -> Vec<ModelOp> {
    if rows.len() < old.len()
        || rows
            .iter()
            .zip(old)
            .any(|(a, b)| fixed.iter().any(|key| a[*key] != b[*key]))
    {
        return vec![ModelOp::Replace(rows.to_vec())];
    }
    let mut changes = Vec::new();
    for (row, (a, b)) in rows.iter().zip(old).enumerate() {
        for &field in fields {
            if a[field] != b[field] {
                changes.push(ModelOp::SetField {
                    row,
                    field,
                    value: a[field].clone(),
                });
            }
        }
    }
    if rows.len() > old.len() {
        changes.push(ModelOp::Append(rows[old.len()..].to_vec()));
    }
    changes
}

#[derive(Default)]
struct Slot {
    generation: u64,
    task: Option<AbortHandle>,
}
impl Slot {
    fn cancel(&mut self) -> u64 {
        self.generation = self.generation.wrapping_add(1);
        if let Some(task) = self.task.take() {
            task.abort();
        }
        self.generation
    }
}
#[derive(Default)]
struct Follow {
    version: u64,
    known: Option<bool>,
    busy: bool,
}
#[derive(Default)]
struct Inner {
    suggest: Slot,
    full: Slot,
    results: SearchResults,
    /// Filas de «Todo», ya ordenadas; al paginar solo se añade al final.
    all: Vec<Hit>,
    next_offset: u32,
    more: [bool; 4], // track, artist, playlist, album
    follows: HashMap<String, Follow>,
    account_generation: u64,
}
impl Inner {
    fn generation(&self, suggest: bool) -> u64 {
        if suggest {
            self.suggest.generation
        } else {
            self.full.generation
        }
    }
}

pub struct SearchCtl {
    env: Arc<Env>,
    player: Arc<PlayerCtl>,
    /// Mutex serializa cambio de generación y publicación; nunca se mantiene durante await.
    inner: Mutex<Inner>,
    pub view: watch::Sender<SearchView>,
    image_permits: Arc<tokio::sync::Semaphore>,
    #[cfg(test)]
    test_api: Mutex<Option<Arc<dyn MusicProvider>>>,
}

impl SearchCtl {
    pub fn new(env: &Arc<Env>, player: &Arc<PlayerCtl>) -> Arc<Self> {
        Arc::new(Self {
            env: env.clone(),
            player: player.clone(),
            inner: Mutex::new(Inner::default()),
            view: watch::channel(SearchView::default()).0,
            image_permits: Arc::new(tokio::sync::Semaphore::new(4)),
            #[cfg(test)]
            test_api: Mutex::new(None),
        })
    }
    fn api(&self) -> Option<Arc<dyn MusicProvider>> {
        #[cfg(test)]
        if let Some(api) = self
            .test_api
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .clone()
        {
            return Some(api);
        }
        self.env.account.api()
    }
    pub fn clear(&self) {
        let mut state = self.inner.lock().unwrap_or_else(|e| e.into_inner());
        state.suggest.cancel();
        state.full.cancel();
        state.results = SearchResults::default();
        state.all.clear();
        state.follows.clear();
        state.account_generation = state.account_generation.wrapping_add(1);
        self.view.send_replace(SearchView::default());
    }
    pub fn is_current(&self, view: &SearchView) -> bool {
        self.inner
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .full
            .generation
            == view.generation
    }
    /// Navegar cancela búsquedas; conserva escrituras de seguimiento aún en vuelo.
    pub fn leave(&self) {
        let mut state = self.inner.lock().unwrap_or_else(|e| e.into_inner());
        state.suggest.cancel();
        state.full.cancel();
        state.results = SearchResults::default();
        state.all.clear();
        state.more = [false; 4];
        state.next_offset = 0;
        self.view.send_replace(SearchView::default());
    }
    pub fn cancel_suggestions(&self) {
        let mut state = self.inner.lock().unwrap_or_else(|e| e.into_inner());
        state.suggest.cancel();
        self.view.send_modify(|v| {
            v.models[0].clear();
            v.suggesting = false;
            v.suggestion_query.clear();
            v.suggestion_error.clear();
        });
    }
    pub fn suggest(self: &Arc<Self>, query: String) {
        let query = query.trim().to_string();
        if query.is_empty() {
            self.cancel_suggestions();
            return;
        }
        let mut state = self.inner.lock().unwrap_or_else(|e| e.into_inner());
        let ticket = state.suggest.cancel();
        // U4: las filas anteriores siguen visibles hasta que llegan las de la consulta nueva
        // (como Spotify): vaciarlas en cada tecla cerraba y reabría el desplegable.
        self.view.send_modify(|v| {
            v.suggestion_query = query.clone();
            v.suggesting = true;
            v.suggestion_error.clear();
        });
        let this = self.clone();
        let task = self.env.rt.spawn(async move {
            tokio::time::sleep(DEBOUNCE).await;
            let result = match this.api() {
                Some(api) => api.search_suggestions(&query).await,
                None => Err(VeloError::NotAuthenticated),
            };
            let mut items = Vec::new();
            if let Ok(found) = &result {
                items.extend(found.queries.iter().take(COMPLETIONS).map(|text| {
                    let uri = format!("spotify:search:{text}");
                    hit("query", "", &uri, text, String::new(), None)
                }));
                items.extend(ranked(&query, &found.results).into_iter().take(SUGGESTIONS));
            }
            {
                let state = this.inner.lock().unwrap_or_else(|e| e.into_inner());
                if state.suggest.generation != ticket {
                    return;
                }
                this.view.send_modify(|v| {
                    v.suggesting = false;
                    v.models[0] = items.iter().map(|h| h.row.clone()).collect();
                    v.suggestion_error = result
                        .as_ref()
                        .err()
                        .map(super::user_message)
                        .unwrap_or_default();
                    update_follow_rows(v, &state.follows);
                });
            }
            this.fill_images(ticket, true, items);
        });
        state.suggest.task = Some(task.abort_handle());
    }
    pub fn submit(self: &Arc<Self>, query: String) {
        self.cancel_suggestions();
        let query = query.trim().to_string();
        let mut state = self.inner.lock().unwrap_or_else(|e| e.into_inner());
        let ticket = state.full.cancel();
        state.results = SearchResults::default();
        state.all.clear();
        state.next_offset = 0;
        state.more = [false; 4];
        self.view.send_modify(|v| {
            v.generation = ticket;
            v.query = query.clone();
            v.kind = "all".into();
            v.loading = !query.is_empty();
            v.error.clear();
            v.has_more = false;
            for rows in &mut v.models[1..] {
                rows.clear();
            }
        });
        if !query.is_empty() {
            self.launch_full(&mut state, ticket, query, 0);
        }
    }
    fn launch_full(self: &Arc<Self>, state: &mut Inner, ticket: u64, query: String, offset: u32) {
        let this = self.clone();
        let task = self.env.rt.spawn(async move {
            let result = match this.api() {
                Some(api) => api.search(&query, offset, PAGE).await,
                None => Err(VeloError::NotAuthenticated),
            };
            let items = {
                let mut state = this.inner.lock().unwrap_or_else(|e| e.into_inner());
                if state.full.generation != ticket {
                    return;
                }
                match result {
                    Ok(mut page) => {
                        state.more = [
                            page.tracks.has_more(),
                            page.artists.has_more(),
                            page.playlists.has_more(),
                            page.albums.has_more(),
                        ];
                        state.next_offset = offset + PAGE;
                        // El orden de relevancia y la guarda valen para la primera página; las
                        // siguientes se añaden detrás sin mover lo ya mostrado.
                        if offset > 0 {
                            page.top.clear();
                            page.top_only.clear();
                        }
                        let fresh = ranked(&query, &page);
                        if offset == 0 {
                            guard_list(&query, &mut page.tracks.items, track_hit);
                            guard_list(&query, &mut page.artists.items, artist_hit);
                            guard_list(&query, &mut page.playlists.items, playlist_hit);
                            guard_list(&query, &mut page.albums.items, album_hit);
                            state.results = page;
                        } else {
                            state.results.tracks.items.extend(page.tracks.items);
                            state.results.artists.items.extend(page.artists.items);
                            state.results.playlists.items.extend(page.playlists.items);
                            state.results.albums.items.extend(page.albums.items);
                        }
                        for h in fresh {
                            if !state.all.iter().any(|old| old.row["uri"] == h.row["uri"]) {
                                state.all.push(h);
                            }
                        }
                        let mut lists = lists(&state.results);
                        this.view.send_modify(|v| {
                            // Mantener miniaturas ya obtenidas al paginar; solo descargar las nuevas.
                            let images: HashMap<String, String> = v.models[1..]
                                .iter()
                                .flatten()
                                .chain(state.all.iter().map(|h| &h.row))
                                .filter_map(|r| {
                                    let uri = r["uri"].as_str()?;
                                    let url = r["imageUrl"].as_str()?;
                                    (!url.is_empty()).then(|| (uri.to_string(), url.to_string()))
                                })
                                .collect();
                            for h in lists.iter_mut().flatten().chain(state.all.iter_mut()) {
                                if let Some(url) = h.row["uri"].as_str().and_then(|u| images.get(u))
                                {
                                    h.row["imageUrl"] = json!(url);
                                    h.image = None;
                                }
                            }
                            v.loading = false;
                            v.error.clear();
                            for rows in &mut v.models[2..6] {
                                rows.clear();
                            }
                            for h in lists.iter().flatten() {
                                if let Some(i) = h.row["kind"].as_str().and_then(type_model) {
                                    v.models[i].push(h.row.clone());
                                }
                            }
                            v.models[6] = state.all.iter().take(1).map(|h| h.row.clone()).collect();
                            rebuild_filtered(v, &state);
                            update_follow_rows(v, &state.follows);
                        });
                        image_order(&state.all, lists)
                    }
                    Err(e) => {
                        this.view.send_modify(|v| {
                            v.loading = false;
                            v.error = super::user_message(&e);
                        });
                        Vec::new()
                    }
                }
            };
            this.fill_images(ticket, false, items);
        });
        state.full.task = Some(task.abort_handle());
    }
    pub fn set_type(self: &Arc<Self>, kind: String) {
        if !valid_type(&kind) {
            return;
        }
        let this = self.clone();
        let ticket = {
            let state = self.inner.lock().unwrap_or_else(|e| e.into_inner());
            self.view.send_modify(|v| {
                v.kind = kind.clone();
                v.has_more = has_more(&state, &kind);
            });
            state.full.generation
        };
        self.env.rt.spawn(async move {
            let state = this.inner.lock().unwrap_or_else(|e| e.into_inner());
            if state.full.generation != ticket {
                return;
            }
            this.view.send_modify(|v| {
                if v.kind == kind {
                    rebuild_filtered(v, &state);
                    update_follow_rows(v, &state.follows);
                }
            });
        });
    }
    pub fn more(self: &Arc<Self>) {
        let mut state = self.inner.lock().unwrap_or_else(|e| e.into_inner());
        let (query, loading, more) = {
            let v = self.view.borrow();
            (v.query.clone(), v.loading, v.has_more)
        };
        if loading || !more || state.next_offset >= 1000 {
            return;
        }
        let ticket = state.full.generation;
        let offset = state.next_offset;
        self.view.send_modify(|v| v.loading = true);
        self.launch_full(&mut state, ticket, query, offset);
    }
    fn fill_images(self: &Arc<Self>, ticket: u64, suggest: bool, items: Vec<Hit>) {
        tracing::debug!(
            suggest,
            rows = items.len(),
            with_image = items.iter().filter(|i| i.image.is_some()).count(),
            "search: filling images"
        );
        let me = self.clone();
        // Una sola tarea reparte los turnos: así las portadas empiezan en el orden de `items`.
        self.env.rt.spawn(async move {
            for item in items {
                let Some(url) = item.image else {
                    continue;
                };
                let Ok(permit) = me.image_permits.clone().acquire_owned().await else {
                    return;
                };
                if !me.holds(suggest, ticket) {
                    return;
                }
                let uri = item.row["uri"].clone();
                let image = me.clone().fill_image(ticket, suggest, uri, url);
                me.env.rt.spawn(async move {
                    image.await;
                    drop(permit);
                });
            }
        });
    }
    fn holds(&self, suggest: bool, ticket: u64) -> bool {
        self.inner
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .generation(suggest)
            == ticket
    }
    async fn fill_image(self: Arc<Self>, ticket: u64, suggest: bool, uri: Value, url: String) {
        let path = match self.env.covers.thumbnail(&url, 128).await {
            Ok(path) => path,
            Err(error) => {
                tracing::debug!(%error, suggest, "search: thumbnail failed");
                return;
            }
        };
        let mut state = self.inner.lock().unwrap_or_else(|e| e.into_inner());
        if state.generation(suggest) != ticket {
            return;
        }
        if !suggest {
            for h in &mut state.all {
                if h.row["uri"] == uri {
                    h.row["imageUrl"] = json!(file_url(&path));
                }
            }
        }
        self.view.send_modify(|v| {
            let models = if suggest {
                &mut v.models[..1]
            } else {
                &mut v.models[1..]
            };
            for rows in models {
                for row in rows {
                    if row["uri"] == uri {
                        row["imageUrl"] = json!(file_url(&path));
                    }
                }
            }
        });
    }
    pub fn play(self: &Arc<Self>, index: i32, best: bool) {
        let row = {
            let v = self.view.borrow();
            if best {
                v.models[6].first()
            } else {
                usize::try_from(index).ok().and_then(|i| v.models[1].get(i))
            }
            .cloned()
        };
        let Some(row) = row else {
            return;
        };
        let Some(uri) = row["uri"]
            .as_str()
            .filter(|u| velo_player::discover::validate_seed(u).is_ok())
            .map(str::to_string)
        else {
            return;
        };
        let kind = row["kind"].as_str().unwrap_or_default().to_string();
        let title = row["title"].as_str().unwrap_or_default().to_string();
        let this = self.clone();
        let generation = self.player.begin_playback();
        self.env.rt.spawn(async move {
            let route = match this.player.prepare_playback().await {
                Ok(Some(route)) if this.player.playback_current(generation) => route,
                Ok(_) => return,
                Err(e) => {
                    this.env.report(&e);
                    return;
                }
            };
            match kind.as_str() {
                "track" => this.player.set_context("", ""),
                _ => this.player.set_context(&uri, &title),
            }
            if route == PlayRoute::Velo {
                let Some(engine) = this.env.audio.engine() else {
                    return;
                };
                let result = if kind == "track" {
                    let shuffle = this.player.view.borrow().shuffle;
                    this.player
                        .load_search_track(&engine, uri, shuffle, generation)
                        .await
                } else {
                    engine.load(LoadTarget::Context {
                        uri,
                        index: None,
                        shuffle: false,
                    })
                };
                if let Err(e) = result {
                    let _ = this.env.errors.send(super::audio::audio_message(&e));
                }
            } else if let Some(api) = this.api() {
                let call = || {
                    let api = api.clone();
                    let uri = uri.clone();
                    let kind = kind.clone();
                    async move {
                        if kind == "track" {
                            api.play_uris(&[uri], None).await
                        } else {
                            api.play_context(&uri, None).await
                        }
                    }
                };
                let result = match call().await {
                    Err(VeloError::NoActiveDevice) => {
                        match activate_device(&this.env, &*api, true).await {
                            Ok(()) => retry_device_action(call).await,
                            Err(e) => Err(e),
                        }
                    }
                    other => other,
                };
                if let Err(e) = result {
                    this.env.report(&e);
                }
            }
        });
    }
    pub fn inspect_followed(self: &Arc<Self>, id: String) {
        self.follow(id, None);
    }
    pub fn set_followed(self: &Arc<Self>, id: String, on: bool) {
        self.follow(id, Some(on));
    }
    fn follow(self: &Arc<Self>, id: String, on: Option<bool>) {
        let uri = format!("spotify:artist:{id}");
        if velo_player::discover::validate_seed(&uri).is_err() {
            return;
        }
        let api = self.api();
        let mut state = self.inner.lock().unwrap_or_else(|e| e.into_inner());
        let epoch = state.account_generation;
        let follow = state.follows.entry(id.clone()).or_default();
        if follow.busy {
            self.view.send_modify(|v| {
                v.followed_artist_id = id.clone();
                update_follow_rows(v, &state.follows);
            });
            return;
        }
        follow.version = follow.version.wrapping_add(1);
        let ticket = follow.version;
        follow.busy = true;
        self.view.send_modify(|v| {
            v.followed_artist_id = id.clone();
            update_follow_rows(v, &state.follows);
        });
        let this = self.clone();
        self.env.rt.spawn(async move {
            {
                let state = this.inner.lock().unwrap_or_else(|e| e.into_inner());
                if state.account_generation != epoch {
                    return;
                }
            }
            let result = match api {
                Some(api) => match on {
                    Some(on) => api.set_saved(&uri, on).await.map(|()| on),
                    None => api.is_saved(&uri).await,
                },
                None => Err(VeloError::NotAuthenticated),
            };
            let mut state = this.inner.lock().unwrap_or_else(|e| e.into_inner());
            if state.account_generation != epoch {
                return;
            }
            let Some(follow) = state.follows.get_mut(&id).filter(|f| f.version == ticket) else {
                return;
            };
            follow.busy = false;
            match result {
                Ok(saved) => follow.known = Some(saved),
                Err(e) => this.env.report(&e),
            }
            this.view
                .send_modify(|v| update_follow_rows(v, &state.follows));
        });
    }
}

fn rebuild_filtered(v: &mut SearchView, state: &Inner) {
    if let Some(model) = type_model(&v.kind) {
        v.models[1] = v.models[model].clone();
    } else {
        v.models[1] = state.all.iter().map(|h| h.row.clone()).collect();
    }
    v.has_more = has_more(state, &v.kind);
}
fn has_more(state: &Inner, kind: &str) -> bool {
    state.next_offset < 1000
        && match kind {
            "track" => state.more[0],
            "artist" => state.more[1],
            "playlist" => state.more[2],
            "album" => state.more[3],
            _ => state.more.iter().any(|x| *x),
        }
}
fn update_follow_rows(v: &mut SearchView, follows: &HashMap<String, Follow>) {
    for rows in &mut v.models {
        for row in rows {
            if row["kind"] != "artist" {
                continue;
            }
            if let Some(f) = row["objectId"].as_str().and_then(|id| follows.get(id)) {
                row["following"] = json!(f.known.unwrap_or(false));
                row["followingKnown"] = json!(f.known.is_some());
                row["followingBusy"] = json!(f.busy);
            }
        }
    }
    if let Some(f) = follows.get(&v.followed_artist_id) {
        v.artist_followed = f.known.unwrap_or(false);
        v.artist_followed_known = f.known.is_some();
        v.artist_follow_busy = f.busy;
    }
}

/// Orden de los resultados de búsqueda: puro, sin red ni estado.
pub mod rank {
    use std::cmp::Reverse;

    use super::super::tracklist::fold;

    /// Lo que se compara de un resultado. `artists` vale menos que `title`.
    #[derive(Debug, Clone, Copy)]
    pub struct Doc<'a> {
        pub uri: &'a str,
        pub title: &'a str,
        pub artists: &'a str,
    }

    /// Palabras sin mayúsculas, tildes ni signos («Guns N' Roses» → guns, n, roses).
    fn words(text: &str) -> Vec<String> {
        fold(text)
            .replace(['\'', '’'], "")
            .split(|c: char| !c.is_alphanumeric())
            .filter(|word| !word.is_empty())
            .map(str::to_string)
            .collect()
    }

    struct Text {
        /// Palabras, parejas vecinas pegadas («macmiller») y todo junto («acdc»).
        parts: Vec<String>,
        squashed: String,
    }

    fn text(value: &str) -> Text {
        let mut parts = words(value);
        let squashed = parts.concat();
        let pairs: Vec<String> = parts.windows(2).map(|pair| pair.concat()).collect();
        if parts.len() > 2 {
            parts.push(squashed.clone());
        }
        parts.extend(pairs);
        Text { parts, squashed }
    }

    /// Distancia de edición; trasponer dos letras vecinas cuenta como un error.
    fn distance(a: &str, b: &str) -> usize {
        let a: Vec<char> = a.chars().collect();
        let b: Vec<char> = b.chars().collect();
        let mut table = vec![vec![0; b.len() + 1]; a.len() + 1];
        for (i, row) in table.iter_mut().enumerate() {
            row[0] = i;
        }
        for (j, cell) in table[0].iter_mut().enumerate() {
            *cell = j;
        }
        for i in 1..=a.len() {
            for j in 1..=b.len() {
                let change = usize::from(a[i - 1] != b[j - 1]);
                let mut best = (table[i - 1][j] + 1)
                    .min(table[i][j - 1] + 1)
                    .min(table[i - 1][j - 1] + change);
                if i > 1 && j > 1 && a[i - 1] == b[j - 2] && a[i - 2] == b[j - 1] {
                    best = best.min(table[i - 2][j - 2] + 1);
                }
                table[i][j] = best;
            }
        }
        table[a.len()][b.len()]
    }

    /// 4 igual, 3 palabra cortada, 2 errata, 1 cortada y con errata, 0 nada.
    fn word_score(query: &str, prefix: bool, text: &Text) -> u32 {
        let len = query.chars().count();
        // Errores tolerados según el largo de lo escrito.
        let slack = match len {
            0..=3 => 0,
            4..=7 => 1,
            _ => 2,
        };
        text.parts
            .iter()
            .map(|word| {
                if word == query {
                    4
                } else if prefix && word.starts_with(query) {
                    3
                } else if slack == 0 {
                    0
                } else if distance(query, word) <= slack {
                    2
                } else {
                    let cut: String = word.chars().take(len).collect();
                    u32::from(distance(query, &cut) <= slack)
                }
            })
            .max()
            .unwrap_or(0)
    }

    /// El orden de los campos es el de importancia.
    #[derive(Debug, Clone, Copy, Default, PartialEq, Eq, PartialOrd, Ord)]
    struct Score {
        /// Palabras buscadas que aparecen en el título o en el artista.
        matched: usize,
        /// El título es justo lo buscado.
        exact: bool,
        quality: u32,
    }

    fn score(query: &[String], doc: &Doc) -> Score {
        let (title, artists) = (text(doc.title), text(doc.artists));
        let mut score = Score::default();
        for (i, word) in query.iter().enumerate() {
            // Una letra suelta solo vale como comienzo si es lo último que se está escribiendo.
            let prefix = i + 1 == query.len() || word.chars().count() > 1;
            let best =
                (word_score(word, prefix, &title) * 2).max(word_score(word, prefix, &artists));
            score.matched += usize::from(best > 0);
            score.quality += best;
        }
        if !query.is_empty() && query.concat() == title.squashed {
            score.matched = query.len();
            score.exact = true;
        }
        score
    }

    /// ¿Comparte alguna palabra, comienzo o errata con lo buscado?
    pub fn matches(query: &str, doc: &Doc) -> bool {
        score(&words(query), doc).matched > 0
    }

    /// Guarda de cordura: el índice que debe pasar al frente cuando el primero no tiene
    /// nada que ver con lo buscado. El que lo desplaza coincide en al menos la mitad de las
    /// palabras, para que una suelta no mueva una búsqueda por letra.
    pub fn guard(query: &str, docs: &[Doc]) -> Option<usize> {
        let query = words(query);
        if query.is_empty() || score(&query, docs.first()?).matched > 0 {
            return None;
        }
        docs.iter()
            .position(|doc| score(&query, doc).matched * 2 >= query.len())
    }

    /// Índices de `docs` en el orden final. Manda `top` (URIs por relevancia del servidor); el
    /// resto va detrás por puntuación local, y los empates conservan el orden recibido.
    pub fn order(query: &str, docs: &[Doc], top: &[String]) -> Vec<usize> {
        let mut order = Vec::with_capacity(docs.len());
        for uri in top {
            if let Some(i) = docs.iter().position(|doc| doc.uri == uri) {
                if !order.contains(&i) {
                    order.push(i);
                }
            }
        }
        let words = words(query);
        let mut rest: Vec<usize> = (0..docs.len()).filter(|i| !order.contains(i)).collect();
        rest.sort_by_cached_key(|&i| Reverse(score(&words, &docs[i])));
        order.extend(rest);
        let sorted: Vec<Doc> = order.iter().map(|&i| docs[i]).collect();
        if let Some(i) = guard(query, &sorted) {
            order[..=i].rotate_right(1);
        }
        order
    }

    #[cfg(test)]
    mod tests {
        use super::*;

        fn doc<'a>(title: &'a str, artists: &'a str) -> Doc<'a> {
            Doc {
                uri: title,
                title,
                artists,
            }
        }
        /// Títulos en el orden final.
        fn titles<'a>(query: &str, docs: &[Doc<'a>], top: &[&str]) -> Vec<&'a str> {
            let top: Vec<String> = top.iter().map(|s| s.to_string()).collect();
            order(query, docs, &top)
                .into_iter()
                .map(|i| docs[i].title)
                .collect()
        }

        #[test]
        fn mac_never_brings_an_unrelated_artist_first() {
            let docs = [
                doc("Gustavo Cerati", ""),
                doc("Mac Miller", ""),
                doc("Mac DeMarco", ""),
                doc("Fleetwood Mac", ""),
            ];
            // Sin top (Web API): lo que no coincide queda al final; empates, orden del servidor.
            assert_eq!(
                titles("Mac", &docs, &[]),
                [
                    "Mac Miller",
                    "Mac DeMarco",
                    "Fleetwood Mac",
                    "Gustavo Cerati"
                ]
            );
            // Con top: la guarda adelanta al primero que sí coincide y el resto conserva el orden.
            assert_eq!(
                titles(
                    "Mac",
                    &docs,
                    &["Gustavo Cerati", "Fleetwood Mac", "Mac Miller"]
                ),
                [
                    "Fleetwood Mac",
                    "Gustavo Cerati",
                    "Mac Miller",
                    "Mac DeMarco"
                ]
            );
        }

        #[test]
        fn top_order_wins_when_its_first_entry_matches_even_by_artist() {
            let docs = [
                doc("Mac", "Otro"),
                doc("Self Care", "Mac Miller"),
                doc("Mac Miller", ""),
            ];
            assert_eq!(
                titles("mac", &docs, &["Self Care", "Mac Miller"]),
                ["Self Care", "Mac Miller", "Mac"]
            );
        }

        #[test]
        fn accents_cut_words_typos_and_word_order() {
            let docs = [
                doc("Ruido", ""),
                doc("Beyoncé", ""),
                doc("Fleetwood Mac", ""),
                doc("Metallica", ""),
                doc("Swimming", "Mac Miller"),
                doc("Guns N' Roses", ""),
                doc("AC/DC", ""),
            ];
            for (query, expected) in [
                ("beyonce", "Beyoncé"),
                ("BEYONCÉ!", "Beyoncé"),
                ("fleetw", "Fleetwood Mac"),
                ("metalica", "Metallica"),
                ("metlalica", "Metallica"),
                ("mac fleetwood", "Fleetwood Mac"),
                ("miller swimming", "Swimming"),
                ("guns n roses", "Guns N' Roses"),
                ("acdc", "AC/DC"),
            ] {
                assert_eq!(titles(query, &docs, &[])[0], expected, "{query}");
                assert_eq!(titles(query, &docs, &["Ruido"])[0], expected, "top {query}");
            }
        }

        #[test]
        fn title_weighs_more_than_artist_and_exact_title_wins() {
            let docs = [
                doc("Dreams", "Queen Tribute"),
                doc("Queens of the Stone Age", ""),
                doc("Queen", ""),
            ];
            assert_eq!(
                titles("queen", &docs, &[]),
                ["Queen", "Queens of the Stone Age", "Dreams"]
            );
            // Dos palabras buscadas pesan más que una.
            let docs = [doc("Mac", ""), doc("Mac Miller", "")];
            assert_eq!(titles("mac miller", &docs, &[])[0], "Mac Miller");
            assert_eq!(titles("macmiler", &docs, &[])[0], "Mac Miller");
        }

        #[test]
        fn a_query_that_matches_nothing_keeps_the_server_order() {
            let docs = [
                doc("Bohemian Rhapsody", "Queen"),
                doc("Lágrimas", ""),
                doc("Max", ""),
            ];
            for query in ["is this the real life", "mac", "zzz", "", "  ¿? "] {
                let same = ["Bohemian Rhapsody", "Lágrimas", "Max"];
                assert_eq!(titles(query, &docs, &[]), same, "{query}");
                assert_eq!(
                    titles(query, &docs, &["Bohemian Rhapsody"]),
                    same,
                    "{query}"
                );
                assert_eq!(guard(query, &docs), None, "{query}");
            }
        }

        #[test]
        fn a_stray_word_does_not_displace_the_top_result_of_a_lyric_search() {
            let docs = [doc("Bohemian Rhapsody", "Queen"), doc("Real Love", "")];
            assert_eq!(
                titles("is this the real life", &docs, &["Bohemian Rhapsody"])[0],
                "Bohemian Rhapsody"
            );
        }

        #[test]
        fn top_entries_that_are_unknown_or_repeated_are_ignored() {
            let docs = [doc("Uno", ""), doc("Dos", "")];
            assert_eq!(
                titles("zzz", &docs, &["spotify:show:x", "Dos", "Dos"]),
                ["Dos", "Uno"]
            );
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use velo_spotify::{MemoryTokenStore, SpotifyConfig, SpotifyProvider, TokenStore};
    use wiremock::{
        Mock, MockServer, ResponseTemplate,
        matchers::{method, path, query_param},
    };

    async fn fixture_ctl(
        rt: &tokio::runtime::Runtime,
    ) -> (tempfile::TempDir, MockServer, Arc<SearchCtl>) {
        let (dir, env) = super::super::test_env(rt);
        let server = MockServer::start().await;
        let tokens = Arc::new(MemoryTokenStore::new());
        tokens.save("refresh-fixture").unwrap();
        Mock::given(method("POST"))
            .and(path("/api/token"))
            .respond_with(
                ResponseTemplate::new(200)
                    .set_body_json(json!({"access_token":"access-fixture","expires_in":3600})),
            )
            .mount(&server)
            .await;
        let api = Arc::new(SpotifyProvider::new(
            SpotifyConfig {
                client_id: "fixture".into(),
                api_base: server.uri(),
                accounts_base: server.uri(),
                redirect_port: 0,
            },
            tokens,
        ));
        let ctl = SearchCtl::new(&env, &PlayerCtl::start(&env));
        *ctl.test_api.lock().unwrap() = Some(api);
        (dir, server, ctl)
    }
    fn fixture() -> Value {
        serde_json::from_str(include_str!("../../tests/fixtures/search.json")).unwrap()
    }
    async fn idle(ctl: &SearchCtl, suggest: bool) {
        let mut view = ctl.view.subscribe();
        tokio::time::timeout(Duration::from_secs(4), async {
            loop {
                let busy = {
                    let v = view.borrow_and_update();
                    if suggest { v.suggesting } else { v.loading }
                };
                if !busy {
                    break;
                }
                view.changed().await.unwrap();
            }
        })
        .await
        .unwrap();
    }
    async fn filter(ctl: &Arc<SearchCtl>, kind: &str) {
        let mut view = ctl.view.subscribe();
        ctl.set_type(kind.into());
        let model = type_model(kind).unwrap();
        tokio::time::timeout(Duration::from_secs(4), async {
            loop {
                let ready = {
                    let v = view.borrow_and_update();
                    v.kind == kind && v.models[1] == v.models[model]
                };
                if ready {
                    break;
                }
                view.changed().await.unwrap();
            }
        })
        .await
        .unwrap();
    }

    #[test]
    fn debounce_only_sends_the_latest_query_and_clear_sends_nothing() {
        let rt = tokio::runtime::Runtime::new().unwrap();
        rt.block_on(async {
            let (_dir, server, ctl) = fixture_ctl(&rt).await;
            Mock::given(path("/search"))
                .and(query_param("q", "mac"))
                .and(query_param("limit", "10"))
                .respond_with(ResponseTemplate::new(200).set_body_json(fixture()))
                .expect(1)
                .mount(&server)
                .await;
            ctl.suggest("m".into());
            ctl.suggest("ma".into());
            ctl.suggest("mac".into());
            idle(&ctl, true).await;
            assert_eq!(ctl.view.borrow().models[0].len(), 2);
            ctl.suggest("cancelado".into());
            // U4: while the new query waits, the previous rows stay (the popup does not blink).
            {
                let v = ctl.view.borrow();
                assert_eq!(v.suggestion_query, "cancelado");
                assert!(v.suggesting);
                assert_eq!(v.models[0].len(), 2);
            }
            ctl.suggest("  ".into());
            tokio::time::sleep(DEBOUNCE + Duration::from_millis(50)).await;
            let requests = server.received_requests().await.unwrap();
            assert_eq!(
                requests
                    .iter()
                    .filter(|r| r.url.path() == "/search")
                    .count(),
                1
            );
            assert!(ctl.view.borrow().models[0].is_empty());
        });
    }

    #[test]
    fn cancel_inflight_request_keeps_new_results_after_old_response() {
        let rt = tokio::runtime::Runtime::new().unwrap();
        rt.block_on(async {
            let (_dir, server, ctl) = fixture_ctl(&rt).await;
            Mock::given(path("/search"))
                .and(query_param("q", "viejo"))
                .respond_with(
                    ResponseTemplate::new(200)
                        .set_body_json(fixture())
                        .set_delay(Duration::from_millis(700)),
                )
                .expect(1)
                .mount(&server)
                .await;
            let mut newer = fixture();
            newer["artists"]["items"][0]["name"] = json!("Nuevo");
            Mock::given(path("/search"))
                .and(query_param("q", "nuevo"))
                .respond_with(ResponseTemplate::new(200).set_body_json(newer))
                .expect(1)
                .mount(&server)
                .await;
            ctl.suggest("viejo".into());
            tokio::time::timeout(Duration::from_secs(3), async {
                loop {
                    if server
                        .received_requests()
                        .await
                        .unwrap()
                        .iter()
                        .any(|r| r.url.query_pairs().any(|(k, v)| k == "q" && v == "viejo"))
                    {
                        break;
                    }
                    tokio::task::yield_now().await;
                }
            })
            .await
            .unwrap();
            ctl.suggest("nuevo".into());
            idle(&ctl, true).await;
            tokio::time::sleep(Duration::from_millis(750)).await;
            let v = ctl.view.borrow();
            assert_eq!(v.suggestion_query, "nuevo");
            assert_eq!(v.models[0][0]["title"], "Nuevo");
        });
    }

    #[test]
    fn full_results_filter_without_network_and_use_per_type_pagination() {
        let rt = tokio::runtime::Runtime::new().unwrap();
        rt.block_on(async {
            let (_dir, server, ctl) = fixture_ctl(&rt).await;
            Mock::given(path("/search"))
                .and(query_param("offset", "0"))
                .and(query_param("limit", "10"))
                .respond_with(ResponseTemplate::new(200).set_body_json(fixture()))
                .expect(1)
                .mount(&server)
                .await;
            let mut page = fixture();
            page["tracks"]["offset"] = json!(10);
            page["tracks"]["items"][0]["name"] = json!("Página 2");
            page["artists"]["items"] = json!([]);
            page["artists"]["offset"] = json!(10);
            Mock::given(path("/search"))
                .and(query_param("offset", "10"))
                .respond_with(ResponseTemplate::new(200).set_body_json(page))
                .expect(1)
                .mount(&server)
                .await;
            ctl.submit("Mac".into());
            idle(&ctl, false).await;
            assert_eq!(ctl.view.borrow().models[6][0]["kind"], "artist");
            filter(&ctl, "artist").await;
            assert!(!ctl.view.borrow().has_more);
            ctl.more();
            filter(&ctl, "track").await;
            assert!(ctl.view.borrow().has_more);
            ctl.view.send_modify(|v| v.models[2][0]["imageUrl"] = json!("file:///cached.jpg"));
            let previous = ctl.view.borrow().models[2].clone();
            ctl.more();
            idle(&ctl, false).await;
            assert_eq!(ctl.view.borrow().models[2].len(), 2);
            assert!(matches!(row_changes(&ctl.view.borrow().models[2], &previous).as_slice(), [ModelOp::Append(rows)] if rows.len()==1));
            for model in &ctl.view.borrow().models {
                for row in model {
                    for role in SEARCH_ROLES.split(',') {
                        assert!(row.get(role).is_some(), "falta {role}");
                    }
                    let expected = if row["kind"] == "track" { "file:///cached.jpg" } else { "" };
                    assert_eq!(row["imageUrl"], expected);
                }
            }
            ctl.set_type("invalid".into());
            assert_eq!(ctl.view.borrow().kind, "track");
        });
    }

    #[test]
    fn follow_write_is_not_optimistic_and_failure_preserves_previous_state() {
        let rt = tokio::runtime::Runtime::new().unwrap();
        rt.block_on(async {
            let (_dir, server, ctl) = fixture_ctl(&rt).await;
            let id = "4LLpKhyESsyAXpc4laK94U";
            let uri = format!("spotify:artist:{id}");
            Mock::given(method("GET"))
                .and(path("/me/library/contains"))
                .and(query_param("uris", uri.as_str()))
                .respond_with(ResponseTemplate::new(200).set_body_json(json!([true])))
                .expect(1)
                .mount(&server)
                .await;
            Mock::given(method("DELETE"))
                .and(path("/me/library"))
                .respond_with(ResponseTemplate::new(403).set_delay(Duration::from_millis(150)))
                .expect(1)
                .mount(&server)
                .await;
            let wait = || async {
                let mut v = ctl.view.subscribe();
                tokio::time::timeout(Duration::from_secs(4), async {
                    loop {
                        if !v.borrow_and_update().artist_follow_busy {
                            break;
                        }
                        v.changed().await.unwrap();
                    }
                })
                .await
                .unwrap();
            };
            ctl.inspect_followed(id.into());
            wait().await;
            assert!(ctl.view.borrow().artist_followed);
            ctl.set_followed(id.into(), false);
            assert!(ctl.view.borrow().artist_follow_busy);
            assert!(ctl.view.borrow().artist_followed);
            wait().await;
            assert!(ctl.view.borrow().artist_followed);
            assert!(ctl.view.borrow().artist_followed_known);
        });
    }

    #[test]
    fn thumbnail_changes_preserve_identity() {
        let mut rows =
            vec![json!({"kind":"track","uri":"t","title":"Mac","subtitle":"x","imageUrl":""})];
        let old = rows.clone();
        rows[0]["imageUrl"] = json!("file:///cover.png");
        assert!(matches!(
            row_changes(&rows, &old).as_slice(),
            [ModelOp::SetField {
                row: 0,
                field: "imageUrl",
                ..
            }]
        ));
    }

    fn named(id: &str, name: &str) -> Artist {
        Artist {
            id: id.into(),
            uri: format!("spotify:artist:{id}"),
            name: name.into(),
            images: vec![],
            genres: vec![],
            followers: None,
        }
    }

    #[test]
    fn covers_are_asked_for_in_the_order_they_are_seen() {
        let mut results = SearchResults::default();
        results.artists.items = ["a", "b", "c", "d", "e", "f"]
            .map(|id| named(id, id))
            .into();
        let [tracks, artists, playlists, _] = lists(&results);
        let albums = ["x", "y"].map(|id| artist_hit(&named(id, id))).into();
        let all = ["c", "top", "x"].map(|id| artist_hit(&named(id, id)));
        let order: Vec<_> = image_order(&all, [tracks, artists, playlists, albums])
            .iter()
            .map(|hit| hit.row["title"].as_str().unwrap().to_string())
            .collect();
        assert_eq!(order, ["c", "a", "b", "d", "e", "x", "y", "f", "top"]);
    }

    #[test]
    fn search_ranking_mixes_top_only_entries_without_repeating_them() {
        let mut results = SearchResults::default();
        results.artists.items = vec![named("c", "Gustavo Cerati"), named("m", "Mac Miller")];
        results.top_only = vec![SearchItem::Artist(named("d", "Mac DeMarco"))];
        results.top = ["c", "d", "m"]
            .map(|id| format!("spotify:artist:{id}"))
            .into();
        let titles: Vec<_> = ranked("mac", &results)
            .iter()
            .map(|h| h.row["title"].as_str().unwrap().to_string())
            .collect();
        assert_eq!(titles, ["Mac DeMarco", "Gustavo Cerati", "Mac Miller"]);
    }

    #[test]
    fn search_mac_never_leads_with_an_unrelated_artist_and_paging_only_appends() {
        let rt = tokio::runtime::Runtime::new().unwrap();
        rt.block_on(async {
            let (_dir, server, ctl) = fixture_ctl(&rt).await;
            let artist = |id: &str, name: &str| json!({"id":id,"uri":format!("spotify:artist:{id}"),"name":name,"images":[]});
            let mut first = fixture();
            first["artists"] = json!({"offset":0,"limit":10,"total":21,
                "items":[artist("c", "Gustavo Cerati"), artist("m", "Mac Miller")]});
            first["tracks"]["items"] = json!([]);
            let mut second = first.clone();
            second["artists"] = json!({"offset":10,"limit":10,"total":21,"items":[artist("e", "Mac")]});
            for (offset, body) in [("0", first), ("10", second)] {
                Mock::given(path("/search"))
                    .and(query_param("offset", offset))
                    .respond_with(ResponseTemplate::new(200).set_body_json(body))
                    .mount(&server)
                    .await;
            }
            let titles = |model: usize| -> Vec<String> {
                ctl.view.borrow().models[model]
                    .iter()
                    .map(|r| r["title"].as_str().unwrap().to_string())
                    .collect()
            };
            ctl.suggest("mac".into());
            idle(&ctl, true).await;
            assert_eq!(titles(0), ["Mac Miller", "Gustavo Cerati"]);
            ctl.submit("mac".into());
            idle(&ctl, false).await;
            assert_eq!(titles(6), ["Mac Miller"]);
            assert_eq!(titles(3), ["Mac Miller", "Gustavo Cerati"]);
            assert_eq!(titles(1), ["Mac Miller", "Gustavo Cerati"]);
            ctl.more();
            idle(&ctl, false).await;
            assert_eq!(titles(6), ["Mac Miller"]);
            assert_eq!(titles(3), ["Mac Miller", "Gustavo Cerati", "Mac"]);
            assert_eq!(titles(1), ["Mac Miller", "Gustavo Cerati", "Mac"]);
        });
    }

    #[test]
    fn follow_and_unfollow_update_every_artist_row_only_after_confirmation() {
        let rt = tokio::runtime::Runtime::new().unwrap();
        rt.block_on(async {
            let (_dir, server, ctl) = fixture_ctl(&rt).await;
            let id = "4LLpKhyESsyAXpc4laK94U";
            Mock::given(path("/search"))
                .respond_with(ResponseTemplate::new(200).set_body_json(fixture()))
                .expect(1)
                .mount(&server)
                .await;
            for verb in ["PUT", "DELETE"] {
                Mock::given(method(verb))
                    .and(path("/me/library"))
                    .and(query_param("uris", format!("spotify:artist:{id}")))
                    .respond_with(ResponseTemplate::new(204).set_delay(Duration::from_millis(100)))
                    .expect(1)
                    .mount(&server)
                    .await;
            }
            ctl.submit("Mac".into());
            idle(&ctl, false).await;
            for saved in [true, false] {
                ctl.set_followed(id.into(), saved);
                let mut view = ctl.view.subscribe();
                tokio::time::timeout(Duration::from_secs(4), async {
                    loop {
                        if !view.borrow_and_update().artist_follow_busy {
                            break;
                        }
                        view.changed().await.unwrap();
                    }
                })
                .await
                .unwrap();
                let v = ctl.view.borrow();
                assert_eq!(v.artist_followed, saved);
                assert!(v.artist_followed_known);
                for rows in &v.models {
                    for row in rows.iter().filter(|r| r["kind"] == "artist") {
                        assert_eq!(row["following"], saved);
                        assert_eq!(row["followingKnown"], true);
                        assert_eq!(row["followingBusy"], false);
                    }
                }
            }
        });
    }
}
