import QtQml
import QtQml.Models

// Reads the first rows of any model as plain objects. The backend's models have no `get()`, so each
// row is held by a tiny object; `changed` comes once per batch of changes.
Instantiator {
    id: reader
    property int limit: 12
    signal changed()
    // make(row, index) → what the caller wants to keep of it; null leaves the row out.
    function map(make) {
        const out = []
        for (let i = 0; i < count && out.length < limit; ++i) {
            const holder = objectAt(i)
            const made = holder ? make(holder.model, i) : null
            if (made) out.push(made)
        }
        return out
    }
    function touch() { Qt.callLater(reader.changed) }
    onCountChanged: touch()
    // The first rows are told at once: the page is laid out with its stage from the start.
    Component.onCompleted: if (count > 0) changed()
    delegate: QtObject {
        required property int index
        required property var model
        // Only what a piece shows wakes the stage.
        readonly property string key: index >= reader.limit ? "" : [model.name, model.title, model.imageUrl, model.uri].join("\n")
        onKeyChanged: reader.touch()
    }
}
