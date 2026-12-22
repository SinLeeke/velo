//! Metadatos musicales para Mixear. Las extensiones son independientes de la reproducción.
use std::{
    collections::{HashMap, HashSet, VecDeque},
    sync::{Arc, Mutex},
    time::{Duration, Instant},
};

use librespot_core::Session;
use librespot_protocol::extended_metadata::{
    BatchedEntityRequest, BatchedExtensionResponse, EntityRequest, ExtensionQuery,
};
use protobuf::{CodedInputStream, EnumOrUnknown, rt::WireType};
use serde_json::json;

use crate::parse_track_uri;

// El enum de librespot 0.8 es anterior a estas extensiones. El envoltorio del proto
// conserva sus números mediante EnumOrUnknown (ver el registro de scout-R1).
const BEATS: i32 = 217;
const AUDIO_ATTRIBUTES_V2: i32 = 222;
const THREEBAND_WAVEFORMS: i32 = 237;
pub const ANALYSIS_BATCH_SIZE: usize = 25;
const CACHE_CAPACITY: usize = 500;
pub(crate) const WAVEFORM_POINTS: usize = 256;
const MAX_PAYLOAD_BYTES: usize = 1024 * 1024;
const MAX_BEATS: usize = 32_768;

#[derive(Debug, Default, PartialEq)]
pub struct TrackAnalysis {
    pub bpm: u32,
    pub camelot_key: &'static str,
    pub beats_ms: Vec<u32>,
    pub waveform: Waveform,
}

#[derive(Debug, Default, PartialEq)]
pub struct Waveform {
    pub low: Vec<f32>,
    pub mid: Vec<f32>,
    pub high: Vec<f32>,
}

impl TrackAnalysis {
    /// Spotify no dio nada de esta canción (o todavía no se pidió).
    pub fn is_empty(&self) -> bool {
        *self == Self::default()
    }

    /// Energía 0–1 (calma → intensa): densidad de la onda, brillo de los agudos y tempo. La onda
    /// va normalizada al pico de cada canción, así que mide lo sostenida que suena, no su volumen.
    pub fn energy(&self) -> Option<f32> {
        let mean = |band: &[f32]| band.iter().sum::<f32>() / band.len().max(1) as f32;
        let bands = [&self.waveform.low, &self.waveform.mid, &self.waveform.high];
        let level = bands.map(|band| mean(band)).into_iter().fold(0.0, f32::max);
        if level <= 0.0 {
            return None;
        }
        let density = ((level - 0.15) / 0.6).clamp(0.0, 1.0);
        let bright = (mean(&self.waveform.high) / 0.4).clamp(0.0, 1.0);
        let sound = (0.5 * density + 0.2 * bright) / 0.7;
        if self.bpm == 0 {
            return Some(sound);
        }
        let pace = ((self.bpm as f32 - 70.0) / 80.0).clamp(0.0, 1.0);
        Some(0.7 * sound + 0.3 * pace)
    }

    /// Tempo alrededor de `ms` medido en los beats (el BPM de Spotify llega redondeado); si no
    /// cuadran con él, manda el BPM. 0 = desconocido.
    pub fn tempo_at(&self, ms: u32) -> f32 {
        const SPAN: usize = 16;
        let bpm = self.bpm as f32;
        let from = self
            .beats_ms
            .partition_point(|&beat| beat < ms)
            .min(self.beats_ms.len().saturating_sub(SPAN + 1));
        let Some(&to) = self.beats_ms.get(from + SPAN) else {
            return bpm;
        };
        let measured = 60_000.0 * SPAN as f32 / (to - self.beats_ms[from]) as f32;
        if (measured / bpm - 1.0).abs() < 0.04 {
            measured
        } else {
            bpm
        }
    }

    pub fn to_json(&self) -> String {
        json!({
            "bpm": self.bpm,
            "camelotKey": self.camelot_key,
            "beatsMs": self.beats_ms,
            "waveform": {
                "low": self.waveform.low, "mid": self.waveform.mid, "high": self.waveform.high,
            },
        })
        .to_string()
    }
}

struct Cached {
    uri: String,
    value: Arc<TrackAnalysis>,
    expires_at: Option<Instant>,
}

