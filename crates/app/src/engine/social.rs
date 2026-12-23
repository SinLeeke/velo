//! Amistades: seguidores y seguidos de una cuenta y la «Actividad de amistades». Nada se pide
//! hasta abrir una vista; la actividad se refresca solo mientras alguien la mira.

use std::{
    sync::{Arc, Mutex},
    time::Duration,
};

use serde_json::{Value, json};
use tokio::{sync::watch, task::AbortHandle};
use velo_domain::{CoverArtService, MusicProvider, Result, VeloError};
use velo_player::session_api::{
    Session,
    social::{self, Friend, Person, Relation},
};

use super::{
    Bus, Env,
    rows::{THUMB_PX, file_url},
};

pub const FRIEND_ROLES: &str = "userId,name,imageUrl,trackUri,title,artist,artistId,albumId,coverUrl,context,contextUri,atMs";
pub const PERSON_ROLES: &str = "personId,uri,name,imageUrl,followers,followed";
const REFRESH: Duration = Duration::from_secs(60);

/// Los tres modelos: actividad, seguidores y seguidos.
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum List {
    Friends,
    Followers,
    Following,
}

pub enum SocialUi {
    /// `none`, `loading`, `ready`, `unavailable`.
    Status(List, &'static str),
    Rows(List, Vec<Value>),
    Image {
        list: List,
        row: usize,
        field: &'static str,
        url: String,
    },
    /// La cuenta cuyas listas se muestran.
    User(String),
    Followed(String, bool),
}

pub struct SocialCtl {
    env: Arc<Env>,
    pub ui: Bus<SocialUi>,
    people: Mutex<Option<AbortHandle>>,
    activity: Mutex<Option<AbortHandle>>,
    /// Lo publicado, para no repetir filas iguales en cada refresco.
    friends: Mutex<Vec<Friend>>,
    account: watch::Sender<String>,
}

fn friend_row(friend: &Friend) -> Value {
    json!({
        "userId": friend.user_id, "name": friend.name, "imageUrl": "",
        "trackUri": friend.track_uri, "title": friend.title, "artist": friend.artist,
        "artistId": friend.artist_id, "albumId": friend.album_id, "coverUrl": "",
        "context": friend.context, "contextUri": friend.context_uri, "atMs": friend.at_ms,
    })
}

fn person_row(person: &Person) -> Value {
    json!({
        "personId": person.id, "uri": person.uri, "name": person.name, "imageUrl": "",
        "followers": person.followers.map_or(-1, |n| i64::try_from(n).unwrap_or(i64::MAX)),
        "followed": person.followed.map_or(-1, i32::from),
    })
}

impl SocialCtl {
    pub fn new(env: &Arc<Env>) -> Arc<Self> {
        Arc::new(Self {
            env: env.clone(),
            ui: Bus::new(),
            people: Mutex::new(None),
            activity: Mutex::new(None),
            friends: Mutex::new(Vec::new()),
            account: watch::channel(String::new()).0,
        })
    }

    async fn session(&self) -> Result<Session> {
        self.env
            .audio
            .session_source()
            .session()
            .await
            .ok_or_else(|| VeloError::Network("no session".into()))
    }

    fn replace(slot: &Mutex<Option<AbortHandle>>, task: Option<AbortHandle>) {
        let mut slot = slot.lock().unwrap_or_else(|e| e.into_inner());
        if let Some(old) = std::mem::replace(&mut *slot, task) {
            old.abort();
        }
    }

    /// Seguidores y seguidos de `user` (`"me"` = la cuenta de Velo).
    pub fn open(self: &Arc<Self>, user: String) {
        let own = self.env.account.snapshot().user_id;
        let user = if user.is_empty() || user == "me" {
            own
        } else {
            user
        };
        for list in [List::Followers, List::Following] {
            self.ui.send(SocialUi::Status(
                list,
                if user.is_empty() { "none" } else { "loading" },
            ));
            // Al volver a la misma cuenta se dejan las filas mientras llegan las nuevas.
            if *self.account.borrow() != user {
                self.ui.send(SocialUi::Rows(list, Vec::new()));
            }
        }
        self.account.send_replace(user.clone());
        self.ui.send(SocialUi::User(user.clone()));
        if user.is_empty() {
            return Self::replace(&self.people, None);
        }
        let this = self.clone();
        let task = self.env.rt.spawn(async move {
            tokio::join!(
                this.load_people(&user, Relation::Followers, List::Followers),
                this.load_people(&user, Relation::Following, List::Following),
            );
        });
        Self::replace(&self.people, Some(task.abort_handle()));
    }

