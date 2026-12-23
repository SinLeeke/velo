//! La Jam en la app: estado, gente y enlace. Crearla o terminarla solo ocurre por un clic; al
//! conectar la sesión se consulta si ya hay una (abierta desde el teléfono, por ejemplo).

use std::sync::{Arc, Mutex};

use serde_json::{Value, json};
use tokio::sync::watch;
use velo_domain::CoverArtService;
use velo_player::{
    jam::{self, Jam, JamError},
    session_api::Session,
};

use super::{
    Env,
    rows::{THUMB_PX, file_url},
};

pub const MEMBER_ROLES: &str = "memberId,name,imageUrl,host";

#[derive(Clone, Default, PartialEq)]
pub struct JamView {
    pub active: bool,
    pub busy: bool,
    pub is_owner: bool,
    pub invite_url: String,
    /// Filas de `0` y `1` separadas por saltos de línea: el código QR del enlace.
    pub qr: String,
    pub error: String,
    pub members: Vec<Value>,
}

pub struct JamCtl {
    env: Arc<Env>,
    pub view: watch::Sender<JamView>,
    jam: Mutex<Option<Jam>>,
}

/// Se dibuja en el equipo: el enlace nunca sale a un servicio de códigos QR.
fn qr_rows(url: &str) -> String {
    use qrcodegen::{QrCode, QrCodeEcc};
    if url.is_empty() {
        return String::new();
    }
    let Ok(code) = QrCode::encode_text(url, QrCodeEcc::Medium) else {
        return String::new();
    };
    (0..code.size())
        .map(|y| {
            (0..code.size())
                .map(|x| if code.get_module(x, y) { '1' } else { '0' })
                .collect::<String>()
        })
        .collect::<Vec<_>>()
        .join("\n")
}

impl JamCtl {
    pub fn start(env: &Arc<Env>) -> Arc<Self> {
        let this = Arc::new(Self {
            env: env.clone(),
            view: watch::channel(JamView::default()).0,
            jam: Mutex::new(None),
        });
        let ctl = this.clone();
        env.rt.spawn(async move {
            let mut audio = ctl.env.audio.view.subscribe();
            loop {
                if audio.wait_for(|v| v.ready).await.is_err() {
                    return;
                }
                let Some(session) = ctl.env.audio.session_source().session().await else {
                    // «Lista» sin sesión solo dura un instante, mientras cambia de motor.
                    tokio::time::sleep(std::time::Duration::from_secs(1)).await;
                    continue;
                };
                ctl.sync(&session).await;
                let news = Arc::new(tokio::sync::Notify::new());
                let bell = news.clone();
                tokio::select! {
                    () = jam::listen(&session, move || bell.notify_one()) => {}
                    () = async { loop { news.notified().await; ctl.sync(&session).await; } } => {}
                    lost = audio.wait_for(|v| !v.ready) => if lost.is_err() { return },
                }
                // La sesión se cayó o cambió de cuenta: lo que se mostraba ya no vale.
                let _ = audio.wait_for(|v| !v.ready).await;
                ctl.publish(None);
            }
        });
        this
    }

    /// Consulta en silencio: nadie la pidió, así que un fallo no enseña ningún aviso.
    async fn sync(self: &Arc<Self>, session: &Session) {
        match jam::current(session).await {
            Ok(jam) => self.publish(jam),
            Err(error) => tracing::debug!(%error, "jam unavailable"),
        }
    }

    fn publish(self: &Arc<Self>, jam: Option<Jam>) {
        if *self.jam.lock().unwrap_or_else(|e| e.into_inner()) == jam {
            return self.view.send_modify(|v| v.busy = false);
        }
        self.jam
            .lock()
            .unwrap_or_else(|e| e.into_inner())
            .clone_from(&jam);
        let Some(jam) = jam else {
            self.view.send_replace(JamView::default());
            return;
        };
        self.view.send_replace(JamView {
            active: true,
            busy: false,
            is_owner: jam.is_owner,
            qr: qr_rows(&jam.invite_url),
            invite_url: jam.invite_url.clone(),
            error: String::new(),
            members: jam
                .members
                .iter()
                .map(|m| json!({"memberId": m.id, "name": m.name, "imageUrl": "", "host": m.host}))
                .collect(),
        });
        let this = self.clone();
        self.env.rt.spawn(async move {
            for member in jam.members.iter().filter(|m| !m.image_url.is_empty()) {
                let Ok(path) = this.env.covers.thumbnail(&member.image_url, THUMB_PX).await else {
                    continue;
                };
                this.view.send_modify(|v| {
                    if let Some(row) = v.members.iter_mut().find(|r| r["memberId"] == member.id) {
                        row["imageUrl"] = json!(file_url(&path));
                    }
                });
            }
        });
    }

    fn run<F, Fut>(self: &Arc<Self>, action: F)
    where
        F: FnOnce(Session, Option<Jam>) -> Fut + Send + 'static,
        Fut: Future<Output = Result<Option<Jam>, JamError>> + Send,
    {
        let idle = self.view.send_if_modified(|v| {
            let idle = !v.busy;
            v.busy = true;
            v.error.clear();
            idle
        });
        if !idle {
            return;
        }
        let this = self.clone();
        self.env.rt.spawn(async move {
            let open = this.jam.lock().unwrap_or_else(|e| e.into_inner()).clone();
            let result = match this.env.audio.session_source().session().await {
                Some(session) => action(session, open).await,
                None => Err(JamError::Unavailable),
            };
            match result {
                Ok(jam) => this.publish(jam),
                Err(error) => this.view.send_modify(|v| {
                    v.busy = false;
                    v.error = error.to_string();
                }),
            }
        });
    }

    pub fn create(self: &Arc<Self>) {
        self.run(|session, _| async move { jam::start(&session).await.map(Some) });
    }

    /// Termina la propia o sale de la ajena.
    pub fn finish(self: &Arc<Self>) {
        self.run(|session, open| async move {
            if let Some(open) = open {
                jam::finish(&session, &open).await?;
            }
            Ok(None)
        });
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn the_qr_is_a_square_with_its_three_corners() {
        let rows = qr_rows("https://spotify.link/abc");
        let rows: Vec<_> = rows.lines().collect();
        assert!(rows.len() >= 21 && rows.iter().all(|r| r.len() == rows.len()));
        assert!(rows[0].starts_with("1111111") && rows[0].ends_with("1111111"));
        assert!(rows[rows.len() - 1].starts_with("1111111"));
        assert!(qr_rows("").is_empty());
    }
}
