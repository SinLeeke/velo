//! Prueba manual: qué voces de DJ manda Spotify y cuáles acepta client-tts.
//! Usa el login de audio del keyring. Máximo 25 peticiones TTS. Nunca imprime tokens, URLs
//! firmadas ni SSML. Las muestras de voz se mantienen en memoria.
//! `--profile` barre los IDs 1–200 y guarda muestras de los idiomas solicitados en el temporal.
use anyhow::{Result, anyhow};
use serde_json::Value;
use std::{collections::BTreeSet, io::Write, time::Duration};
use velo_player::{
    Engine, EngineConfig,
    dj::{
        DjError, Narration, decode_voice, fetch_voice, fetch_voice_mp3, parse_block,
        preferred_locale, tts_request,
    },
    extras::DJ_LIVI_URI,
};

const MAX_TTS_REQUESTS: usize = 25;
const PROFILE_RATE: usize = 44_100;
const PROFILE_PHRASE: &str = "Hola, ¿cómo estás? Hoy te traigo música para bailar.";
/// Tras las voces observadas se prueban estas, hasta completar el máximo.
const SWEEP: [u64; 22] = [
    1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 20, 25, 30, 35, 36, 40,
];

#[tokio::main]
async fn main() -> Result<()> {
    // Otro nombre de dispositivo: la sonda no pisa la Velo que el usuario tenga abierta.
    let engine = Engine::from_keyring(EngineConfig::velo("Velo sonda")).await?;
    let result = if std::env::args().any(|arg| arg == "--lexicon") {
        lexicon(&engine).await
    } else if std::env::args().any(|arg| arg == "--cases") {
        cases(&engine).await
    } else if std::env::args().any(|arg| arg == "--samples") {
        samples(&engine).await
    } else if std::env::args().any(|arg| arg == "--profile") {
        profile(&engine).await
    } else {
        probe(&engine).await
    };
    engine.shutdown().await;
    result
}

/// Nombres oficiales que Spotify ha publicado para sus DJ; solo se informa cuáles aparecen.
const PERSONAS: [&str; 17] = [
    "X", "Livi", "Maïa", "Maia", "Ben", "Alex", "Dani", "Nico", "Fabi", "Casey", "Tess", "Lane",
    "Sam", "Nell", "Declan", "Nisha", "Xavier",
];

/// Palabras del SSML (sin etiquetas) que son nombres de DJ. Nunca se imprime el SSML.
fn personas_in(ssml: &str) -> BTreeSet<&'static str> {
    let mut plain = String::new();
    let mut tag = false;
    for c in ssml.chars() {
        match c {
            '<' => tag = true,
            '>' => {
                tag = false;
                plain.push(' ');
            }
            _ if !tag => plain.push(c),
            _ => {}
        }
    }
    let words: BTreeSet<&str> = plain.split(|c: char| !c.is_alphabetic()).collect();
    PERSONAS.into_iter().filter(|n| words.contains(n)).collect()
}

