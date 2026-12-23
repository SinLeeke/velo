//! DJ por ánimo: qué canciones del usuario encajan con un ánimo, qué se descarta de la radio que
//! sale de ellas y en qué orden suenan. Funciones puras; la red la pone quien llama.
//!
//! Un ánimo nuevo es una fila en `MOODS` (y su ficha en `DjMoods.qml`).
use std::collections::HashSet;

use crate::{analysis::TrackAnalysis, automix::mix_order};

/// Cómo se mueve la energía a lo largo de la sesión.
#[derive(Debug, Clone, Copy, PartialEq, Eq)]
enum Shape {
    Rise,
    Fall,
    Level,
}

#[derive(Debug)]
pub struct Mood {
    pub key: &'static str,
    pub label: &'static str,
    /// Búsqueda de playlists cuando el historial todavía no da para elegir.
    pub search: &'static str,
    /// Etiquetas de Spotify (en inglés y minúsculas) a favor y en contra.
    tags: &'static [&'static str],
    against: &'static [&'static str],
    /// Energía cómoda, 0 (calma) a 1 (intensa).
    energy: (f32, f32),
    shape: Shape,
    /// Palabras de un pedido escrito («algo tranquilo»), sin tildes.
    asks: &'static [&'static str],
    /// Lo que dice el DJ; `{}` es «Título, de Artista».
    lines: [&'static str; 3],
    /// Lo que dice el DJ en inglés cuando corresponde; `{}` es «Title, by Artist».
    english_lines: [&'static str; 3],
}

pub static MOODS: [Mood; 7] = [
    Mood {
        key: "energia",
        label: "Energía",
        search: "energía para entrenar",
        tags: &[
            "energetic",
            "energy",
            "workout",
            "gym",
            "hype",
            "power",
            "intense",
            "aggressive",
            "upbeat",
            "pump",
            "running",
        ],
        against: &[
            "calm", "chill", "sad", "sleep", "acoustic", "ballad", "ambient", "mellow", "relax",
        ],
        energy: (0.55, 1.0),
        shape: Shape::Rise,
        asks: &[
            "energia",
            "energico",
            "energica",
            "entrenar",
            "gimnasio",
            "gym",
            "correr",
            "motivacion",
            "motivarme",
        ],
        lines: [
            "Vamos a subir la energía. Arranco con {}.",
            "Hora de moverse. Primero, {}.",
            "Nada de medias tintas. Parto con {}, y de ahí para arriba.",
        ],
        english_lines: [
            "Let's turn the energy up. Starting with {}.",
            "Time to move. First up, {}.",
            "Going all in. Kicking off with {}, and building from there.",
        ],
    },
    Mood {
        key: "fiesta",
        label: "Fiesta",
        search: "fiesta",
        tags: &[
            "party",
            "dance",
            "danceable",
            "club",
            "reggaeton",
            "perreo",
            "fun",
            "disco",
            "house",
            "summer",
            "happy",
            "feel good",
        ],
        against: &[
            "sad",
            "sleep",
            "calm",
            "melanchol",
            "study",
            "focus",
            "ambient",
            "heartbreak",
        ],
        energy: (0.5, 1.0),
        shape: Shape::Rise,
        asks: &[
            "fiesta",
            "bailar",
            "bailable",
            "bailables",
            "carrete",
            "perreo",
            "previa",
            "party",
        ],
        lines: [
            "Se armó la fiesta. Empiezo con {}.",
            "Suban el volumen. Va {}.",
            "Para bailar desde el primer tema: {}.",
        ],
        english_lines: [
            "Party time. Starting with {}.",
            "Turn it up. Here comes {}.",
            "Right to the dance floor: {}.",
        ],
    },
    Mood {
        key: "foco",
        label: "Concentración",
        search: "música para concentrarse",
        tags: &[
            "focus",
            "study",
            "concentration",
            "instrumental",
            "lo-fi",
            "lofi",
            "ambient",
            "background",
            "minimal",
            "chill",
        ],
        against: &[
            "party",
            "aggressive",
            "hype",
            "workout",
            "perreo",
            "angry",
            "karaoke",
        ],
        energy: (0.1, 0.55),
        shape: Shape::Level,
        asks: &[
            "concentrarme",
            "concentrarse",
            "concentracion",
            "estudiar",
            "estudio",
            "trabajar",
            "foco",
            "programar",
            "leer",
        ],
        lines: [
            "Modo concentración. Parto con {}, y te dejo trabajar.",
            "Algo parejo para que no te distraigas. Va {}.",
            "Tranquilo de fondo, tú a lo tuyo. Empieza {}.",
        ],
        english_lines: [
            "Focus mode. Starting with {}, and letting you work.",
            "Something steady to keep you in the zone. Here is {}.",
            "Easy background flow. Starting with {}.",
        ],
    },
    Mood {
        key: "calma",
        label: "Relajo",
        search: "música relajante",
        tags: &[
            "chill",
            "relax",
            "calm",
            "mellow",
            "soft",
            "acoustic",
            "peaceful",
            "laid back",
            "laid-back",
            "cozy",
            "soothing",
            "dreamy",
        ],
        against: &[
            "party",
            "aggressive",
            "hype",
            "workout",
            "angry",
            "intense",
            "energetic",
            "perreo",
        ],
        energy: (0.0, 0.45),
        shape: Shape::Fall,
        asks: &[
            "tranquilo",
            "tranquila",
            "tranquilas",
            "relajo",
            "relajante",
            "relajarme",
            "relajado",
            "calma",
            "chill",
            "suave",
            "suaves",
            "dormir",
        ],
        lines: [
            "Bajemos un cambio. Primero, {}.",
            "Respira. Te dejo con {}.",
            "Todo más suave desde aquí. Va {}.",
        ],
        english_lines: [
            "Let's slow things down. First up, {}.",
            "Take a breath. Leaving you with {}.",
            "Keeping it smooth from here. Playing {}.",
        ],
    },
    Mood {
        key: "romance",
        label: "Romántico",
        search: "canciones románticas",
        tags: &[
            "romantic", "romance", "love", "sensual", "sexy", "intimate", "tender", "bolero",
            "warm",
        ],
        against: &[
            "aggressive",
            "angry",
            "workout",
            "hype",
            "breakup",
            "heartbreak",
        ],
        energy: (0.1, 0.65),
        shape: Shape::Level,
        asks: &[
            "romantico",
            "romantica",
            "romanticas",
            "romanticos",
            "enamorado",
            "enamorada",
            "enamorados",
        ],
        lines: [
            "Esto va con cariño. Empieza {}.",
            "Luces bajas. Suena {}.",
            "Para estar cerca de alguien. Va {}.",
        ],
        english_lines: [
            "Setting a warm mood. Starting with {}.",
            "Lights down low. Playing {}.",
            "Something close and tender. Here is {}.",
        ],
    },
    Mood {
        key: "melancolia",
        label: "Melancolía",
        search: "canciones tristes",
        tags: &[
            "sad",
            "melanchol",
            "heartbreak",
            "breakup",
            "emotional",
            "nostalgi",
            "lonely",
            "bittersweet",
            "moody",
            "longing",
        ],
        against: &[
            "party",
            "happy",
            "workout",
            "hype",
            "feel good",
            "fun",
            "perreo",
        ],
        energy: (0.0, 0.5),
        shape: Shape::Fall,
        asks: &[
            "triste",
            "tristes",
            "melancolia",
            "melancolico",
            "melancolica",
            "nostalgia",
            "nostalgico",
            "llorar",
        ],
        lines: [
            "A veces toca sentirlo. Te acompaño con {}.",
            "Un rato para uno mismo. Empieza {}.",
            "Sin apuro. Primero, {}.",
        ],
        english_lines: [
            "Sometimes you just have to feel it. Starting with {}.",
            "A quiet moment to yourself. Playing {}.",
            "No rush here. First up, {}.",
        ],
    },
    Mood {
        key: "sorpresa",
        label: "Sorpréndeme",
        search: "descubrimientos",
        tags: &[],
        against: &[],
        energy: (0.0, 1.0),
        shape: Shape::Level,
        asks: &["sorprendeme", "sorpresa", "nuevo", "nueva"],
        lines: [
            "Cosas que todavía no has escuchado aquí. Parto con {}.",
            "Confía en mí. Va {}.",
            "Salgamos de lo de siempre. Primero, {}.",
        ],
        english_lines: [
            "Things you haven't heard here yet. Starting with {}.",
            "Trust me on this one. Playing {}.",
            "Let's step outside the usual. First up, {}.",
        ],
    },
];

const FILLER: [&str; 24] = [
    "algo",
    "musica",
    "cancion",
    "canciones",
    "temas",
    "tema",
    "pon",
    "ponme",
    "quiero",
    "dame",
    "para",
    "de",
    "un",
    "una",
    "poco",
    "mas",
    "muy",
    "la",
    "el",
    "que",
    "me",
    "tipo",
    "ir",
    "a",
];

pub fn find(key: &str) -> Option<&'static Mood> {
    MOODS.iter().find(|mood| mood.key == key)
}

