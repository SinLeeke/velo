//! La Jam de Spotify (`social-connect/v2`): crear o recuperar la propia, consultarla y terminarla.
//! Crear, consultar y terminar están comprobados en vivo (`examples/jam_probe.rs`); salir de una
//! ajena usa una ruta deducida, así que solo se da por hecha cuando Spotify confirma que ya no está.
//! Nunca se registran enlaces de invitación, identificadores ni respuestas.

use std::time::Duration;

use bytes::Bytes;
use http::{Method, Request, StatusCode};
use http_body_util::BodyExt;
use librespot_core::Session;
use serde_json::Value;

use crate::session_api::social::image_url;

const SESSIONS: &str = "/social-connect/v2/sessions/";
const UPDATES: &str = "social-connect/v2/session_update";
const TIMEOUT: Duration = Duration::from_secs(15);

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Member {
    pub id: String,
    pub name: String,
    pub image_url: String,
    pub host: bool,
}

#[derive(Clone, PartialEq, Eq)]
pub struct Jam {
    id: String,
    pub invite_url: String,
    pub is_owner: bool,
    pub members: Vec<Member>,
}

#[derive(Debug, thiserror::Error, Clone, Copy, PartialEq, Eq)]
pub enum JamError {
    #[error("Spotify no permite esta Jam. Crear una requiere Premium.")]
    Denied,
    #[error("Spotify no respondió. Revisa la conexión e inténtalo de nuevo.")]
    Unavailable,
    #[error("Spotify no confirmó que la Jam terminara. Ciérrala desde Spotify en tu teléfono.")]
    StillOpen,
}

type Result<T> = std::result::Result<T, JamError>;

/// El JSON llega en `snake_case` o en `camelCase` según el cliente.
fn field<'a>(json: &'a Value, snake: &str, camel: &str) -> &'a Value {
    json.get(snake).unwrap_or(&json[camel])
}

fn text(json: &Value, snake: &str, camel: &str) -> String {
    field(json, snake, camel)
        .as_str()
        .unwrap_or_default()
        .to_owned()
}

fn valid_id(id: &str) -> bool {
    !id.is_empty()
        && id
            .bytes()
            .all(|b| b.is_ascii_alphanumeric() || matches!(b, b'_' | b'-'))
}

pub fn parse(json: &Value) -> Option<Jam> {
    let session = json.get("session").unwrap_or(json);
    let id = text(session, "session_id", "sessionId");
    if !valid_id(&id) {
        return None;
    }
    let host = text(session, "session_owner_id", "sessionOwnerId");
    let token = text(session, "join_session_token", "joinSessionToken");
    let url = text(session, "join_session_url", "joinSessionUrl");
    let members = field(session, "session_members", "sessionMembers")
        .as_array()
        .into_iter()
        .flatten()
        .map(|member| {
            let id = text(member, "id", "id");
            let username = text(member, "username", "username");
            Member {
                host: !host.is_empty() && (id == host || username == host),
                name: [text(member, "display_name", "displayName"), username]
                    .into_iter()
                    .find(|name| !name.is_empty())
                    .unwrap_or_default(),
                image_url: [("large_image_url", "largeImageUrl"), ("image_url", "imageUrl")]
                    .into_iter()
                    .map(|(snake, camel)| image_url(field(member, snake, camel)))
                    .find(|url| !url.is_empty())
                    .unwrap_or_default(),
                id,
            }
        })
        .collect();
    Some(Jam {
        id,
        invite_url: if url.starts_with("https://") {
            url
        } else if valid_id(&token) {
            format!("https://open.spotify.com/socialsession/{token}")
        } else {
            String::new()
        },
        is_owner: field(session, "is_session_owner", "isSessionOwner") == true,
        members,
    })
}