/// Compartido por las columnas de playlist y el editor. El bloqueo síncrono
/// protege el LRU y se suelta antes de consultar Spotify.
#[derive(Default)]
pub struct AnalysisCache {
    entries: Mutex<VecDeque<Cached>>,
    request: tokio::sync::Mutex<()>,
}

impl AnalysisCache {
    pub fn cached(&self, uri: &str) -> Option<Arc<TrackAnalysis>> {
        let mut entries = self.entries.lock().unwrap_or_else(|e| e.into_inner());
        let index = entries.iter().position(|entry| entry.uri == uri)?;
        let entry = entries.remove(index)?;
        if entry
            .expires_at
            .is_some_and(|expires| expires <= Instant::now())
        {
            return None;
        }
        let value = entry.value.clone();
        entries.push_back(entry);
        Some(value)
    }

    /// Guarda un análisis; `expires_at` marca los fallos que se pueden volver a pedir.
    pub fn remember(&self, uri: String, value: Arc<TrackAnalysis>, expires_at: Option<Instant>) {
        let mut entries = self.entries.lock().unwrap_or_else(|e| e.into_inner());
        if entries.len() == CACHE_CAPACITY {
            entries.pop_front();
        }
        entries.push_back(Cached {
            uri,
            value,
            expires_at,
        });
    }

    pub async fn fetch(
        &self,
        session: &Session,
        uris: &[String],
    ) -> HashMap<String, Arc<TrackAnalysis>> {
        let mut seen = HashSet::new();
        let uris: Vec<_> = uris
            .iter()
            .filter(|uri| seen.insert(uri.as_str()) && parse_track_uri(uri).is_ok())
            .cloned()
            .collect();
        let mut results = HashMap::new();
        for batch in uris.chunks(ANALYSIS_BATCH_SIZE) {
            let _request = self.request.lock().await;
            let mut missing = Vec::new();
            for uri in batch {
                if let Some(value) = self.cached(uri) {
                    results.insert(uri.clone(), value);
                } else {
                    missing.push(uri.clone());
                }
            }
            if missing.is_empty() {
                continue;
            }
            let response = tokio::time::timeout(
                Duration::from_secs(15),
                session
                    .spclient()
                    .get_extended_metadata(analysis_request(&missing)),
            )
            .await;
            let (mut parsed, expires_at) = match response {
                Ok(Ok(response)) => (parse_response(&response, &missing), None),
                _ => (
                    HashMap::new(),
                    Some(Instant::now() + Duration::from_secs(15)),
                ),
            };
            tracing::debug!(
                asked = missing.len(),
                known = parsed.values().filter(|a| !a.is_empty()).count(),
                answered = expires_at.is_none(),
                "analysis: fetched"
            );
            for uri in missing {
                let value = Arc::new(parsed.remove(&uri).unwrap_or_default());
                results.insert(uri.clone(), value.clone());
                self.remember(uri, value, expires_at);
            }
        }
        results
    }
}

fn analysis_request(uris: &[String]) -> BatchedEntityRequest {
    BatchedEntityRequest {
        entity_request: uris
            .iter()
            .map(|uri| EntityRequest {
                entity_uri: uri.clone(),
                query: [AUDIO_ATTRIBUTES_V2, BEATS, THREEBAND_WAVEFORMS]
                    .into_iter()
                    .map(|kind| ExtensionQuery {
                        extension_kind: EnumOrUnknown::from_i32(kind),
                        ..Default::default()
                    })
                    .collect(),
                ..Default::default()
            })
            .collect(),
        ..Default::default()
    }
}