/// «Ponme algo tranquilo» es un ánimo; «rock triste» o el nombre de una canción, no: todas las
/// palabras tienen que ser del mismo ánimo o de relleno. `folded`: minúsculas y sin tildes.
pub fn from_request(folded: &str) -> Option<&'static Mood> {
    let words: Vec<&str> = folded
        .split(|c: char| !c.is_alphanumeric())
        .filter(|word| !word.is_empty() && !FILLER.contains(word))
        .collect();
    let first = words.first()?;
    MOODS
        .iter()
        .find(|mood| mood.asks.contains(first))
        .filter(|mood| words.iter().all(|word| mood.asks.contains(word)))
}

/// Lo que se sabe de una canción. Sin datos sigue siendo válida: no suma ni resta.
#[derive(Debug, Clone, Default)]
pub struct Song<'a> {
    pub uri: String,
    /// Géneros y ánimos de Spotify, en minúsculas.
    pub tags: Vec<String>,
    pub analysis: Option<&'a TrackAnalysis>,
}

impl Song<'_> {
    fn energy(&self) -> Option<f32> {
        self.analysis.and_then(TrackAnalysis::energy)
    }
}

impl Mood {
    /// «Sorpréndeme»: vale todo lo que el usuario no haya escuchado aquí.
    pub fn is_surprise(&self) -> bool {
        self.tags.is_empty()
    }

