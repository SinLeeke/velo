import QtQuick

// Thin alias of the unified TrackMenu component for album / playlist / artist cards & headers.
// Preserves the MediaMenu type name and property API for every existing caller (including Profile).
TrackMenu {
    id: menu
    objectName: "mediaContextMenu"
}