/// Qué voz, proveedor y personaje manda la sesión del DJ según `Accept-Language`
/// (`VELO_LANGS`). Un contexto y una página por idioma; sin TTS ni reproducción.
async fn lexicon(engine: &Engine) -> Result<()> {
    let spclient = engine.session().spclient();
    let context = tokio::time::timeout(Duration::from_secs(15), spclient.get_context(DJ_LIVI_URI))
        .await
        .map_err(|_| anyhow!("timeout"))?
        .map_err(|_| anyhow!("no se pudo consultar el contexto DJ"))?;
    let url = context
        .metadata
        .get("lexicon_context_url")
        .ok_or_else(|| anyhow!("sin lexicon_context_url"))?;
    let plain = |v: &str| v.len() <= 80 && !v.contains("://") && !v.contains("<speak");
    for (key, value) in &context.metadata {
        if key != "lexicon_context_url" && plain(value) {
            println!("contexto {key} = {value}");
        }
    }
    let endpoint = url.trim_start_matches("hm:/").to_owned();
    let languages = std::env::var("VELO_LANGS")
        .unwrap_or_else(|_| "es-MX,es-CL,en-US,en-GB,fr-FR,de-DE,it-IT,pt-BR".into());
    println!("idioma del sistema: {}", preferred_locale());
    for language in languages.split(',').map(str::trim) {
        tokio::time::sleep(Duration::from_millis(500)).await;
        let mut headers = http::HeaderMap::new();
        headers.insert(http::header::ACCEPT_LANGUAGE, language.parse()?);
        let body = match spclient
            .request_as_json(&http::Method::GET, &endpoint, Some(headers), None)
            .await
        {
            Ok(body) => body,
            Err(e) => {
                println!("== {language}: la página falló ({:?})", e.kind);
                continue;
            }
        };
        let mut seen = BTreeSet::new();
        let mut names = BTreeSet::new();
        let mut shown = BTreeSet::new();
        let value: Value = serde_json::from_slice(&body)?;
        let root_meta = std::iter::once(&value["metadata"]).chain(
            value["pages"]
                .as_array()
                .into_iter()
                .flatten()
                .map(|p| &p["metadata"]),
        );
        for meta in root_meta.filter_map(Value::as_object) {
            for (key, v) in meta {
                if let Some(v) = v.as_str().filter(|v| plain(v)) {
                    shown.insert(format!("{key} = {v}"));
                }
            }
        }
        for meta in narration_meta(&body)? {
            let Some(map) = meta.as_object() else {
                continue;
            };
            for kind in ["intro", "outro"] {
                let get = |k: &str| {
                    map.get(&format!("narration.{kind}.{k}"))
                        .and_then(Value::as_str)
                        .unwrap_or("-")
                };
                let ssml = get("ssml");
                if ssml == "-" {
                    continue;
                }
                names.extend(personas_in(ssml));
                seen.insert(format!(
                    "voice={} provider={} lang={}",
                    get("voice"),
                    get("tts_provider"),
                    velo_player::dj::narration_locale(ssml).unwrap_or_else(|| "-".into())
                ));
                for field in ["title", "artist", "album_title"] {
                    let v = get(field);
                    if plain(v) {
                        shown.insert(format!("narration.{field} = {v}"));
                    }
                }
            }
        }
        println!("== {language}: {seen:?}");
        println!("   nombres dichos en la narración: {names:?}");
        for line in shown.iter().take(30) {
            println!("   {line}");
        }
    }
    Ok(())
}

/// Frase de muestra en el idioma pedido.
fn phrase_for(language: &str) -> &'static str {
    match language.split('-').next().unwrap_or_default() {
        "en" => "Hey, how are you? Today I am bringing you music to dance to, all night long.",
        "fr" => "Salut, comment ça va ? Ce soir je t'apporte de la musique pour danser.",
        "de" => "Hallo, wie geht's? Heute bringe ich dir Musik zum Tanzen, die ganze Nacht.",
        "it" => "Ciao, come stai? Oggi ti porto musica da ballare per tutta la notte.",
        "pt" => "Oi, tudo bem? Hoje eu trago música para você dançar a noite toda.",
        _ => "Hola, ¿cómo estás? Hoy te traigo música para bailar durante toda la noche.",
    }
}

fn write_wav(path: &std::path::Path, samples: &[f32], channels: u16) -> std::io::Result<()> {
    let data = (samples.len() * 2) as u32;
    let rate = PROFILE_RATE as u32;
    let mut out = Vec::with_capacity(44 + data as usize);
    out.extend_from_slice(b"RIFF");
    out.extend_from_slice(&(36 + data).to_le_bytes());
    out.extend_from_slice(b"WAVEfmt ");
    out.extend_from_slice(&16u32.to_le_bytes());
    out.extend_from_slice(&1u16.to_le_bytes());
    out.extend_from_slice(&channels.to_le_bytes());
    out.extend_from_slice(&rate.to_le_bytes());
    out.extend_from_slice(&(rate * u32::from(channels) * 2).to_le_bytes());
    out.extend_from_slice(&(channels * 2).to_le_bytes());
    out.extend_from_slice(&16u16.to_le_bytes());
    out.extend_from_slice(b"data");
    out.extend_from_slice(&data.to_le_bytes());
    for s in samples {
        out.extend_from_slice(&((s.clamp(-1.0, 1.0) * 32767.0) as i16).to_le_bytes());
    }
    std::fs::write(path, out)
}