    /// Mayor que 0 = encaja; menor que 0 = va en contra.
    fn fit(&self, song: &Song) -> f32 {
        let hits = |words: &[&str]| {
            song.tags
                .iter()
                .filter(|tag| words.iter().any(|word| tag.contains(word)))
                .count()
                .min(3) as f32
        };
        let sound = song.energy().map_or(0.0, |energy| {
            let (low, high) = self.energy;
            let outside = (low - energy).max(energy - high).max(0.0);
            if outside == 0.0 { 0.5 } else { -outside / 0.2 }
        });
        hits(self.tags) - 1.5 * hits(self.against) + sound
    }

    /// Hasta `count` canciones del usuario para sembrar la radio. `songs` llega de la más a la
    /// menos escuchada; `mix` cambia cada vez para no partir siempre igual.
    pub fn seeds(&self, songs: &[Song], count: usize, mix: u64) -> Vec<String> {
        let mut fitting: Vec<(f32, &Song)> = songs
            .iter()
            .map(|song| (self.fit(song), song))
            // Solo por energía (0,5) no basta: al menos una etiqueta tiene que hablar del ánimo.
            .filter(|(fit, _)| self.is_surprise() || *fit >= 1.0)
            .collect();
        if !self.is_surprise() {
            fitting.sort_by(|a, b| b.0.total_cmp(&a.0));
        }
        let mut pool: Vec<String> = fitting
            .into_iter()
            .take(count * 3)
            .map(|(_, song)| song.uri.clone())
            .collect();
        crate::queue::shuffle_in_place(&mut pool, mix);
        pool.truncate(count);
        pool
    }

