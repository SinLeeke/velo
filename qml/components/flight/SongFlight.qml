pragma Singleton
import QtQuick

// V5: app-wide coordinator for the song cover flight. TrackRow and MediaCard announce the
// clicked artwork item and its cover URL here; Library's single SongFlightLayer listens and
// flies the already-decoded texture down into LibraryPlayerBar.coverTile.
QtObject {
    id: bus

    signal launched(Item sourceItem, url coverSource, string uri, bool circular)

    property int launchCount: 0
    property string lastUri: ""
    property url lastCover: ""

    function launch(sourceItem, coverSource, uri, circular) {
        if (!sourceItem || !coverSource || String(coverSource) === "")
            return false
        launchCount += 1
        lastUri = uri || ""
        lastCover = coverSource
        launched(sourceItem, coverSource, lastUri, circular === true)
        return true
    }
}