/// `VELO_CASES="voz:proveedor:idioma,…"`: qué combinaciones acepta client-tts. Las aceptadas se
/// guardan como `{voz}.p{proveedor}-{idioma}.wav` en `VELO_VOICE_DIR`. Tope: `VELO_MAX`.
async fn cases(engine: &Engine) -> Result<()> {
    let dir = std::path::PathBuf::from(
        std::env::var("VELO_VOICE_DIR").map_err(|_| anyhow!("falta VELO_VOICE_DIR"))?,
    );
    std::fs::create_dir_all(&dir)?;
    let list = std::env::var("VELO_CASES").map_err(|_| anyhow!("falta VELO_CASES"))?;
    let max: usize = std::env::var("VELO_MAX")
        .ok()
        .and_then(|v| v.parse().ok())
        .unwrap_or(80);
    for case in list.split(',').map(str::trim).take(max) {
        let mut parts = case.split(':');
        let (Some(voice), Some(provider), Some(language)) =
            (parts.next(), parts.next(), parts.next())
        else {
            return Err(anyhow!("caso mal escrito: {case}"));
        };
        let narration = Narration {
            ssml: format!(
                "<speak xml:lang=\"{language}\">{}</speak>",
                phrase_for(language)
            ),
            voice: voice.parse()?,
            provider: provider.parse()?,
            sample_rate: PROFILE_RATE as u32,
            loudness_db: None,
            true_peak_db: None,
            image: None,
            title: String::new(),
            artist: String::new(),
            album: String::new(),
        };
        tokio::time::sleep(Duration::from_millis(500)).await;
        match fetch_voice_mp3(engine.session(), tts_request(&narration)).await {
            Ok(mp3) => {
                let clip = decode_voice(&mp3, 1.0)?;
                write_wav(
                    &dir.join(format!("{voice}.p{provider}-{language}.wav")),
                    clip.samples(),
                    clip.channels() as u16,
                )?;
                println!("OK {case}: {} ms", clip.duration_ms());
            }
            Err(error) => println!("NO {case}: {error}"),
        }
    }
    Ok(())
}

/// Guarda el MP3 de cada voz × idioma en `VELO_VOICE_DIR`: `VELO_VOICES="1,33"`, `VELO_LANGS="es-MX,en-US"`.
async fn samples(engine: &Engine) -> Result<()> {
    let list = |key: &str, default: &str| -> Vec<String> {
        std::env::var(key)
            .unwrap_or_else(|_| default.into())
            .split(',')
            .map(|v| v.trim().to_owned())
            .collect()
    };
    let dir = std::path::PathBuf::from(
        std::env::var("VELO_VOICE_DIR").map_err(|_| anyhow!("falta VELO_VOICE_DIR"))?,
    );
    std::fs::create_dir_all(&dir)?;
    for voice in list("VELO_VOICES", "1,33,35,40") {
        for language in list("VELO_LANGS", "es-MX,en-US") {
            let phrase = if language.starts_with("en") {
                "Hey, how are you? Today I am bringing you music to dance to, all night long."
            } else {
                "Hola, ¿cómo estás? Hoy te traigo música para bailar durante toda la noche."
            };
            let narration = Narration {
                ssml: format!("<speak xml:lang=\"{language}\">{phrase}</speak>"),
                voice: voice.parse()?,
                provider: 6,
                sample_rate: PROFILE_RATE as u32,
                loudness_db: None,
                true_peak_db: None,
                image: None,
                title: String::new(),
                artist: String::new(),
                album: String::new(),
            };
            tokio::time::sleep(Duration::from_millis(500)).await;
            match fetch_voice_mp3(engine.session(), tts_request(&narration)).await {
                Ok(mp3) => {
                    std::fs::write(dir.join(format!("{voice}.{language}.mp3")), &mp3)?;
                    println!("VOICE{voice} {language}: {} bytes", mp3.len());
                }
                Err(error) => println!("VOICE{voice} {language}: {error}"),
            }
        }
    }
    Ok(())
}