fn parse_response(
    response: &BatchedExtensionResponse,
    requested: &[String],
) -> HashMap<String, TrackAnalysis> {
    let mut output: HashMap<_, _> = requested
        .iter()
        .map(|uri| (uri.clone(), TrackAnalysis::default()))
        .collect();
    for group in &response.extended_metadata {
        let kind = group.extension_kind.value();
        if group
            .header
            .as_ref()
            .is_some_and(|h| !matches!(h.provider_error_status, 0 | 200))
        {
            continue;
        }
        for entity in &group.extension_data {
            let (Some(analysis), Some(data)) = (
                output.get_mut(&entity.entity_uri),
                entity.extension_data.as_ref(),
            ) else {
                continue;
            };
            if entity
                .header
                .as_ref()
                .is_some_and(|h| !matches!(h.status_code, 0 | 200))
                || data.value.len() > MAX_PAYLOAD_BYTES
            {
                continue;
            }
            let name = data.type_url.rsplit(['/', '.']).next().unwrap_or_default();
            let has_type = |names: &[&str]| {
                data.type_url.is_empty()
                    || names
                        .iter()
                        .any(|expected| name.eq_ignore_ascii_case(expected))
            };
            match kind {
                AUDIO_ATTRIBUTES_V2 if has_type(&["AudioAttributesV2", "AudioAttributes"]) => {
                    if let Some((bpm, key)) = attributes(&data.value) {
                        analysis.bpm = bpm;
                        analysis.camelot_key = key;
                    }
                }
                BEATS if has_type(&["Beats"]) => {
                    if let Some(times) = beats(&data.value) {
                        analysis.beats_ms = times;
                    }
                }
                THREEBAND_WAVEFORMS if has_type(&["ThreeBandWaveform", "ThreeBandWaveforms"]) => {
                    if let Some(waveform) = waveform(&data.value) {
                        analysis.waveform = waveform;
                    }
                }
                _ => {}
            }
        }
    }
    output
}

fn read_fields(
    bytes: &[u8],
    mut field: impl FnMut(u32, WireType, &mut CodedInputStream<'_>) -> protobuf::Result<()>,
) -> Option<()> {
    let mut input = CodedInputStream::from_bytes(bytes);
    while let Some(tag) = input.read_raw_tag_or_eof().ok()? {
        field(tag >> 3, WireType::new(tag & 7)?, &mut input).ok()?;
    }
    Some(())
}

fn attributes(bytes: &[u8]) -> Option<(u32, &'static str)> {
    use WireType::*;
    let (mut bpm, mut key, mut mode, mut label) = (0.0, None, None, "");
    read_fields(bytes, |field, wire, input| {
        match (field, wire) {
            (1, Fixed32) => bpm = f64::from(input.read_float()?),
            (1, Fixed64) => bpm = input.read_double()?,
            (1, Varint) => bpm = f64::from(input.read_uint32()?),
            (2, LengthDelimited) => {
                let data = input.read_bytes()?;
                label = key_label(&data);
            }
            (2, Varint) => key = Some(input.read_int32()?),
            (3, Varint) => mode = Some(input.read_int32()?),
            _ => input.skip_field(wire)?,
        }
        Ok(())
    })?;
    let bpm = if (1.0..=1000.0).contains(&bpm) {
        bpm.round() as u32
    } else {
        0
    };
    if label.is_empty() {
        label = key.zip(mode).map_or("", |(key, mode)| camelot(key, mode));
    }
    Some((bpm, label))
}

const MINOR: [&str; 12] = [
    "5A", "12A", "7A", "2A", "9A", "4A", "11A", "6A", "1A", "8A", "3A", "10A",
];
const MAJOR: [&str; 12] = [
    "8B", "3B", "10B", "5B", "12B", "7B", "2B", "9B", "4B", "11B", "6B", "1B",
];

fn camelot(key: i32, mode: i32) -> &'static str {
    let keys = match mode {
        0 => &MINOR,
        1 => &MAJOR,
        _ => return "",
    };
    keys.get(key as usize).copied().unwrap_or_default()
}

fn key_label(bytes: &[u8]) -> &'static str {
    let known_label = |value: &[u8]| {
        MINOR
            .into_iter()
            .chain(MAJOR)
            .find(|label| label.as_bytes() == value)
    };
    if let Some(label) = known_label(bytes) {
        return label;
    }
    let (mut key, mut mode, mut label) = (None, None, None);
    let decoded = read_fields(bytes, |field, wire, input| {
        match (field, wire) {
            (1, WireType::Varint) => key = Some(input.read_int32()?),
            (2, WireType::Varint) => mode = Some(input.read_int32()?),
            (_, WireType::LengthDelimited) => label = label.or(known_label(&input.read_bytes()?)),
            _ => input.skip_field(wire)?,
        }
        Ok(())
    });
    if decoded.is_none() {
        return "";
    }
    label
        .or_else(|| key.zip(mode).map(|(key, mode)| camelot(key, mode)))
        .unwrap_or_default()
}

