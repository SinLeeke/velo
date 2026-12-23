use std::collections::HashSet;
use std::hash::{BuildHasher, RandomState};
use std::time::Duration;

use librespot_core::Session;
use librespot_metadata::{Metadata, Track};

pub fn playlist_seeds(mut uris: Vec<String>, most_played: &[String]) -> Vec<String> {
    let mut available = HashSet::new();
    uris.retain(|uri| crate::parse_track_uri(uri).is_ok() && available.insert(uri.clone()));
    crate::queue::shuffle_in_place(&mut uris, RandomState::new().hash_one(()));
    let mut seeds: Vec<_> = most_played
        .iter()
        .filter(|uri| available.remove(*uri))
        .take(3)
        .cloned()
        .collect();
    seeds.extend(
        uris.into_iter()
            .filter(|uri| available.contains(uri))
            .take(5 - seeds.len()),
    );
    seeds
}

/// Apollo takes one seed per request. Merge its answers so no single seed owns the radio.
pub async fn playlist_radio(engine: &crate::Engine, seeds: &[String]) -> Vec<String> {
    use crate::discover::{MAX_TRACKS, merge_recommended, parse_station_json};
    let mut requests = tokio::task::JoinSet::new();
    for (index, uri) in seeds.iter().cloned().enumerate() {
        let session = engine.session().clone();
        requests.spawn(async move {
            let bytes = tokio::time::timeout(
                Duration::from_secs(8),
                session.spclient().get_apollo_station(
                    "tracks",
                    &uri,
                    Some(MAX_TRACKS),
                    vec![],
                    false,
                ),
            )
            .await
            .ok()?
            .ok()?;
            Some((index, parse_station_json(&bytes).ok()?.tracks))
        });
    }
    let mut lists = vec![Vec::new(); seeds.len()];
    while let Some(result) = requests.join_next().await {
        if let Ok(Some((index, tracks))) = result {
            lists[index] = tracks;
        }
    }
    merge_recommended(lists, &seeds.iter().cloned().collect(), MAX_TRACKS)
}

pub fn validate(text: &str) -> Option<&str> {
    let trimmed = text.trim();
    (!trimmed.is_empty() && trimmed.chars().count() <= 120 && !text.chars().any(char::is_control))
        .then_some(trimmed)
}

pub fn track_list(seed: Option<&str>, mut station: Vec<String>) -> Vec<String> {
    if let Some(seed) = seed {
        station.retain(|uri| uri != seed);
        station.insert(0, seed.to_owned());
    }
    station
}

/// Para una radio por artista, el catálogo de búsqueda puede no incluir el primer tema.
pub async fn track_details(session: &Session, uri: &str) -> Option<(String, String)> {
    let uri = crate::parse_track_uri(uri).ok()?;
    let track = tokio::time::timeout(Duration::from_secs(4), Track::get(session, &uri))
        .await
        .ok()?
        .ok()?;
    let artist = track
        .artists
        .iter()
        .map(|artist| artist.name.as_str())
        .collect::<Vec<_>>()
        .join(", ");
    Some((track.name, artist))
}

pub fn announcement(query: &str, title: &str, artist: &str) -> String {
    announcement_for(&crate::dj::active_language(), query, title, artist)
}

/// Frase de anuncio de un pedido en el idioma activo del DJ.
pub fn announcement_for(language: &str, query: &str, title: &str, artist: &str) -> String {
    let spanish = crate::dj::is_spanish(language);
    let artist = if artist.is_empty() {
        if spanish {
            "artista desconocido"
        } else {
            "unknown artist"
        }
    } else {
        artist
    };
    let pick = RandomState::new().hash_one(()) % 3;
    if spanish {
        match pick {
            0 => format!("Va {title}, de {artist}. Lo que sigue va por ese lado."),
            1 => format!("Pediste {query}. Arranco con {title} y sigo por ahí."),
            _ => format!("Sale {title}. Después, más de lo mismo pero distinto."),
        }
    } else {
        match pick {
            0 => format!("Here is {title}, by {artist}. More like it coming up."),
            1 => format!("You asked for {query}. Starting with {title} and going from there."),
            _ => format!("Playing {title}. More with that vibe right after."),
        }
    }
}

/// Frase de inicio del DJ para una playlist en el idioma activo.
pub fn playlist_announcement_for(language: &str, name: &str) -> String {
    if crate::dj::is_spanish(language) {
        format!("Arranco con algo de {name}.")
    } else {
        format!("Starting with something from {name}.")
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn rejects_empty_overlong_and_control_characters() {
        for invalid in ["", "   ", "\ntema", "te\0ma", "tema\t", &"á".repeat(121)] {
            assert_eq!(validate(invalid), None, "{invalid:?}");
        }
        let max = "á".repeat(120);
        assert_eq!(validate(&max), Some(max.as_str()));
        assert_eq!(validate("  canción  "), Some("canción"));
    }

    #[test]
    fn plays_the_track_seed_once_before_the_station() {
        let station = ["related", "seed", "another", "seed"].map(str::to_owned);
        assert_eq!(
            track_list(Some("seed"), station.to_vec()),
            ["seed", "related", "another"]
        );
        assert_eq!(track_list(None, vec!["first".into()]), ["first"]);
    }

    #[test]
    fn q1_playlist_seeds_prefer_history_and_ignore_duplicate_or_unplayable_rows() {
        let uris: Vec<_> = (1..=8).map(|i| format!("spotify:track:{i:022}")).collect();
        let mut rows = uris.clone();
        rows.push(uris[0].clone());
        rows.push("spotify:local:a:b:c:1".into());
        let most_played = [uris[6].clone(), uris[5].clone()];
        let seeds = playlist_seeds(rows, &most_played);
        assert_eq!(seeds.len(), 5);
        assert_eq!(&seeds[..2], &most_played);
        assert!(seeds.iter().all(|seed| uris.contains(seed)));
        assert_eq!(seeds.iter().collect::<HashSet<_>>().len(), 5);
        assert_eq!(playlist_seeds(vec![uris[0].clone()], &[]), uris[..1]);
        assert!(playlist_seeds(vec!["spotify:local:a:b:c:1".into()], &[]).is_empty());
    }

    #[test]
    fn announcements_follow_the_selected_dj_language() {
        let es = announcement_for("es-CL", "rock", "Nube", "Iria");
        assert!(es.contains("Nube"));
        assert!(!es.contains("Starting with") && !es.contains("Here is") && !es.contains("Playing"));
        let en = announcement_for("en-US", "rock", "Nube", "Iria");
        assert!(en.contains("Nube"));
        assert!(!en.contains("Arranco") && !en.contains("Sale") && !en.contains("Va "));
        assert_eq!(
            playlist_announcement_for("es-MX", "Favoritas"),
            "Arranco con algo de Favoritas."
        );
        assert_eq!(
            playlist_announcement_for("en-US", "Favorites"),
            "Starting with something from Favorites."
        );
    }
}
