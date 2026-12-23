//! La Jam para QML. Ver `engine::jam`.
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
        #[qproperty(*mut QAbstractListModel, members, READ, CONSTANT)]
        #[qproperty(i32, member_count, READ, NOTIFY)]
        #[qproperty(bool, active, READ, NOTIFY)]
        #[qproperty(bool, busy, READ, NOTIFY)]
        #[qproperty(bool, is_owner, READ, NOTIFY)]
        #[qproperty(QString, invite_url, READ, NOTIFY)]
        #[qproperty(QString, qr, READ, NOTIFY)]
        #[qproperty(QString, error, READ, NOTIFY)]
        type Jam = super::JamRust;
        #[qinvokable]
        fn create(self: &Jam);
        /// Termina la propia o sale de la ajena.
        #[qinvokable]
        fn finish(self: &Jam);
    }
    impl cxx_qt::Threading for Jam {}
    impl cxx_qt::Initialize for Jam {}
}
use crate::{
    engine::{
        artists::row_changes,
        core,
        jam::{JamView, MEMBER_ROLES},
    },
    model::ListModel,
};
use core::pin::Pin;
use cxx_qt::{CxxQtType, Threading, casting::Upcast};
use cxx_qt_lib::QString;

pub struct JamRust {
    members: *mut crate::model::ffi::QAbstractListModel,
    member_count: i32,
    active: bool,
    busy: bool,
    is_owner: bool,
    invite_url: QString,
    qr: QString,
    error: QString,
    list: Option<ListModel>,
    rows: Vec<serde_json::Value>,
}
impl Default for JamRust {
    fn default() -> Self {
        Self {
            members: std::ptr::null_mut(),
            member_count: 0,
            active: false,
            busy: false,
            is_owner: false,
            invite_url: QString::default(),
            qr: QString::default(),
            error: QString::default(),
            list: None,
            rows: Vec::new(),
        }
    }
}
impl cxx_qt::Initialize for ffi::Jam {
    fn initialize(mut self: Pin<&mut Self>) {
        let parent = std::ptr::from_ref::<cxx_qt::QObject>((*self).upcast())
            .cast_mut()
            .cast();
        let list = ListModel::new(MEMBER_ROLES, parent);
        {
            let mut rust = self.as_mut().rust_mut();
            rust.members = list.as_model();
            rust.list = Some(list);
        }
        let c = core();
        let mut view = c.jam.view.subscribe();
        let thread = self.qt_thread();
        c.env.rt.spawn(async move {
            loop {
                let now = view.borrow_and_update().clone();
                if thread.queue(move |q| q.apply(now)).is_err() || view.changed().await.is_err() {
                    break;
                }
            }
        });
    }
}
impl ffi::Jam {
    fn apply(mut self: Pin<&mut Self>, view: JamView) {
        if let Some(list) = &self.list {
            for op in row_changes(&view.members, &self.rows) {
                list.apply(op);
            }
        }
        let count = i32::try_from(view.members.len()).unwrap_or(i32::MAX);
        self.as_mut().rust_mut().rows = view.members;
        set_ro!(self, member_count, member_count_changed, count);
        set_ro!(self, is_owner, is_owner_changed, view.is_owner);
        set_ro!(
            self,
            invite_url,
            invite_url_changed,
            QString::from(view.invite_url.as_str())
        );
        set_ro!(self, qr, qr_changed, QString::from(view.qr.as_str()));
        set_ro!(
            self,
            error,
            error_changed,
            QString::from(view.error.as_str())
        );
        set_ro!(self, busy, busy_changed, view.busy);
        // Al final: el panel cambia de cara cuando lo demás ya está puesto.
        set_ro!(self, active, active_changed, view.active);
    }
    pub fn create(&self) {
        core().jam.create();
    }
    pub fn finish(&self) {
        core().jam.finish();
    }
}