fn beats(bytes: &[u8]) -> Option<Vec<u32>> {
    use WireType::*;
    let mut times = Vec::new();
    read_fields(bytes, |field, wire, input| {
        if (field, wire) != (2, LengthDelimited) || times.len() == MAX_BEATS {
            return input.skip_field(wire);
        }
        let mut time = None;
        let valid = read_fields(&input.read_bytes()?, |field, wire, beat| {
            match (field, wire) {
                (1, Fixed64) => time = Some(beat.read_double()?),
                (1, Fixed32) => time = Some(f64::from(beat.read_float()?)),
                _ => beat.skip_field(wire)?,
            }
            Ok(())
        });
        if valid.is_some() {
            // Proto3 omite el valor por defecto del beat que cae en t=0.
            let ms = (time.unwrap_or_default() * 1000.0).round();
            if (0.0..=f64::from(u32::MAX)).contains(&ms) {
                times.push(ms as u32);
            }
        }
        Ok(())
    })?;
    times.sort_unstable();
    times.dedup();
    Some(times)
}

fn waveform(bytes: &[u8]) -> Option<Waveform> {
    use WireType::*;
    let mut bands = [Vec::new(), Vec::new(), Vec::new()];
    read_fields(bytes, |field, wire, input| {
        match (field, wire) {
            (3..=5, LengthDelimited) => {
                input.read_repeated_packed_int32_into(&mut bands[(field - 3) as usize])?
            }
            (3..=5, Varint) => bands[(field - 3) as usize].push(input.read_int32()?),
            _ => input.skip_field(wire)?,
        }
        Ok(())
    })?;
    let peak = bands.iter().flatten().copied().max().unwrap_or(0).max(1) as f32;
    let reduce = |band: Vec<i32>| {
        let len = band.len();
        let count = len.min(WAVEFORM_POINTS);
        (0..count)
            .map(|i| {
                let window = &band[i * len / count..(i + 1) * len / count];
                window.iter().copied().max().unwrap_or(0).max(0) as f32 / peak
            })
            .collect()
    };
    let [low, mid, high] = bands.map(reduce);
    Some(Waveform { low, mid, high })
}

#[cfg(test)]
mod tests {
    use super::*;
    use librespot_protocol::{
        entity_extension_data::{EntityExtensionData, EntityExtensionDataHeader},
        extended_metadata::EntityExtensionDataArray,
    };
    use protobuf::{Message, MessageField, well_known_types::any::Any};

    const A: &str = "spotify:track:4uLU6hMCjMI75M1A2tKUQC";
    const B: &str = "spotify:track:0eGsygTp906u18L0Oimnem";

    #[test]
    fn serializes_three_extension_queries_per_entity() {
        let request = analysis_request(&[A.into(), B.into()]);
        let parsed =
            BatchedEntityRequest::parse_from_bytes(&request.write_to_bytes().unwrap()).unwrap();
        let entities: Vec<_> = parsed
            .entity_request
            .iter()
            .map(|e| {
                (
                    e.entity_uri.as_str(),
                    e.query
                        .iter()
                        .map(|q| q.extension_kind.value())
                        .collect::<Vec<_>>(),
                )
            })
            .collect();
        assert_eq!(
            entities,
            [(A, vec![222, 217, 237]), (B, vec![222, 217, 237])]
        );
    }

    fn fixture(
        kind: i32,
        uri: &str,
        name: &str,
        bytes: &[u8],
        status: i32,
    ) -> EntityExtensionDataArray {
        EntityExtensionDataArray {
            extension_kind: EnumOrUnknown::from_i32(kind),
            extension_data: vec![EntityExtensionData {
                entity_uri: uri.into(),
                header: MessageField::some(EntityExtensionDataHeader {
                    status_code: status,
                    ..Default::default()
                }),
                extension_data: MessageField::some(Any {
                    type_url: format!("type.googleapis.com/spotify.music.{name}"),
                    value: bytes.into(),
                    ..Default::default()
                }),
                ..Default::default()
            }],
            ..Default::default()
        }
    }

