pragma Singleton
import QtQuick

// MOCK of Velo.Backend.Social. Preview only: a few people and what they listen to.
QtObject {
    id: social
    property ListModel friends: ListModel {}
    property ListModel followers: ListModel {}
    property ListModel following: ListModel {}
    property string friendsStatus: "none"
    property string followersStatus: "none"
    property string followingStatus: "none"
    property string userId: ""
    signal followedChanged(string uri, bool followed)
    function open(user) {
        userId = user === "me" ? "juan" : user
        followers.clear(); following.clear()
        for (const name of ["Iria", "Bruno", "Lucía"]) {
            const row = { personId: name.toLowerCase(), uri: "spotify:user:" + name.toLowerCase(), name: name, imageUrl: "", followers: 12, followed: name === "Iria" ? 1 : 0 }
            followers.append(row)
            if (name === "Iria") following.append(row)
        }
        followersStatus = "ready"; followingStatus = "ready"
    }
    function watchActivity(watching) {
        if (!watching || friends.count > 0) return
        friends.append({ userId: "iria", name: "Iria", imageUrl: "", trackUri: "spotify:track:t1", title: "Marea", artist: "Lumen", artistId: "a1", albumId: "al1", coverUrl: "", context: "Noche", contextUri: "", atMs: Date.now() })
        friends.append({ userId: "bruno", name: "Bruno", imageUrl: "", trackUri: "spotify:track:t2", title: "Brisa", artist: "Iria", artistId: "a2", albumId: "al2", coverUrl: "", context: "", contextUri: "", atMs: Date.now() - 7200000 })
        friendsStatus = "ready"
    }
    function setFollowing(uri, follow) { followedChanged(uri, follow) }
}
