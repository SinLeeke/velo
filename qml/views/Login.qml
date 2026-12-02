import QtQuick
import QtQuick.Shapes
import QtQuick.Controls.Basic
import QtQuick.Controls.impl
import QtQuick.Effects
import Velo.Backend as Backend
import "../theme"
import "../components/library"
import "../components"
import "../components/settings"

Rectangle {
    id: root
    color: Theme.bg
    Accessible.role: Accessible.Pane
    Accessible.name: qsTr("Iniciar sesión en Velo")
    property string errorMessage: ""
    property bool celebrating: false
    signal successFinished()
    property bool pendingSignIn: false
    property bool appeared: false
    readonly property bool waiting: Backend.Account.busy && !Backend.Account.signedIn
    readonly property var window: root.Window.window
    readonly property bool effectsAllowed: visible && Theme.interactionAllowed && Theme.motion.scale > 0
        && (!window || (window.visibility !== Window.Minimized && window.visibility !== Window.Hidden
            && (window.active || !Theme.pauseEffectsInBackground)))

    // Main conserva el gate entre creaciones del Loader: una sola entrada por apertura.
    function reveal(firstAppearance) {
        if (appeared) return
        appeared = true
        if (firstAppearance) { unfold(); logoIn.begin(); titleIn.begin(); textIn.begin(); actionsIn.begin(); disclaimerIn.begin() }
        focusSignIn()
    }
    // Enter signs in from the start: the only action holds the focus (no ring until the
    // keyboard is used: OtherFocusReason is not visualFocus). Also when the wait ends.
    function focusSignIn() {
        if (loginButton.visible) loginButton.forceActiveFocus(Qt.OtherFocusReason)
    }
    onWaitingChanged: if (!waiting) Qt.callLater(focusSignIn)
    function signIn() {
        if (waiting || celebrating) return
        toast.dismiss()
        Backend.Account.signIn()
    }
    function celebrate() {
        if (celebrating) return
        celebrating = true; toast.dismiss()
        if (effectsAllowed) success.start()
        else Qt.callLater(() => root.successFinished())
    }
    onEffectsAllowedChanged: if (!effectsAllowed) {
        if (!appeared) return
        shake.stop(); shakeLayer.x = 0
        if (celebrating && success.running) { success.stop(); Qt.callLater(() => root.successFinished()) }
    }
    Connections {
        target: Backend.Account
        // What failed, in the backend's words, and a way to try again right there.
        function onSignInFailed(reason) {
            root.errorMessage = reason; toast.show(reason, qsTr("Volver a intentar"), "error")
            shake.stop(); shakeLayer.x = 0
            if (root.effectsAllowed) shake.start()
        }
        function onAudioFailed(reason) { toast.show(reason, "", "error") }
        function onBusyChanged() { if (Backend.Account.busy) { toast.dismiss(); root.errorMessage = "" } }
    }
    Toast { id: toast; objectName: "loginToast"; onActionRequested: root.signIn() }

    // P5a: soft living background. Two accent lights (radial, peak Theme.p5a.lightAlpha so the
    // text keeps >= 4.6:1 over them) drift slowly on the render thread. Ambient: only while the
    // window is shown and focused, motion is allowed and the sign-in is not finishing; they stop
    // where they are (no reset) and resume from there.
    readonly property bool ambient: effectsAllowed && Theme.windowFocused && !celebrating
    component Light: Shape {
        id: light
        property real driftX: 0
        property real driftY: 0
        property int phase: 0
        width: Theme.p5a.lightSize; height: width
        ShapePath {
            strokeWidth: -1
            fillGradient: RadialGradient {
                centerX: light.width / 2; centerY: light.height / 2; centerRadius: light.width / 2
                focalX: centerX; focalY: centerY
                GradientStop { position: 0; color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, Theme.p5a.lightAlpha) }
                GradientStop { position: 0.5; color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, Theme.p5a.lightAlpha * 0.4) }
                GradientStop { position: 1; color: Qt.rgba(Theme.accent.r, Theme.accent.g, Theme.accent.b, 0) }
            }
            PathLine { x: light.width; y: 0 }
            PathLine { x: light.width; y: light.height }
            PathLine { x: 0; y: light.height }
            PathLine { x: 0; y: 0 }
        }
        SequentialAnimation {
            objectName: "loginLightDrift"
            running: root.ambient
            loops: Animation.Infinite
            ParallelAnimation {
                XAnimator { target: light; to: light.homeX0 + light.driftX; duration: Theme.p5a.lightLeg; easing.type: Easing.InOutSine }
                YAnimator { target: light; to: light.homeY0 + light.driftY; duration: Theme.p5a.lightLeg; easing.type: Easing.InOutSine }
            }
            ParallelAnimation {
                XAnimator { target: light; to: light.homeX0; duration: Theme.p5a.lightLeg; easing.type: Easing.InOutSine }
                YAnimator { target: light; to: light.homeY0; duration: Theme.p5a.lightLeg; easing.type: Easing.InOutSine }
            }
        }
        property real homeX0: 0
        property real homeY0: 0
        x: homeX0; y: homeY0
    }
    Item {
        id: lights
        objectName: "loginLights"
        anchors.fill: parent
        clip: true
        readonly property bool running: root.ambient
        Light {
            homeX0: -width * 0.35; homeY0: -height * 0.3
            driftX: root.width * 0.12; driftY: root.height * 0.10
        }
        Light {
            homeX0: root.width - width * 0.6; homeY0: root.height - height * 0.55
            driftX: -root.width * 0.10; driftY: -root.height * 0.12
        }
    }

    // P5a: the new mark (02 Pliegue Glass, icons/velo.svg) unfolds once on the first appearance:
    // the band settles in, then the fold flips down from its hinge (3D rotation about x). Brand
    // colours are the SVG's own. Reducir movimiento: a fade; Modo rendimiento: already there.
    function unfold() {
        if (!effectsAllowed || Theme.motion.scale === 0) {
            if (Theme.p5a.logoFade > 0) { logoMark.opacity = 0; logoFadeIn.restart() }
            return
        }
        band.opacity = 0; flap.opacity = 0; flapTurn.angle = -100; bandShift.y = 14
        unfoldAnim.restart()
    }
    OpacityAnimator { id: logoFadeIn; target: logoMark; from: 0; to: 1; duration: Math.max(1, Theme.p5a.logoFade); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut }
    SequentialAnimation {
        id: unfoldAnim
        ParallelAnimation {
            OpacityAnimator { target: band; from: 0; to: 1; duration: Math.max(1, Theme.p5a.logoUnfold * 0.45); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut }
            NumberAnimation { target: bandShift; property: "y"; to: 0; duration: Theme.p5a.logoUnfold * 0.6; easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.npEase }
            SequentialAnimation {
                PauseAnimation { duration: Theme.p5a.logoUnfold * 0.3 }
                ParallelAnimation {
                    OpacityAnimator { target: flap; from: 0; to: 1; duration: Math.max(1, Theme.p5a.logoUnfold * 0.2) }
                    SpringAnimation { target: flapTurn; property: "angle"; to: 0; spring: 3.2; damping: 0.32; epsilon: 0.2 }
                }
            }
        }
    }
    onAmbientChanged: if (!effectsAllowed && unfoldAnim.running) { unfoldAnim.stop(); band.opacity = 1; flap.opacity = 1; flapTurn.angle = 0; bandShift.y = 0 }
    Item {
        id: shakeLayer
        width: parent.width; height: parent.height
    Flickable {
        id: viewport
        x: Theme.space.gutter; y: Theme.size.titleBar
        width: parent.width - 2 * x; height: parent.height - y
        // El aviso va al pie: el formulario se centra en el espacio que queda sobre él y,
        // en ventanas chicas, el contenido crece y se desplaza en vez de taparse.
        readonly property real footerBlock: disclaimer.height + Theme.space.xl + Theme.space.lg
        contentWidth: width
        contentHeight: Math.max(height, form.height + footerBlock + Theme.space.gutter)
        clip: true; boundsBehavior: Flickable.StopAtBounds
        ScrollBar.vertical: LibraryScrollBar {}
        Column {
            id: form
            width: Math.min(Theme.login.formWidth, viewport.width)
            x: (viewport.width - width) / 2
            y: Math.max(Theme.space.gutter, (viewport.height - viewport.footerBlock - height) / 2)
            spacing: Theme.space.xl
            // Logo de Velo protagonista: el disco festoneado de la app (mismo lenguaje que el
            // botón de reproducir) con la marca teñida al rasterizar, y un halo SDF quieto.
            Column {
                id: brand
                width: parent.width; spacing: Theme.space.lg
                transform: Translate { id: logoShift }
                Item {
                    id: logoMark
                    objectName: "veloLogo"
                    anchors.horizontalCenter: parent.horizontalCenter
                    width: Theme.login.heroMark; height: width
                    Accessible.role: Accessible.Graphic
                    Accessible.name: qsTr("Logo de Velo")
                    // The SVG's 256-unit box, scaled to the hero size (CurveRenderer stays crisp).
                    Item {
                        width: 256; height: 256
                        transformOrigin: Item.TopLeft
                        scale: logoMark.width / 256
                        Shape {
                            id: band
                            anchors.fill: parent
                            preferredRendererType: Shape.CurveRenderer
                            transform: Translate { id: bandShift }
                            ShapePath {
                                strokeWidth: -1; fillColor: "#376BD1"; fillRule: ShapePath.OddEvenFill
                                PathSvg { path: "M47 174 V123 C47 94 60 76 89 65 L208 22 V70 C208 97 195 113 169 123 Z" }
                            }
                        }
                        Shape {
                            id: flap
                            anchors.fill: parent
                            preferredRendererType: Shape.CurveRenderer
                            // Hinge on the fold's top edge (y 158 in the SVG).
                            transform: Rotation { id: flapTurn; origin.x: 126; origin.y: 158; axis { x: 1; y: 0; z: 0 } angle: 0 }
                            ShapePath {
                                strokeWidth: -1; fillColor: "#659DCF"; fillRule: ShapePath.OddEvenFill
                                PathSvg { path: "M69 182 L126 158 L182 178 Q195 183 195 198 V231 Z" }
                            }
                        }
                    }
                }
                LibraryLabel {
                    width: parent.width; horizontalAlignment: Text.AlignHCenter
                    text: qsTr("Velo"); font.pixelSize: Theme.type.hero; font.weight: Theme.type.heavy
                    font.letterSpacing: Theme.type.tracking(Theme.type.hero)
                }
            }
            LibraryLabel {
                id: title
                width: parent.width; horizontalAlignment: Text.AlignHCenter
                text: qsTr("Tu música merece su espacio.")
                font.pixelSize: Theme.type.heading; font.weight: Theme.type.semibold
                font.letterSpacing: Theme.type.tracking(Theme.type.heading)
                wrapMode: Text.Wrap
                transform: Translate { id: titleShift }
            }
            LibraryLabel {
                id: explanation
                width: parent.width; horizontalAlignment: Text.AlignHCenter
                text: qsTr("Se abrirá Spotify en tu navegador; ahí puedes entrar con tu correo, Google, Apple o Facebook. Para escuchar música necesitas Spotify Premium.")
                color: Theme.textSecondary; wrapMode: Text.Wrap; lineHeight: Theme.type.bodyLineHeight
                transform: Translate { id: textShift }
            }
            Column {
                id: actions
                width: parent.width; spacing: Theme.space.md
                transform: Translate { id: actionsShift }
                // Una sola acción. Sin ícono de marca: el texto basta (la app personal vive en Ajustes).
                Item {
                    width: parent.width; height: Theme.login.buttonHeight
                    visible: !root.waiting
                    Rectangle {
                        id: halo; anchors.fill: parent; radius: Theme.radius.lg
                        color: Theme.accentSoft; opacity: 0; scale: 1
                    }
                    LibraryButton {
                        id: loginButton; objectName: "signInButton"
                        anchors.fill: parent; primary: true
                        text: root.celebrating ? qsTr("Todo listo") : qsTr("Iniciar sesión con Spotify")
                        iconSource: root.celebrating ? Qt.resolvedUrl("../icons/check.svg") : ""
                        onClicked: if (!root.celebrating) root.signIn()
                    }
                }
                // Indicador creado solo durante OAuth; entrada única y luego quieto.
                // No deja un spinner gastando CPU durante los minutos que dure el navegador.
                Loader {
                    width: parent.width; height: item ? item.implicitHeight : 0
                    active: root.waiting; visible: active
                    sourceComponent: Column {
                        id: waitingBody
                        width: actions.width; spacing: Theme.space.md
                        transform: Translate { id: waitingShift }
                        Row {
                            anchors.horizontalCenter: parent.horizontalCenter
                            spacing: Theme.space.md
                            IconImage {
                                anchors.verticalCenter: parent.verticalCenter
                                source: Qt.resolvedUrl("../icons/open_in_new.svg")
                                sourceSize: Qt.size(Theme.icon.lg, Theme.icon.lg); color: Theme.accent
                            }
                            LibraryLabel {
                                anchors.verticalCenter: parent.verticalCenter
                                text: qsTr("Esperando autorización…")
                                font.pixelSize: Theme.type.title; font.weight: Theme.type.semibold
                            }
                        }
                        LibraryLabel {
                            width: parent.width; horizontalAlignment: Text.AlignHCenter
                            text: qsTr("Termina el inicio de sesión en el navegador y vuelve a Velo. Autoriza con la cuenta que quieres usar aquí.")
                            color: Theme.textSecondary; wrapMode: Text.Wrap; lineHeight: Theme.type.bodyLineHeight
                        }
                        LibraryButton {
                            objectName: "cancelSignInButton"
                            anchors.horizontalCenter: parent.horizontalCenter
                            text: qsTr("Cancelar"); iconSource: Qt.resolvedUrl("../icons/close.svg")
                            onClicked: Backend.Account.cancelSignIn()
                        }
                        FirstUseReveal { id: waitingIn; item: waitingBody; shift: waitingShift; effectsAllowed: root.effectsAllowed }
                        Component.onCompleted: waitingIn.begin()
                    }
                }
            }
        }
        // P5a: Veli perched on the action: she waves hello once, thinks while the browser is
        // open and is sad after a failure (then holds still: nothing moves at rest).
        VeliCameo {
            id: loginVeli
            objectName: "loginVeli"
            pixels: Math.max(1, Math.round(Theme.zoomFactor))
            x: form.x + form.width - width + 4 * pixels      // on the button's corner, clear of the text
            y: form.y + actions.y - height + 2 * pixels
            visible: !root.celebrating
            pose: root.errorMessage !== "" ? "sad" : root.waiting ? "think" : ""
        }
        // Aviso de no afiliación: al pie, discreto, nunca encima del formulario.
        LibraryLabel {
            id: disclaimer
            objectName: "loginDisclaimer"
            width: Math.min(Theme.library.readableWidth, viewport.width)
            x: (viewport.width - width) / 2
            y: viewport.contentHeight - height - Theme.space.lg
            horizontalAlignment: Text.AlignHCenter
            text: qsTr("Velo es un proyecto independiente y no está afiliado, asociado ni respaldado por Spotify. Spotify es una marca registrada de Spotify AB.")
            font.pixelSize: Theme.type.caption
            font.letterSpacing: Theme.type.tracking(Theme.type.caption)
            color: Theme.textTertiary; wrapMode: Text.Wrap; lineHeight: Theme.type.bodyLineHeight
            transform: Translate { id: disclaimerShift }
        }
    }
    }
    FirstUseReveal { id: logoIn; item: brand; shift: logoShift; order: 0; effectsAllowed: root.effectsAllowed }
    FirstUseReveal { id: titleIn; item: title; shift: titleShift; order: 1; effectsAllowed: root.effectsAllowed }
    FirstUseReveal { id: textIn; item: explanation; shift: textShift; order: 2; effectsAllowed: root.effectsAllowed }
    FirstUseReveal { id: actionsIn; item: actions; shift: actionsShift; order: 3; effectsAllowed: root.effectsAllowed }
    FirstUseReveal { id: disclaimerIn; item: disclaimer; shift: disclaimerShift; order: 4; effectsAllowed: root.effectsAllowed }
    // Éxito: 180 ms de pulso + 150 ms de salida + SnapshotFade (220 ms): ~550 ms.
    SequentialAnimation {
        id: success
        ParallelAnimation {
            SequentialAnimation {
                ScaleAnimator { target: loginButton; to: Theme.login.successPulse; duration: Theme.motion.instant; easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut }
                ScaleAnimator { target: loginButton; to: 1; duration: Theme.motion.instant; easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut }
            }
            SequentialAnimation {
                ScriptAction { script: halo.opacity = 1 }
                ParallelAnimation {
                    ScaleAnimator { target: halo; to: Theme.login.successPulse; duration: 2 * Theme.motion.instant; easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut }
                    OpacityAnimator { target: halo; to: 0; duration: Math.max(1, 2 * Theme.motion.instant); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut }
                }
            }
        }
        ParallelAnimation {
            OpacityAnimator { target: shakeLayer; to: 0; duration: Math.max(1, Theme.motion.fast); easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut }
            ScaleAnimator { target: shakeLayer; to: Theme.login.exitScale; duration: Theme.motion.fast; easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut }
        }
        onFinished: root.successFinished()
    }
    SequentialAnimation {
        id: shake
        XAnimator { target: shakeLayer; to: -Theme.login.shakeDistance; duration: Theme.motion.shakeStep; easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut }
        XAnimator { target: shakeLayer; to: Theme.login.shakeDistance; duration: Theme.motion.shakeStep; easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut }
        XAnimator { target: shakeLayer; to: -Theme.login.shakeDistance; duration: Theme.motion.shakeStep; easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut }
        XAnimator { target: shakeLayer; to: Theme.login.shakeDistance; duration: Theme.motion.shakeStep; easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut }
        XAnimator { target: shakeLayer; to: -Theme.login.shakeDistance; duration: Theme.motion.shakeStep; easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut }
        XAnimator { target: shakeLayer; to: 0; duration: Theme.motion.shakeStep; easing.type: Easing.Bezier; easing.bezierCurve: Theme.motion.easeOut }
    }
}