    #[test]
    fn decodes_partial_metadata_for_the_right_track() {
        let response = BatchedExtensionResponse {
            extended_metadata: vec![
                // BPM float(115), key message with a Camelot string.
                fixture(
                    222,
                    A,
                    "AudioAttributesV2",
                    &[13, 0, 0, 230, 66, 18, 4, 26, 2, b'7', b'B'],
                    200,
                ),
                // Beat 0 and beat double(0.5), in seconds.
                fixture(
                    217,
                    A,
                    "Beats",
                    &[8, 4, 18, 0, 18, 9, 9, 0, 0, 0, 0, 0, 0, 224, 63],
                    200,
                ),
                fixture(
                    237,
                    A,
                    "ThreeBandWaveform",
                    &[26, 2, 0, 100, 34, 1, 50, 40, 25],
                    200,
                ),
                fixture(222, B, "AudioAttributesV2", &[13, 0, 0, 230, 66], 404),
                fixture(217, B, "Beats", &[18, 9, 9], 200),
                fixture(237, B, "OtherMessage", &[26, 2, 0, 100], 200),
            ],
            ..Default::default()
        };
        let decoded = parse_response(&response, &[A.into(), B.into()]);
        assert_eq!(
            serde_json::from_str::<serde_json::Value>(&decoded[A].to_json()).unwrap(),
            json!({"bpm": 115, "camelotKey": "7B", "beatsMs": [0, 500],
                "waveform": {"low": [0.0, 1.0], "mid": [0.5], "high": [0.25]}})
        );
        assert_eq!(decoded[B], TrackAnalysis::default());
    }

    #[test]
    fn energy_goes_from_calm_to_intense_and_needs_the_waveform() {
        let song = |bpm, level: f32| TrackAnalysis {
            bpm,
            waveform: Waveform {
                low: vec![level; 8],
                mid: vec![level * 0.8; 8],
                high: vec![level * 0.5; 8],
            },
            ..Default::default()
        };
        let (calm, mid, loud) = (song(72, 0.2), song(105, 0.5), song(150, 0.9));
        let energy = |t: &TrackAnalysis| t.energy().unwrap();
        assert!(energy(&calm) < 0.25 && energy(&loud) > 0.85);
        assert!(energy(&calm) < energy(&mid) && energy(&mid) < energy(&loud));
        assert!((0.0..=1.0).contains(&energy(&song(0, 1.0))));
        assert_eq!(song(120, 0.0).energy(), None);
        assert_eq!(TrackAnalysis::default().energy(), None);
    }

    #[test]
    fn local_tempo_comes_from_the_beats_unless_they_disagree() {
        let mut song = TrackAnalysis {
            bpm: 121,
            beats_ms: (0..64).map(|i| i * 497).collect(),
            ..Default::default()
        };
        assert!((song.tempo_at(5_000) - 60_000.0 / 497.0).abs() < 0.01);
        assert!((song.tempo_at(u32::MAX) - 60_000.0 / 497.0).abs() < 0.01);
        song.bpm = 100;
        assert_eq!(song.tempo_at(0), 100.0);
        song.beats_ms.truncate(3);
        assert_eq!(song.tempo_at(0), 100.0);
    }

    #[test]
    fn converts_pitch_class_and_mode_to_camelot() {
        for (key, mode, wanted) in [
            (0, 1, "8B"),
            (1, 0, "12A"),
            (9, 0, "8A"),
            (11, 1, "1B"),
            (-1, 0, ""),
            (0, 2, ""),
        ] {
            assert_eq!(camelot(key, mode), wanted);
        }
        assert_eq!(attributes(&[8, 120, 16, 9, 24, 0]), Some((120, "8A")));
    }

    #[test]
    fn reduces_waveform_to_256_buckets_using_peaks() {
        let mut bytes = vec![24, 1].repeat(512);
        bytes[511] = 16;
        let waveform = waveform(&bytes).unwrap();
        assert_eq!(waveform.low.len(), 256);
        assert_eq!(waveform.low[126], 0.0625);
        assert_eq!(waveform.low[255], 0.0625);
        assert_eq!(waveform.low[127], 1.0);
        assert!(waveform.mid.is_empty());
    }
}