async fn profile(engine: &Engine) -> Result<()> {
    let locale = preferred_locale();
    let comparison = if locale.starts_with("en") {
        "es-MX"
    } else {
        "en-US"
    };
    let dir = std::env::temp_dir().join("velo-voces");
    std::fs::create_dir_all(&dir)?;
    let mut report = std::fs::File::create(dir.join("voces.md"))?;
    writeln!(
        report,
        "# Voces de Spotify\n\nSolicitud principal: {locale}. Comparación: {comparison}.\n\n\
         Una diferencia de audio puede deberse a la pronunciación. El género y la identidad requieren escuchar las muestras.\n\n\
         | ID | Idioma solicitado | F0 | Género estimado | Nombre | Comparación |\n\
         | --- | --- | --- | --- | --- | --- |"
    )?;
    let mut pcm = engine.take_pcm().ok_or_else(|| anyhow!("sin salida PCM"))?;
    engine.set_pcm_enabled(true);
    let mut accepted = 0;
    for voice in 1..=200 {
        let mut narration = Narration {
            ssml: format!("<speak xml:lang=\"{locale}\">{PROFILE_PHRASE}</speak>"),
            voice,
            provider: 6,
            sample_rate: PROFILE_RATE as u32,
            loudness_db: None,
            true_peak_db: None,
            image: None,
            title: String::new(),
            artist: String::new(),
            album: String::new(),
        };
        tokio::time::sleep(Duration::from_millis(500)).await;
        let mp3 = match fetch_voice_mp3(engine.session(), tts_request(&narration)).await {
            Ok(mp3) => mp3,
            Err(DjError::Tts(status @ (400 | 404 | 422))) => {
                println!("VOICE{voice}: TTS {status}");
                continue;
            }
            Err(error) => return Err(anyhow!("VOICE{voice}: {error}")),
        };
        let clip = decode_voice(&mp3, 1.0)?;
        accepted += 1;
        std::fs::write(dir.join(format!("{voice}.mp3")), &mp3)?;
        let frames = clip.frames();
        let duration_ms = clip.duration_ms();
        while pcm.try_recv().is_ok() {}
        println!("VOICE{voice}: escuchando muestra de {duration_ms} ms");
        engine.dj_announce(clip);
        let mut samples = Vec::with_capacity(frames);
        let _ = tokio::time::timeout(Duration::from_millis(duration_ms + 1_000), async {
            while samples.len() < frames {
                let Some(packet) = pcm.recv().await else {
                    break;
                };
                samples.extend(packet.samples.chunks_exact(2).map(|f| (f[0] + f[1]) * 0.5));
            }
        })
        .await;
        samples.truncate(frames);
        let f0 =
            median_f0(&samples).map_or_else(|| "Sin estimación".into(), |hz| format!("{hz:.0} Hz"));
        narration.ssml = format!("<speak xml:lang=\"{comparison}\">{PROFILE_PHRASE}</speak>");
        tokio::time::sleep(Duration::from_millis(500)).await;
        let comparison_result =
            match fetch_voice_mp3(engine.session(), tts_request(&narration)).await {
                Ok(other) => {
                    let same = decode_voice(&other, 1.0)? == decode_voice(&mp3, 1.0)?;
                    std::fs::write(dir.join(format!("{voice}.{comparison}.mp3")), &other)?;
                    if same {
                        "PCM idéntico".into()
                    } else {
                        "PCM distinto, revisar audio".into()
                    }
                }
                Err(DjError::Tts(status @ (400 | 404 | 422))) => format!("TTS {status}"),
                Err(error) => return Err(anyhow!("VOICE{voice} ({comparison}): {error}")),
            };
        let name = if voice == 1 && locale.starts_with("es") {
            "Livi".into()
        } else {
            format!("Voz {voice}")
        };
        writeln!(
            report,
            "| {voice} | {locale} | {f0} | Pendiente | {name} | {comparison_result} |"
        )?;
    }
    writeln!(
        report,
        "\nBarrido completo: 1–200 · {accepted} voces aceptadas."
    )?;
    anyhow::ensure!(accepted > 0, "ninguna voz aceptada para {locale}");
    Ok(())
}