async fn request(session: &Session, method: Method, endpoint: &str) -> Result<(StatusCode, Value)> {
    let unavailable = |_| JamError::Unavailable;
    tokio::time::timeout(TIMEOUT, async {
        let base = session.spclient().base_url().await.map_err(unavailable)?;
        let token = session.login5().auth_token().await.map_err(unavailable)?;
        let mut request = Request::builder()
            .method(method)
            .uri(format!("{base}{SESSIONS}{endpoint}"))
            .header("accept", "application/json")
            .header("content-type", "application/json")
            .header(
                "authorization",
                format!("{} {}", token.token_type, token.access_token),
            );
        if let Ok(token) = session.spclient().client_token().await {
            request = request.header("client-token", token);
        }
        // `request_as_json` pierde el código de estado, que aquí distingue «no hay Jam» de un fallo.
        let response = session
            .http_client()
            .request_fut(
                request
                    .body(Bytes::new())
                    .map_err(|_| JamError::Unavailable)?,
            )
            .map_err(unavailable)?
            .await
            .map_err(|_| JamError::Unavailable)?;
        let status = response.status();
        let body = response
            .into_body()
            .collect()
            .await
            .map(|body| body.to_bytes())
            .unwrap_or_default();
        Ok((status, serde_json::from_slice(&body).unwrap_or_default()))
    })
    .await
    .map_err(|_| JamError::Unavailable)?
}

/// La Jam en la que está la cuenta, si hay una.
pub async fn current(session: &Session) -> Result<Option<Jam>> {
    let (status, json) = request(session, Method::GET, "current?alt=json").await?;
    match status {
        StatusCode::NOT_FOUND | StatusCode::NO_CONTENT => Ok(None),
        status if status.is_success() => Ok(parse(&json)),
        _ => Err(JamError::Unavailable),
    }
}

pub async fn start(session: &Session) -> Result<Jam> {
    let (status, json) = request(
        session,
        Method::GET,
        "current_or_new?activate=true&alt=json",
    )
    .await?;
    match status {
        StatusCode::FORBIDDEN | StatusCode::PAYMENT_REQUIRED => Err(JamError::Denied),
        status if status.is_success() => parse(&json).ok_or(JamError::Unavailable),
        _ => Err(JamError::Unavailable),
    }
}

/// Termina la propia o sale de la ajena, y lo comprueba.
pub async fn finish(session: &Session, jam: &Jam) -> Result<()> {
    if jam.is_owner {
        request(session, Method::DELETE, &jam.id).await?;
    } else {
        request(session, Method::POST, &format!("{}/leave", jam.id)).await?;
    }
    match current(session).await? {
        Some(open) if open.id == jam.id => Err(JamError::StillOpen),
        _ => Ok(()),
    }
}

/// Llama a `changed` con cada aviso de Spotify (alguien entra, sale o se termina) hasta que se
/// cierra la sesión.
pub async fn listen(session: &Session, mut changed: impl FnMut()) {
    let Ok(mut updates) = session.dealer().listen_for(UPDATES, |_| Ok(())) else {
        return;
    };
    while std::future::poll_fn(|cx| updates.as_mut().poll_next(cx))
        .await
        .is_some()
    {
        changed();
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use serde_json::json;

    #[test]
    fn a_jam_reads_both_spellings_and_marks_its_host() {
        let jam = parse(&json!({"session":{"sessionId":"s1","sessionOwnerId":"u1","isSessionOwner":true,
            "joinSessionToken":"tok","sessionMembers":[
                {"id":"u1","displayName":"Iria","imageUrl":"https://i.scdn.co/image/a"},
                {"id":"u2","username":"lumen"}]}}))
        .unwrap();
        assert!(jam.is_owner);
        assert_eq!(jam.invite_url, "https://open.spotify.com/socialsession/tok");
        assert_eq!(
            jam.members.iter().map(|m| (m.name.as_str(), m.host)).collect::<Vec<_>>(),
            [("Iria", true), ("lumen", false)]
        );
        let other = parse(&json!({"session_id":"s2","join_session_url":"https://spotify.link/x"})).unwrap();
        assert!(!other.is_owner);
        assert_eq!(other.invite_url, "https://spotify.link/x");
        assert!(parse(&json!({"session_id":"../x"})).is_none());
        assert!(parse(&Value::Null).is_none());
    }
}
