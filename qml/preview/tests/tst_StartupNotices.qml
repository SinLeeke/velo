import QtQuick
import QtTest
import Velo.Backend as Backend
import "../../theme"
import "../../views" as Views
import "../../components/library"

// Startup: the account is restored at once and the audio takes a few seconds to connect. While it
// connects (or reconnects) nothing asks the user to authorize anything.
TestCase {
    id: test
    name: "StartupNotices"
    when: windowShown
    visible: true
    width: 1440
    height: 760
    Component { id: libraryComponent; Views.Library { width: test.width; height: test.height } }
    Component { id: barComponent; LibraryPlayerBar { width: test.width; height: Theme.size.playerBar } }

    function init() {
        Theme.reduceMotion = true
        Backend.Account.signedIn = true
        Backend.Account.isPremium = true
        Backend.Account.audioReady = false
        Backend.Account.audioNeedsLogin = false
        Backend.Player.hasSession = false
        Backend.Player.canControl = false
    }
    function cleanup() {
        Theme.reduceMotion = false
        Backend.Account.audioNeedsLogin = false
        Backend.Account.audioReady = true
        Backend.Player.hasSession = true
        Backend.Player.canControl = true
    }

    function test_nothing_is_offered_while_the_audio_connects() {
        const lib = createTemporaryObject(libraryComponent, test)
        verify(lib)
        verify(!findChild(lib, "audioSetupNotice").active)
        const bar = createTemporaryObject(barComponent, test)
        const play = findChild(bar, "playerBarPlay")
        verify(!play.enabled)
        verify(!hasText(bar, "Activar la reproducción en Velo"))
        verify(!hasText(bar, "Inicia sesión para escuchar"))
        verify(hasText(bar, "Conectando…"))
    }

    function test_the_offer_appears_when_the_user_has_to_authorize() {
        Backend.Account.audioNeedsLogin = true
        const lib = createTemporaryObject(libraryComponent, test)
        verify(findChild(lib, "audioSetupNotice").active)
        const bar = createTemporaryObject(barComponent, test)
        verify(findChild(bar, "playerBarPlay").enabled)
        verify(hasText(bar, "Activar la reproducción en Velo"))
        verify(!hasText(bar, "Conectando…"))
    }

    function hasText(item, text) {
        if (item.text === text && item.visible !== false) return true
        const children = item.children || []
        for (let i = 0; i < children.length; ++i)
            if (hasText(children[i], text)) return true
        return item.contentItem && item.contentItem !== item ? hasText(item.contentItem, text) : false
    }
}
