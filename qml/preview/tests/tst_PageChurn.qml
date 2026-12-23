import QtQuick
import QtTest
import Velo.Backend as Backend
import "../../theme"
import "../../components/library"
import "../../components/glass"

// Leaving Inicio with music on takes its moving shaders away mid-flight. A UniformAnimator once
// crashed inside Qt there (QQuickUniformAnimatorJob): this churns the page and the lamp as they move.
TestCase {
    id: test
    name: "PageChurn"
    when: windowShown
    visible: true
    width: 1100
    height: 680
    Component { id: home; HomePage {} }
    Component { id: lamp; StageLight {} }
    Component { id: lava; LavaLamp {} }
    function initTestCase() {
        Theme.performanceMode = false
        Theme.reduceMotion = false
        Theme.windowVisible = true
        Theme.windowFocused = true
        Theme.playing = true
        Backend.Player.hasSession = true
        Backend.Player.isPlaying = true
        Backend.Visualizer.running = true
    }
    function test_moving_shaders_can_go_away() {
        for (let i = 0; i < 40; ++i) {
            const items = [home, lamp, lava].map(c => c.createObject(test, { width: test.width, height: test.height }))
            for (const item of items) verify(item !== null)
            wait(i % 4 * 17)
            for (const item of items) item.destroy()
            wait(i % 3 * 5)
        }
    }
}