    /// Ordena la radio: fuera lo que contradice el ánimo y lo recién escuchado, y la energía sube,
    /// baja o se mantiene por tramos; dentro de cada tramo el BPM y el tono fluyen.
    /// `known`: lo que ya sonó hace poco (o, en «Sorpréndeme», todo el historial).
    pub fn arrange(&self, songs: &[Song], known: &HashSet<String>) -> Vec<String> {
        const ENOUGH: usize = 12;
        const BLOCK: usize = 6;
        let mut seen = HashSet::new();
        let mut rated: Vec<(f32, &Song)> = songs
            .iter()
            .filter(|song| seen.insert(song.uri.as_str()))
            .map(|song| {
                let heard = if known.contains(&song.uri) { 4.0 } else { 0.0 };
                (self.fit(song) - heard, song)
            })
            .collect();
        // Si el filtro deja muy poco, se completa con lo menos malo antes que cortar la sesión.
        rated.sort_by(|a, b| b.0.total_cmp(&a.0));
        let good = rated.iter().filter(|(fit, _)| *fit >= 0.0).count();
        rated.truncate(good.max(ENOUGH));

        let middle = (self.energy.0 + self.energy.1) / 2.0;
        let mut list: Vec<&Song> = rated.into_iter().map(|(_, song)| song).collect();
        let level = |song: &Song| song.energy().unwrap_or(middle);
        match self.shape {
            Shape::Rise => list.sort_by(|a, b| level(a).total_cmp(&level(b))),
            Shape::Fall => list.sort_by(|a, b| level(b).total_cmp(&level(a))),
            Shape::Level => {}
        }
        let mut order = Vec::with_capacity(list.len());
        let mut last: Option<&TrackAnalysis> = None;
        for block in list.chunks(BLOCK) {
            let analyses: Vec<_> = block.iter().map(|song| song.analysis).collect();
            for index in mix_order(last, &analyses) {
                last = block[index].analysis.or(last);
                order.push(block[index].uri.clone());
            }
        }
        order
    }

    pub fn announcement(&self, title: &str, artist: &str, mix: u64) -> String {
        let song = if artist.is_empty() {
            title.to_owned()
        } else {
            format!("{title}, de {artist}")
        };
        self.lines[(mix % 3) as usize].replace("{}", &song)
    }

