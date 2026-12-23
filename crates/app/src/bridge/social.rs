//! Amistades para QML: actividad, seguidores y seguidos. Ver `engine::social`.
#[cxx_qt::bridge]
pub mod ffi {
    unsafe extern "C++" {
        include!("cxx-qt-lib/qstring.h");
        type QString = cxx_qt_lib::QString;
        include!("QtCore/QAbstractListModel");
        type QAbstractListModel = crate::model::ffi::QAbstractListModel;
    }
    #[auto_cxx_name]
    unsafe extern "RustQt" {
        #[qobject]
        #[qml_element]
        #[qml_singleton]
        #[qproperty(*mut QAbstractListModel, friends, READ, CONSTANT)]
        #[qproperty(*mut QAbstractListModel, followers, READ, CONSTANT)]
        #[qproperty(*mut QAbstractListModel, following, READ, CONSTANT)]
        #[qproperty(QString, friends_status, READ, NOTIFY)]
        #[qproperty(QString, followers_status, READ, NOTIFY)]
        #[qproperty(QString, following_status, READ, NOTIFY)]
        #[qproperty(QString, user_id, READ, NOTIFY)]
        type Social = super::SocialRust;
        /// "me" o el id de una cuenta.
        #[qinvokable]
        fn open(self: &Social, user_id: &QString);
        #[qinvokable]
        fn watch_activity(self: &Social, watching: bool);
        #[qinvokable]
        fn set_following(self: &Social, uri: &QString, follow: bool);
        /// Cómo quedó tras `setFollowing` (si Spotify lo rechaza, vuelve a como estaba).
        #[qsignal]
        fn followed_changed(self: Pin<&mut Social>, uri: &QString, followed: bool);
    }
    impl cxx_qt::Threading for Social {}
    impl cxx_qt::Initialize for Social {}
}
use crate::{
    engine::{
        core,
        social::{FRIEND_ROLES, List, PERSON_ROLES, SocialUi},
    },
    model::{ListModel, ModelOp},
};
use core::pin::Pin;
use cxx_qt::{CxxQtType, Threading, casting::Upcast};
use cxx_qt_lib::QString;

pub struct SocialRust {
    friends: *mut crate::model::ffi::QAbstractListModel,
    followers: *mut crate::model::ffi::QAbstractListModel,
    following: *mut crate::model::ffi::QAbstractListModel,
    friends_status: QString,
    followers_status: QString,
    following_status: QString,
    user_id: QString,
    /// En el orden de `List`.
    lists: Vec<ListModel>,
    /// Filas publicadas de cada lista: una imagen que llega tarde no debe caer fuera.
    counts: [usize; 3],
}
impl Default for SocialRust {
    fn default() -> Self {
        Self {
            friends: std::ptr::null_mut(),
            followers: std::ptr::null_mut(),
            following: std::ptr::null_mut(),
            friends_status: QString::from("none"),
            followers_status: QString::from("none"),
            following_status: QString::from("none"),
            user_id: QString::default(),
            lists: Vec::new(),
            counts: [0; 3],
        }
    }
}
impl cxx_qt::Initialize for ffi::Social {
    fn initialize(mut self: Pin<&mut Self>) {
        let parent = std::ptr::from_ref::<cxx_qt::QObject>((*self).upcast())
            .cast_mut()
            .cast();
        let lists: Vec<_> = [FRIEND_ROLES, PERSON_ROLES, PERSON_ROLES]
            .iter()
            .map(|roles| ListModel::new(roles, parent))
            .collect();
        {
            let mut rust = self.as_mut().rust_mut();
            rust.friends = lists[0].as_model();
            rust.followers = lists[1].as_model();
            rust.following = lists[2].as_model();
            rust.lists = lists;
        }
        let c = core();
        if let Some(mut events) = c.social.ui.take() {
            let thread = self.qt_thread();
            c.env.rt.spawn(async move {
                while let Some(event) = events.recv().await {
                    if thread.queue(move |q| q.apply(event)).is_err() {
                        break;
                    }
                }
            });
        }
    }
}
impl ffi::Social {
    fn apply(mut self: Pin<&mut Self>, event: SocialUi) {
        match event {
            SocialUi::Status(list, status) => {
                let status = QString::from(status);
                match list {
                    List::Friends => {
                        set_ro!(self, friends_status, friends_status_changed, status);
                    }
                    List::Followers => {
                        set_ro!(self, followers_status, followers_status_changed, status);
                    }
                    List::Following => {
                        set_ro!(self, following_status, following_status_changed, status);
                    }
                }
            }
            SocialUi::Rows(list, rows) => {
                self.as_mut().rust_mut().counts[list as usize] = rows.len();
                self.lists[list as usize].apply(ModelOp::Replace(rows));
            }
            SocialUi::Image {
                list,
                row,
                field,
                url,
            } => {
                if row < self.counts[list as usize] {
                    self.lists[list as usize].apply(ModelOp::SetField {
                        row,
                        field,
                        value: url.into(),
                    });
                }
            }
            SocialUi::User(id) => {
                set_ro!(
                    self,
                    user_id,
                    user_id_changed,
                    QString::from(id.as_str())
                );
            }
            SocialUi::Followed(uri, followed) => {
                self.followed_changed(&QString::from(uri.as_str()), followed);
            }
        }
    }
    pub fn open(&self, user_id: &QString) {
        core().social.open(user_id.to_string());
    }
    pub fn watch_activity(&self, watching: bool) {
        core().social.watch_activity(watching);
    }
    pub fn set_following(&self, uri: &QString, follow: bool) {
        core().social.set_following(uri.to_string(), follow);
    }
}
