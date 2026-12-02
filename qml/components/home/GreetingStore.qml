pragma Singleton
import QtQuick

// Time-of-day greeting state for Home (Inicio).
// Keeps the chosen phrase stable within the active local time slot and avoids repeating the
// previous phrase when entering a new slot. All user-visible strings use qsTr().
QtObject {
    id: store

    property string slotKey: ""
    property string slot: "morning"
    property int dawnVariant: -1
    property string phrase: ""
    property string lastPhrase: ""

    function slotOf(hour) {
        if (hour < 5) return "dawn"
        if (hour < 12) return "morning"
        if (hour < 20) return "afternoon"
        return "night"
    }

    function phrasesFor(date) {
        const d = date || new Date()
        const s = slotOf(d.getHours())
        const day = d.getDay()
        if (s === "dawn") {
            return [
                qsTr("A esta hora el volumen bajo suena mejor."),
                qsTr("Nadie te va a juzgar por esa canción."),
                qsTr("Una más y a dormir. Eso dijiste hace tres."),
                qsTr("La ciudad duerme y tú eliges el disco."),
                qsTr("Los audífonos ya saben qué hora es.")
            ]
        }
        if (s === "morning") {
            const list = [
                qsTr("Pon algo que te despierte antes que el café."),
                qsTr("Ducha, café y una canción para cantar mal."),
                qsTr("Arranca suave o a todo volumen, tú decides."),
                qsTr("La primera canción del día se elige con calma.")
            ]
            if (day === 1)
                list.push(qsTr("Que la música haga la mitad del trabajo."))
            return list
        }
        if (s === "afternoon") {
            return [
                qsTr("Hora de esa playlist que dejaste a medias."),
                qsTr("Si la tarde se pone lenta, sube el tempo."),
                qsTr("Ese disco que guardaste hace semanas sigue esperando."),
                qsTr("Buen momento para algo que nunca escuchaste."),
                qsTr("Algo para acompañar lo que queda del día.")
            ]
        }
        const nightList = [
            qsTr("Baja las luces y deja que suene."),
            qsTr("La noche pide discos completos."),
            qsTr("Lo que no alcanzaste a escuchar en el día, ahora."),
            qsTr("Si hay planes, hay previa. Si no, también.")
        ]
        if (day === 5)
            nightList.push(qsTr("Sube el volumen sin culpa."))
        return nightList
    }

    function titleFor(slotName, variant, displayName) {
        const name = String(displayName || "").trim()
        if (slotName === "dawn") {
            if (variant === 1)
                return name !== "" ? qsTr("¿Todavía en pie, %1?").arg(name) : qsTr("¿Todavía en pie?")
            return name !== "" ? qsTr("¿Madrugando, %1?").arg(name) : qsTr("¿Madrugando?")
        }
        if (slotName === "morning")
            return name !== "" ? qsTr("Buenos días, %1").arg(name) : qsTr("Buenos días")
        if (slotName === "afternoon")
            return name !== "" ? qsTr("Buenas tardes, %1").arg(name) : qsTr("Buenas tardes")
        return name !== "" ? qsTr("Buenas noches, %1").arg(name) : qsTr("Buenas noches")
    }

    function refresh(date, randomFn) {
        const d = date || new Date()
        const s = slotOf(d.getHours())
        const key = d.getFullYear() + "-" + d.getMonth() + "-" + d.getDate() + ":" + s + ":" + d.getDay()
        if (key === slotKey && phrase !== "")
            return
        if (phrase !== "")
            lastPhrase = phrase
        slotKey = key
        slot = s
        if (s === "dawn")
            dawnVariant = (dawnVariant + 1) % 2
        const pool = phrasesFor(d)
        const candidates = pool.length > 1 ? pool.filter(p => p !== lastPhrase) : pool
        const unit = typeof randomFn === "function" ? randomFn() : Math.random()
        const clamped = Math.max(0, Math.min(0.999999, isFinite(unit) ? unit : 0))
        phrase = candidates[Math.floor(clamped * candidates.length)]
    }

    function reset() {
        slotKey = ""
        slot = "morning"
        dawnVariant = -1
        phrase = ""
        lastPhrase = ""
    }
}