fn median_f0(samples: &[f64]) -> Option<f64> {
    // Ventanas de 40 ms y desfases de 2–15 ms, suficientes para los tonos de habla.
    let rate = PROFILE_RATE / 4;
    let mono: Vec<_> = samples
        .chunks_exact(4)
        .map(|s| s.iter().sum::<f64>() / 4.0)
        .collect();
    let mut pitches = Vec::new();
    for window in mono.windows(rate / 25).step_by(rate / 50) {
        let mean = window.iter().sum::<f64>() / window.len() as f64;
        let centered: Vec<_> = window.iter().map(|sample| sample - mean).collect();
        let energy: f64 = centered.iter().map(|sample| sample * sample).sum();
        if energy / (centered.len() as f64) < 1e-5 {
            continue;
        }
        let correlations: Vec<_> = (rate / 500..=rate / 65)
            .map(|lag| {
                let (dot, left, right) = centered
                    .iter()
                    .zip(&centered[lag..])
                    .fold((0.0, 0.0, 0.0), |(dot, left, right), (a, b)| {
                        (dot + a * b, left + a * a, right + b * b)
                    });
                dot / (left * right).sqrt().max(f64::EPSILON)
            })
            .collect();
        let threshold = (correlations.iter().copied().fold(0.0, f64::max) * 0.9).max(0.6);
        if let Some(peak) = correlations
            .windows(3)
            .position(|c| c[1] >= threshold && c[1] > c[0] && c[1] >= c[2])
        {
            pitches.push(rate as f64 / (rate / 500 + peak + 1) as f64);
        }
    }
    pitches.sort_by(f64::total_cmp);
    pitches.get(pitches.len() / 2).copied()
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn median_f0_finds_the_fundamental_and_ignores_silence() {
        assert_eq!(median_f0(&[0.0; PROFILE_RATE / 10]), None);
        for hz in [110.0, 220.0] {
            let samples: Vec<_> = (0..PROFILE_RATE / 5)
                .map(|i| (std::f64::consts::TAU * hz * i as f64 / PROFILE_RATE as f64).sin())
                .collect();
            assert!((median_f0(&samples).unwrap() - hz).abs() < 3.0);
        }
    }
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
        .map_err(|_| anyhow!("timeout"))?
        .map_err(|_| anyhow!("no se pudo consultar el contexto DJ"))?;
    let url = context
        .metadata
        .get("lexicon_context_url")
        .ok_or_else(|| anyhow!("sin lexicon_context_url"))?;

    println!(
        "claves del contexto: {:?}",
        context.metadata.keys().collect::<Vec<_>>()
    );

    if std::env::args().any(|a| a == "--variants") {
        // ¿Qué parámetro de la sesión cambia el set? (solo contexto; sin TTS)
        let body = spclient
            .get_next_page(url)
            .await
            .map_err(|_| anyhow!("no se pudo consultar la página DJ"))?;
        let base = parse_block(&body)?;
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
                Err(_) => println!("variante {name}: no se pudo consultar la página DJ"),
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
        let body = spclient
            .get_next_page(&page)
            .await
            .map_err(|_| anyhow!("no se pudo consultar la página DJ"))?;
        let first_block = parse_block(&body)?;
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
        for track in first_block.tracks {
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