    /// Frase del ánimo en el idioma activo del DJ.
    pub fn announcement_for(
        &self,
        language: &str,
        title: &str,
        artist: &str,
        mix: u64,
    ) -> String {
        if crate::dj::is_spanish(language) {
            return self.announcement(title, artist, mix);
        }
        let song = if artist.is_empty() {
            title.to_owned()
        } else {
            format!("{title}, by {artist}")
        };
        self.english_lines[(mix % 3) as usize].replace("{}", &song)
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::analysis::Waveform;

    fn sound(bpm: u32, level: f32) -> TrackAnalysis {
        TrackAnalysis {
            bpm,
            camelot_key: "8A",
            waveform: Waveform {
                low: vec![level; 8],
                mid: vec![level * 0.8; 8],
                high: vec![level * 0.5; 8],
            },
            ..Default::default()
        }
    }
    fn song<'a>(uri: &str, tags: &[&str], analysis: Option<&'a TrackAnalysis>) -> Song<'a> {
        Song {
            uri: uri.into(),
            tags: tags.iter().map(|tag| (*tag).to_owned()).collect(),
            analysis,
        }
    }

    #[test]
    fn every_mood_is_complete_and_unique() {
        let mut keys = HashSet::new();
        let mut asks = HashSet::new();
        for mood in &MOODS {
            assert!(keys.insert(mood.key) && find(mood.key).is_some());
            assert!(mood.energy.0 < mood.energy.1);
            assert!(
                mood.lines
                    .iter()
                    .all(|line| line.matches("{}").count() == 1)
            );
            assert!(
                mood.english_lines
                    .iter()
                    .all(|line| line.matches("{}").count() == 1)
            );
            for ask in mood.asks {
                assert!(asks.insert(*ask), "«{ask}» pide dos ánimos");
                assert!(!FILLER.contains(ask));
            }
            assert!(mood.tags.iter().all(|tag| !mood.against.contains(tag)));
        }
        assert!(find("otro").is_none());
    }

    #[test]
    fn written_requests_become_a_mood_only_when_they_say_nothing_else() {
        let key = |text: &str| from_request(text).map(|mood| mood.key);
        assert_eq!(key("ponme algo tranquilo"), Some("calma"));
        assert_eq!(key("musica para estudiar"), Some("foco"));
        assert_eq!(key("fiesta"), Some("fiesta"));
        assert_eq!(key("sorprendeme"), Some("sorpresa"));
        assert_eq!(key("rock triste"), None);
        assert_eq!(
            key("triste fiesta"),
            None,
            "dos ánimos a la vez: a la búsqueda"
        );
        assert_eq!(key("soda stereo"), None);
        assert_eq!(key("musica"), None);
    }

    #[test]
    fn seeds_come_from_songs_that_feel_that_way() {
        let (loud, soft) = (sound(140, 0.9), sound(72, 0.2));
        let songs = [
            song("a", &["party", "reggaeton"], Some(&loud)),
            song("b", &["sad", "ballad"], Some(&soft)),
            song("c", &["dance", "club"], None),
            song("d", &[], Some(&loud)),
        ];
        let mut party = find("fiesta").unwrap().seeds(&songs, 5, 7);
        party.sort();
        assert_eq!(party, ["a", "c"], "sin etiquetas no se adivina el ánimo");
        assert_eq!(find("melancolia").unwrap().seeds(&songs, 5, 7), ["b"]);
        assert_eq!(find("sorpresa").unwrap().seeds(&songs, 5, 7).len(), 4);
    }

    #[test]
    fn the_session_drops_what_clashes_and_what_was_just_heard_and_shapes_the_energy() {
        let sounds: Vec<_> = (0..20)
            .map(|i| sound(90 + 3 * i, 0.3 + 0.03 * i as f32))
            .collect();
        let mut songs: Vec<_> = sounds
            .iter()
            .enumerate()
            .rev()
            .map(|(i, sound)| song(&format!("s{i}"), &["party"], Some(sound)))
            .collect();
        songs.push(song("lullaby", &["sleep", "calm"], None));
        songs.push(song("s3", &["party"], Some(&sounds[3])));
        let heard = HashSet::from(["s19".to_owned()]);
        let mood = find("fiesta").unwrap();
        let order = mood.arrange(&songs, &heard);
        assert!(!order.contains(&"lullaby".into()) && !order.contains(&"s19".into()));
        assert_eq!(
            order.iter().collect::<HashSet<_>>().len(),
            order.len(),
            "sin repetidas"
        );
        let energy = |uris: &[String]| {
            let of = |uri: &String| sounds[uri[1..].parse::<usize>().unwrap()].energy().unwrap();
            uris.iter().map(of).sum::<f32>() / uris.len() as f32
        };
        let half = order.len() / 2;
        assert!(
            energy(&order[..half]) < energy(&order[half..]),
            "la fiesta va subiendo"
        );
    }

    #[test]
    fn a_session_is_never_left_almost_empty() {
        let songs: Vec<_> = (0..15)
            .map(|i| song(&format!("s{i}"), &["sad"], None))
            .collect();
        assert_eq!(
            find("fiesta")
                .unwrap()
                .arrange(&songs, &HashSet::new())
                .len(),
            12
        );
        assert!(
            find("fiesta")
                .unwrap()
                .arrange(&[], &HashSet::new())
                .is_empty()
        );
    }

    #[test]
    fn the_dj_names_the_first_song() {
        let mood = find("calma").unwrap();
        assert_eq!(
            mood.announcement("Nube", "Iria", 0),
            "Bajemos un cambio. Primero, Nube, de Iria."
        );
        assert!(mood.announcement("Nube", "", 1).ends_with("Nube."));
        assert_eq!(
            mood.announcement_for("es-CL", "Nube", "Iria", 0),
            "Bajemos un cambio. Primero, Nube, de Iria."
        );
        assert_eq!(
            mood.announcement_for("en-US", "Nube", "Iria", 0),
            "Let's slow things down. First up, Nube, by Iria."
        );
    }
}
