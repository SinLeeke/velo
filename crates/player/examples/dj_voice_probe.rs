//! Prueba manual: qué voces de DJ manda Spotify y cuáles acepta client-tts.
//! Usa el login de audio del keyring. Máximo 25 peticiones TTS. Nunca imprime tokens, URLs
//! firmadas ni SSML; solo valores de `voice`, claves `narration.*` y duraciones.
use anyhow::{Result, anyhow};
use serde_json::Value;
use std::{collections::BTreeSet, time::Duration};
use velo_player::{
    Engine, EngineConfig,
    dj::{DjError, fetch_voice, parse_block},
    extras::DJ_LIVI_URI,
};

const MAX_TTS_REQUESTS: usize = 40;
/// Tras las voces observadas se prueban estas, hasta completar el máximo.
const SWEEP: [u64; 22] = [
    1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 20, 25, 30, 35, 36, 40,
];

#[tokio::main]
async fn main() -> Result<()> {
    let engine = Engine::from_keyring(EngineConfig::velo("Velo")).await?;
    let result = probe(&engine).await;
    engine.shutdown().await;
    result
}

fn narration_meta(body: &[u8]) -> Result<Vec<Value>> {
    let value: Value = serde_json::from_slice(body)?;
    Ok(value["pages"]
        .as_array()
        .into_iter()
        .flatten()
        .flat_map(|p| p["tracks"].as_array().cloned().unwrap_or_default())
        .map(|t| t["metadata"].clone())
        .collect())
}

async fn probe(engine: &Engine) -> Result<()> {
    let spclient = engine.session().spclient();
    let context = tokio::time::timeout(Duration::from_secs(15), spclient.get_context(DJ_LIVI_URI))
        .await
        .map_err(|_| anyhow!("timeout"))??;
    let url = context
        .metadata
        .get("lexicon_context_url")
        .ok_or_else(|| anyhow!("sin lexicon_context_url"))?;

    // Forma de la URL (sin valores): qué parámetros acepta la sesión.
    let shape = |u: &str| {
        let (path, query) = u.split_once('?').unwrap_or((u, ""));
        let path: Vec<_> = path
            .split('/')
            .map(|s| if s.len() > 20 { "<id>" } else { s })
            .collect();
        let keys: Vec<_> = query
            .split('&')
            .filter_map(|kv| kv.split('=').next())
            .collect();
        format!("{} ? {keys:?}", path.join("/"))
    };
    println!("lexicon_context_url: {}", shape(url));
    println!(
        "claves del contexto: {:?}",
        context.metadata.keys().collect::<Vec<_>>()
    );

    if std::env::args().any(|a| a == "--variants") {
        // ¿Qué parámetro de la sesión cambia el set? (solo contexto; sin TTS)
        let base = parse_block(&spclient.get_next_page(url).await?)?;
        let next = base.next_page_url.clone().unwrap_or_default();
        let query = next.split_once('?').map_or("", |(_, q)| q);
        for kv in query.split('&') {
            let (k, v) = kv.split_once('=').unwrap_or((kv, ""));
            let class = |c: char| {
                if c.is_ascii_digit() {
                    'd'
                } else if c.is_ascii_hexdigit() {
                    'h'
                } else {
                    '?'
                }
            };
            println!(
                "next.{k}: len {} forma {}",
                v.len(),
                v.chars().map(class).collect::<String>()
            );
        }
        let first = |b: &velo_player::dj::DjBlock| b.tracks.first().map(|t| t.uri.clone());
        println!("base primera: {:?}", first(&base));
        let sep = if url.contains('?') { '&' } else { '?' };
        let request_id: String = (0..32u64)
            .map(|i| {
                char::from_digit((i * 7 + std::process::id() as u64 % 13) as u32 % 16, 16).unwrap()
            })
            .collect();
        for (name, extra) in [
            ("requestId", format!("requestId={request_id}")),
            (
                "previousSegmentId",
                format!("previousSegmentId={request_id}"),
            ),
            (
                "ambos",
                format!("requestId={request_id}&previousSegmentId={request_id}"),
            ),
        ] {
            let page = format!("{url}{sep}{extra}");
            match spclient.get_next_page(&page).await {
                Ok(body) => match parse_block(&body) {
                    Ok(b) => println!(
                        "variante {name}: primera {:?} igual_base={}",
                        first(&b),
                        first(&b) == first(&base)
                    ),
                    Err(e) => println!("variante {name}: {e}"),
                },
                Err(e) => println!("variante {name}: error {e}"),
            }
        }
        return Ok(());
    }
    // (a) Tres sesiones con marca: ¿cambia el set? ¿qué voces y claves narration.* llegan?
    let mut voices = BTreeSet::new();
    let mut keys = BTreeSet::new();
    let mut shortest: Option<(usize, velo_player::dj::Narration)> = None;
    for round in 0..3 {
        let sep = if url.contains('?') { '&' } else { '?' };
        let page = format!("{url}{sep}nonce=probe{round}x{}", std::process::id());
        let body = spclient.get_next_page(&page).await?;
        let first_block = parse_block(&body)?;
        if let Some(next) = &first_block.next_page_url {
            println!("next_page_url: {}", shape(next));
        }
        let firsts: Vec<String> = first_block
            .tracks
            .iter()
            .take(3)
            .map(|t| t.uri.clone())
            .collect();
        println!("sesion {round}: primeras pistas {firsts:?}");
        for meta in narration_meta(&body)? {
            let Some(map) = meta.as_object() else {
                continue;
            };
            for (key, value) in map {
                if key.starts_with("narration.") {
                    keys.insert(key.clone());
                    if key.ends_with(".voice") || key.ends_with(".tts_provider") {
                        voices.insert(format!("{key}={}", value.as_str().unwrap_or("?")));
                    }
                }
            }
        }
        for track in parse_block(&body)?.tracks {
            for n in [track.intro, track.outro].into_iter().flatten() {
                if shortest.as_ref().is_none_or(|(len, _)| n.ssml.len() < *len) {
                    shortest = Some((n.ssml.len(), n));
                }
            }
        }
    }
    println!("claves narration.*: {keys:?}");
    println!("voice/proveedor observados: {voices:?}");

    if std::env::args().any(|a| a == "--sessions-only") {
        return Ok(());
    }
    // (b) El mismo SSML corto con distintas voces.
    let (len, base) = shortest.ok_or_else(|| anyhow!("sin narraciones"))?;
    println!("SSML de prueba: {len} bytes; voz original {}", base.voice);
    let mut candidates = vec![base.voice];
    // VELO_VOICE_SWEEP="17,18,19" reemplaza el barrido por defecto (sigue el tope de peticiones).
    match std::env::var("VELO_VOICE_SWEEP") {
        Ok(list) => candidates.extend(list.split(',').filter_map(|v| v.trim().parse::<u64>().ok())),
        Err(_) => candidates.extend(SWEEP),
    }
    let mut seen = BTreeSet::new();
    candidates.retain(|v| seen.insert(*v));
    candidates.truncate(MAX_TTS_REQUESTS);
    for voice in candidates {
        let mut n = base.clone();
        n.voice = voice;
        match fetch_voice(engine.session(), &n).await {
            Ok(clip) => println!("VOICE{voice}: 303/ok · {} ms", clip.duration_ms()),
            Err(DjError::Tts(status)) => println!("VOICE{voice}: TTS {status}"),
            Err(error) => println!("VOICE{voice}: {error}"),
        }
        tokio::time::sleep(Duration::from_millis(500)).await;
    }
    Ok(())
}