    async fn load_people(&self, user: &str, relation: Relation, list: List) {
        let people = match self.session().await {
            Ok(session) => social::people(&session, user, relation).await,
            Err(e) => Err(e),
        };
        let people = match people {
            Ok(people) => people,
            Err(error) => {
                tracing::debug!(%error, ?relation, "people unavailable");
                return self.ui.send(SocialUi::Status(list, "unavailable"));
            }
        };
        self.ui.send(SocialUi::Rows(
            list,
            people.iter().map(person_row).collect(),
        ));
        self.ui.send(SocialUi::Status(list, "ready"));
        let images = people.into_iter().map(|p| ("imageUrl", p.image_url));
        self.images(list, images.enumerate()).await;
    }

    async fn images(
        &self,
        list: List,
        images: impl Iterator<Item = (usize, (&'static str, String))>,
    ) {
        for (row, (field, url)) in images.filter(|(_, (_, url))| !url.is_empty()) {
            if let Ok(path) = self.env.covers.thumbnail(&url, THUMB_PX).await {
                self.ui.send(SocialUi::Image {
                    list,
                    row,
                    field,
                    url: file_url(&path),
                });
            }
        }
    }

    /// Con la vista abierta la actividad se pide al entrar y cada minuto; al salir se detiene.
    pub fn watch_activity(self: &Arc<Self>, watching: bool) {
        if !watching {
            return Self::replace(&self.activity, None);
        }
        let this = self.clone();
        let task = self.env.rt.spawn(async move {
            loop {
                this.load_activity().await;
                tokio::time::sleep(REFRESH).await;
            }
        });
        Self::replace(&self.activity, Some(task.abort_handle()));
    }

    async fn load_activity(&self) {
        let known = |this: &Self| !this.friends.lock().unwrap_or_else(|e| e.into_inner()).is_empty();
        if !known(self) {
            self.ui.send(SocialUi::Status(List::Friends, "loading"));
        }
        let friends = match self.session().await {
            Ok(session) => social::friends(&session).await,
            Err(e) => Err(e),
        };
        match friends {
            Ok(friends) => {
                let changed = {
                    let mut shown = self.friends.lock().unwrap_or_else(|e| e.into_inner());
                    let changed = *shown != friends;
                    shown.clone_from(&friends);
                    changed
                };
                if changed {
                    let rows = friends.iter().map(friend_row).collect();
                    self.ui.send(SocialUi::Rows(List::Friends, rows));
                }
                self.ui.send(SocialUi::Status(List::Friends, "ready"));
                if changed {
                    let images = friends.into_iter().enumerate().flat_map(|(row, f)| {
                        [(row, ("imageUrl", f.image_url)), (row, ("coverUrl", f.cover_url))]
                    });
                    self.images(List::Friends, images).await;
                }
            }
            Err(error) => {
                tracing::debug!(%error, "friend activity unavailable");
                // Un fallo suelto no borra lo que ya se ve.
                if !known(self) {
                    self.ui.send(SocialUi::Status(List::Friends, "unavailable"));
                }
            }
        }
    }

    pub fn set_following(self: &Arc<Self>, uri: String, follow: bool) {
        let this = self.clone();
        self.env.rt.spawn(async move {
            let result = match this.env.account.api() {
                Some(api) => api.set_saved(&uri, follow).await,
                None => Err(VeloError::NotAuthenticated),
            };
            match result {
                Ok(()) => this.ui.send(SocialUi::Followed(uri, follow)),
                Err(error) => {
                    // `report` calla el límite de Spotify; aquí alguien pulsó y espera respuesta.
                    let _ = this.env.errors.send(super::user_message(&error));
                    this.ui.send(SocialUi::Followed(uri, !follow));
                }
            }
        });
    }

    /// Al cerrar sesión.
    pub fn clear(&self) {
        Self::replace(&self.people, None);
        Self::replace(&self.activity, None);
        self.friends.lock().unwrap_or_else(|e| e.into_inner()).clear();
        self.account.send_replace(String::new());
        for list in [List::Friends, List::Followers, List::Following] {
            self.ui.send(SocialUi::Rows(list, Vec::new()));
            self.ui.send(SocialUi::Status(list, "none"));
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn rows_carry_every_role() {
        let friend = Friend {
            user_id: "iria".into(),
            name: "Iria".into(),
            image_url: String::new(),
            track_uri: "spotify:track:t".into(),
            title: "Marea".into(),
            artist: "Lumen".into(),
            artist_id: "a".into(),
            album_id: "b".into(),
            cover_url: String::new(),
            context: String::new(),
            context_uri: String::new(),
            at_ms: 1,
        };
        let person = Person {
            id: "iria".into(),
            uri: "spotify:user:iria".into(),
            name: "Iria".into(),
            image_url: String::new(),
            followers: None,
            followed: None,
        };
        for (roles, row) in [
            (FRIEND_ROLES, friend_row(&friend)),
            (PERSON_ROLES, person_row(&person)),
        ] {
            for role in roles.split(',') {
                assert!(row.get(role).is_some(), "falta {role}");
            }
        }
        assert_eq!(person_row(&person)["followed"], -1);
    }
}
