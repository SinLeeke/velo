//! J1: diagnóstico en vivo con comprobación final del estado de la Jam.
use std::time::Duration;

use anyhow::{Result, anyhow, bail, ensure};
use bytes::Bytes;
use futures_util::StreamExt;
use http::{Method, Request, StatusCode};
use http_body_util::BodyExt;
use librespot_core::Session;
use serde_json::Value;
use velo_player::{Engine, EngineConfig};

const SESSIONS: &str = "/social-connect/v2/sessions/";
const CREATE: &str = "current_or_new?activate=true&alt=json";
const CURRENT: &str = "current?alt=json";
const UPDATES: &str = "social-connect/v2/session_update";
const TIMEOUT: Duration = Duration::from_secs(15);

struct Response {
    status: StatusCode,
    json: Option<Value>,
}

impl Response {
    fn absent(&self) -> bool {
        matches!(self.status, StatusCode::NOT_FOUND | StatusCode::NO_CONTENT)
    }

    fn owner(&self) -> Option<bool> {
        if !self.status.is_success() {
            return None;
        }
        let json = self.json.as_ref()?;
        field(
            json.get("session").unwrap_or(json),
            "is_session_owner",
            "isSessionOwner",
        )
        .as_bool()
    }
}

fn field<'a>(json: &'a Value, snake: &str, camel: &str) -> &'a Value {
    json.get(snake).unwrap_or(&json[camel])
}

fn summarize(json: &Value) {
    let keys: Vec<_> = json
        .as_object()
        .into_iter()
        .flat_map(|map| map.keys())
        .collect();
    let session = json.get("session").unwrap_or(json);
    let id = field(session, "session_id", "sessionId")
        .as_str()
        .filter(|id| !id.is_empty())
        .map(|id| format!("{}…", id.chars().take(6).collect::<String>()));
    let members = field(session, "session_members", "sessionMembers").as_array();
    let names: Vec<_> = members
        .into_iter()
        .flatten()
        .filter_map(|member| field(member, "display_name", "displayName").as_str())
        .collect();
    let has_invite = |snake, camel| {
        field(session, snake, camel)
            .as_str()
            .is_some_and(|s| !s.is_empty())
    };
    println!(
        "claves={keys:?} session_id={id:?} miembros={} nombres={names:?} join_session_uri={} join_session_url={}",
        members.map_or(0, Vec::len),
        has_invite("join_session_uri", "joinSessionUri"),
        has_invite("join_session_url", "joinSessionUrl")
    );
}

async fn request(session: &Session, method: Method, endpoint: &str) -> Result<Response> {
    let failure = || anyhow!("{method} {SESSIONS}{endpoint}: sin respuesta HTTP");
    tokio::time::timeout(TIMEOUT, async {
        let base = session.spclient().base_url().await.map_err(|_| failure())?;
        let token = session.login5().auth_token().await.map_err(|_| failure())?;
        let mut request = Request::builder()
            .method(&method)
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
        let request = request.body(Bytes::new()).map_err(|_| failure())?;
        // request_as_json pierde el status exacto al devolver únicamente el cuerpo.
        let response = session
            .http_client()
            .request_fut(request)
            .map_err(|_| failure())?
            .await
            .map_err(|_| failure())?;
        let status = response.status();
        println!("{method} {SESSIONS}{endpoint} HTTP {}", status.as_u16());
        let json = match response.into_body().collect().await {
            Ok(body) => serde_json::from_slice(&body.to_bytes()).ok(),
            Err(_) => None,
        };
        if let Some(json) = &json {
            summarize(json);
        }
        Ok(Response { status, json })
    })
    .await
    .map_err(|_| failure())?
}

async fn gone(session: &Session) -> bool {
    request(session, Method::GET, CURRENT)
        .await
        .is_ok_and(|r| r.absent() || r.owner() == Some(false))
}

async fn lifecycle(session: &Session) -> Result<()> {
    let initial = request(session, Method::GET, CURRENT).await?;
    ensure!(
        initial.absent(),
        "La consulta inicial no confirmó ausencia de Jam"
    );
    let created = request(session, Method::GET, CREATE).await?;
    ensure!(created.status.is_success(), "Spotify rechazó la activación");
    let id = created
        .json
        .as_ref()
        .and_then(|j| field(j.get("session").unwrap_or(j), "session_id", "sessionId").as_str())
        .filter(|id| id.bytes().all(|b| b.is_ascii_alphanumeric() || matches!(b, b'_' | b'-')))
        .ok_or_else(|| anyhow!("La respuesta no trae session_id válido"))?
        .to_owned();
    let active = request(session, Method::GET, CURRENT).await?;
    println!("Jam activa, dueño={:?}", active.owner());
    // Rutas inferidas (ninguna fuente las documenta): se prueban en orden hasta que la Jam desaparece.
    for (method, endpoint) in [(Method::DELETE, id.clone()), (Method::POST, format!("{id}/leave"))] {
        let _ = request(session, method.clone(), &endpoint).await;
        if gone(session).await {
            println!("CIERRE VERIFICADO con {method} {SESSIONS}<id>{}", &endpoint[id.len()..]);
            return Ok(());
        }
    }
    println!("NINGUNA RUTA CERRÓ LA JAM: termínala desde Spotify (Jam → Terminar). Espero 3 min…");
    for _ in 0..36 {
        tokio::time::sleep(Duration::from_secs(5)).await;
        if gone(session).await {
            println!("Jam terminada desde Spotify");
            return Ok(());
        }
    }
    bail!("LA JAM SIGUE ABIERTA: termínala desde Spotify")
}

#[tokio::main]
async fn main() -> Result<()> {
    let engine = Engine::from_keyring(EngineConfig::velo("Velo")).await?;
    let session = engine.session();
    let result = async {
        let mut updates = session
            .dealer()
            .listen_for(UPDATES, |_| Ok(()))
            .map_err(|_| anyhow!("No se pudo suscribir a {UPDATES}"))?;
        let lifecycle = lifecycle(session);
        tokio::pin!(lifecycle);
        let mut events = 0;
        let result = loop {
            tokio::select! {
                result = &mut lifecycle => break result,
                Some(_) = updates.next() => events += 1,
            }
        };
        println!("{UPDATES}: {events} eventos");
        result
    }
    .await;
    engine.shutdown().await;
    result
}
