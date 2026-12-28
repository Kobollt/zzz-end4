import QtQuick
import QtTest
import "../../modules/ii/dock" as Dock

Item {
    Dock.DockVisibility { id: policy }
    TestCase {
        name: "DockVisibility"
        function window(workspace, floating, fullscreen, mapped) {
            return { workspace: { id: workspace }, floating: floating, fullscreen: fullscreen ?? 0, mapped: mapped ?? true }
        }
        function init() {
            policy.monitor = { name: "fixture-a", activeWorkspace: { id: 7 } }
            policy.workspaceById = ({ 7: { windows: 0, hasfullscreen: false }, 8: { windows: 0, hasfullscreen: false } })
            policy.clients = []
            policy.screenLocked = false
            policy.dockEnabled = true
            policy.launchpadOpen = false
            policy.wallpaperSelectorOpen = false
            policy.snapshotReady = true
            policy.compositorFullscreen = false
        }
        function test_float_and_tiled() {
            verify(policy.visible)
            policy.workspaceById = ({ 7: { windows: 2, hasfullscreen: false } })
            policy.clients = [window(7,true),window(7,true)]
            verify(policy.visible)
            policy.clients = [window(7,true),window(7,false)]
            verify(!policy.visible)
            policy.clients = [window(7,true)]
            verify(policy.visible)
            policy.clients = [window(7,false,0,false),window(7,true)]
            verify(policy.visible)
        }
        function test_fullscreen_even_floating() {
            policy.clients = [window(7,true,2)]
            verify(!policy.visible)
            policy.clients = [window(7,true,1)]
            verify(!policy.visible)
            policy.clients = [window(7,true,0)]
            policy.workspaceById = ({ 7: { windows: 1, hasfullscreen: true } })
            verify(!policy.visible)
            policy.workspaceById = ({ 7: { windows: 1, hasfullscreen: false } })
            verify(policy.visible)
        }
        function test_screen_workspace_isolation() {
            policy.clients = [window(8,false),window(8,true,2),window(7,true)]
            verify(policy.visible)
            policy.monitor = { name:"fixture-b", activeWorkspace:{id:8} }
            verify(!policy.visible)
            policy.monitor = null
            verify(policy.visible)
        }
        function test_niri_normalized_snapshot() {
            policy.monitor = null
            policy.workspaceId = 7
            policy.snapshotReady = false
            verify(!policy.visible)
            policy.snapshotReady = true
            policy.clients = [{workspaceId: 7, floating: false}]
            verify(!policy.visible)
            policy.clients = [{workspaceId: 7, floating: true}]
            verify(policy.visible)
            policy.clients = [{workspaceId: 8, floating: false}, {workspaceId: 7, floating: true}]
            verify(policy.visible)
            policy.clients = [{workspaceId: 7, floating: true, fullscreen: 1}]
            verify(!policy.visible)
            policy.clients = [{workspaceId: 7, floating: true, fullscreen: 0}]
            policy.compositorFullscreen = true
            verify(!policy.visible)
            policy.compositorFullscreen = false
            verify(policy.visible)
            policy.workspaceId = Qt.binding(() => policy.monitor?.activeWorkspace?.id)
        }
        function test_overlay_lock_and_user_disable() {
            policy.clients = [window(7,true)]
            verify(policy.visible)
            policy.launchpadOpen = true; verify(!policy.visible)
            policy.launchpadOpen = false; verify(policy.visible)
            policy.wallpaperSelectorOpen = true; verify(!policy.visible)
            policy.wallpaperSelectorOpen = false; verify(policy.visible)
            policy.screenLocked = true; verify(!policy.visible)
            policy.screenLocked = false; verify(policy.visible)
            policy.dockEnabled = false; verify(!policy.visible)
        }
    }
}
