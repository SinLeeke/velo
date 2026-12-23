pragma Singleton
import QtQuick

// MOCK of Velo.Backend.Jam. Preview only.
QtObject {
    id: jam
    property ListModel members: ListModel {}
    readonly property int memberCount: members.count
    property bool active: false
    property bool busy: false
    property bool isOwner: false
    property string inviteUrl: ""
    property string qr: ""
    property string error: ""
    function create() {
        members.append({ memberId: "juan", name: "Juan", imageUrl: "", host: true })
        members.append({ memberId: "iria", name: "Iria", imageUrl: "", host: false })
        isOwner = true; inviteUrl = "https://open.spotify.com/socialsession/demo"
        qr = "10101\n01010\n11011\n01010\n10101"; active = true
    }
    function finish() { members.clear(); inviteUrl = ""; qr = ""; isOwner = false; active = false }
}
