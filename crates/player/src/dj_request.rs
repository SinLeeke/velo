use std::hash::{BuildHasher, RandomState};
use std::time::Duration;

use librespot_core::Session;
use librespot_metadata::{Metadata, Track};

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
    let artist = if artist.is_empty() {
        "artista desconocido"
    } else {
        artist
    };
    match RandomState::new().hash_one(()) % 3 {
        0 => format!("Va {title}, de {artist}. Lo que sigue va por ese lado."),
        1 => format!("Pediste {query}. Arranco con {title} y sigo por ahí."),
        _ => format!("Sale {title}. Después, más de lo mismo pero distinto."),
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
}
