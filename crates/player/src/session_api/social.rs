//! Amistades: a quién sigue y quién sigue a una cuenta (`user-profile-view/v3`) y qué escuchan
//! las que sigues (`presence-view/v1/buddylist`, la «Actividad de amistades» de la app oficial).
//! Son servicios internos: una respuesta con otra forma se trata como «no disponible».

use http::Method;
use serde_json::Value;
use velo_domain::{Result, VeloError};

use super::{IMAGE_HOST, Session, TIMEOUT, catalog::encoded_user_id, unavailable};

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Person {
    pub id: String,
    /// `spotify:user:` o `spotify:artist:`: la lista de «Siguiendo» mezcla los dos.
    pub uri: String,
    pub name: String,
    pub image_url: String,
    pub followers: Option<u64>,
    /// Si la cuenta de Velo la sigue; `None` cuando Spotify no lo dice.
    pub followed: Option<bool>,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Friend {
    pub user_id: String,
    pub name: String,
    pub image_url: String,
    pub track_uri: String,
    pub title: String,
    pub artist: String,
    pub artist_id: String,
    pub album_id: String,
    pub cover_url: String,
    pub context: String,
    pub context_uri: String,
    pub at_ms: i64,
}

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub enum Relation {
    Followers,
    Following,
}

/// Spotify manda las imágenes como `https://`, `http://` o `spotify:image:<id>`.
pub(crate) fn image_url(raw: &Value) -> String {
    let raw = raw.as_str().unwrap_or_default();
    if let Some(id) = raw.strip_prefix("spotify:image:") {
        return format!("{IMAGE_HOST}{id}");
    }
    match raw.strip_prefix("http://") {
        Some(rest) => format!("https://{rest}"),
        None if raw.starts_with("https://") => raw.into(),
        None => String::new(),
    }
}

fn text(value: &Value) -> String {
    value.as_str().unwrap_or_default().to_owned()
}

fn id_of(uri: &str, kind: &str) -> String {
    uri.strip_prefix("spotify:")
        .and_then(|rest| rest.strip_prefix(kind))
        .and_then(|rest| rest.strip_prefix(':'))
        .unwrap_or_default()
        .to_owned()
}

pub fn parse_people(value: &Value) -> Result<Vec<Person>> {
    // Una cuenta sin seguidores llega como objeto vacío.
    let Some(rows) = value.get("profiles").filter(|v| !v.is_null()) else {
        return if value.is_object() && value.get("error").is_none() {
            Ok(Vec::new())
        } else {
            Err(unavailable())
        };
    };
    Ok(rows
        .as_array()
        .ok_or_else(unavailable)?
        .iter()
        .filter_map(|row| {
            let uri = text(&row["uri"]);
            let id = [id_of(&uri, "user"), id_of(&uri, "artist")].concat();
            if id.is_empty() {
                return None;
            }
            Some(Person {
                name: Some(text(&row["name"]))
                    .filter(|name| !name.is_empty())
                    .unwrap_or_else(|| id.clone()),
                id,
                uri,
                image_url: image_url(&row["image_url"]),
                followers: row["followers_count"].as_u64(),
                followed: row["is_following"].as_bool(),
            })
        })
        .collect())
}

/// Lo último primero.
pub fn parse_friends(value: &Value) -> Result<Vec<Friend>> {
    let rows = value["friends"].as_array().ok_or_else(unavailable)?;
    let mut friends: Vec<_> = rows
        .iter()
        .filter_map(|row| {
            let (user, track) = (&row["user"], &row["track"]);
            let user_id = id_of(user["uri"].as_str()?, "user");
            let title = text(&track["name"]);
            if user_id.is_empty() || title.is_empty() {
                return None;
            }
            let named = |v: &Value| {
                Some(text(&v["name"]))
                    .filter(|name| !name.is_empty())
                    .unwrap_or_default()
            };
            Some(Friend {
                name: Some(named(user))
                    .filter(|name| !name.is_empty())
                    .unwrap_or_else(|| user_id.clone()),
                user_id,
                image_url: image_url(&user["imageUrl"]),
                track_uri: text(&track["uri"]),
                title,
                artist: named(&track["artist"]),
                artist_id: id_of(track["artist"]["uri"].as_str().unwrap_or_default(), "artist"),
                album_id: id_of(track["album"]["uri"].as_str().unwrap_or_default(), "album"),
                cover_url: image_url(&track["imageUrl"]),
                context: named(&track["context"]),
                context_uri: text(&track["context"]["uri"]),
                at_ms: row["timestamp"].as_i64().unwrap_or_default(),
            })
        })
        .collect();
    friends.sort_by_key(|friend| std::cmp::Reverse(friend.at_ms));
    Ok(friends)
}

async fn get(session: &Session, path: &str) -> Result<Value> {
    let body = tokio::time::timeout(
        TIMEOUT,
        session
            .spclient()
            .request_as_json(&Method::GET, path, None, None),
    )
    .await
    .map_err(|_| VeloError::Network("social request timed out".into()))?
    .map_err(|_| unavailable())?;
    serde_json::from_slice(&body).map_err(|_| unavailable())
}

pub async fn people(session: &Session, user_id: &str, relation: Relation) -> Result<Vec<Person>> {
    let user = encoded_user_id(user_id)?;
    let list = match relation {
        Relation::Followers => "followers",
        Relation::Following => "following",
    };
    parse_people(&get(session, &format!("/user-profile-view/v3/profile/{user}/{list}")).await?)
}

pub async fn friends(session: &Session) -> Result<Vec<Friend>> {
    parse_friends(&get(session, "/presence-view/v1/buddylist").await?)
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;

    #[test]
    fn people_keep_users_and_artists_and_an_empty_list_is_not_an_error() {
        let people = parse_people(&json!({"profiles":[
            {"uri":"spotify:user:iria","name":"Iria","image_url":"spotify:image:ab","followers_count":3,"is_following":true},
            {"uri":"spotify:artist:lumen","name":"Lumen"},
            {"uri":"spotify:show:x","name":"No"}
        ]}))
        .unwrap();
        assert_eq!(people.len(), 2);
        assert_eq!((people[0].id.as_str(), people[0].followed), ("iria", Some(true)));
        assert_eq!(people[0].image_url, "https://i.scdn.co/image/ab");
        assert_eq!((people[1].id.as_str(), people[1].followed), ("lumen", None));
        assert!(parse_people(&json!({})).unwrap().is_empty());
        assert!(parse_people(&json!({"error":{"status":404}})).is_err());
    }

    #[test]
    fn friends_come_latest_first_and_need_a_song() {
        let friend = |user: &str, at: i64, song: &str| {
            json!({"timestamp":at,"user":{"uri":format!("spotify:user:{user}"),"name":user},
                "track":{"uri":"spotify:track:t","name":song,"imageUrl":"http://i.scdn.co/image/c",
                    "artist":{"uri":"spotify:artist:a","name":"Lumen"},"album":{"uri":"spotify:album:b"},
                    "context":{"uri":"spotify:playlist:p","name":"Noche"}}})
        };
        let friends = parse_friends(&json!({"friends":[
            friend("a", 1, "Uno"), friend("b", 9, "Dos"), friend("c", 5, "")
        ]}))
        .unwrap();
        assert_eq!(friends.iter().map(|f| f.user_id.as_str()).collect::<Vec<_>>(), ["b", "a"]);
        assert_eq!(friends[0].cover_url, "https://i.scdn.co/image/c");
        assert_eq!((friends[0].artist_id.as_str(), friends[0].album_id.as_str()), ("a", "b"));
        assert!(parse_friends(&json!({"message":"no"})).is_err());
    }
}
