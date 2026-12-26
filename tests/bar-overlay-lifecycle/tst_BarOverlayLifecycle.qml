import QtQuick
import QtTest

Item {
    id: fixture
    width: 900; height: 600
    property var primary: ({name:"Primary"})
    property var secondary: ({name:"Secondary"})
    property alias stateObject: state
    property alias configObject: config
    property alias appearanceObject: appearance
    QtObject {
        id: config
        property QtObject options: QtObject {
            property QtObject bar: QtObject {
                property int cornerStyle: 0
                property QtObject autoHide: QtObject { property bool enable: false; property bool pushWindows: true }
            }
            property QtObject hyprland: QtObject {
                property QtObject general: QtObject { property int gapsOut: 5 }
            }
        }
    }
    QtObject {
        id: appearance
        property QtObject sizes: QtObject { property int baseBarHeight: 40; property int baseVerticalBarWidth: 42; property int hyprlandGapsOut: 5 }
    }
    MockGlobal { id: state }
    DockOverlayMotion { id: options; reducedMotion: true }
    DockOverlayMotion { id: launchpad; variant: "more"; reducedMotion: true }
    Component { id: horizontal; MockHorizontal { globalStates:fixture.stateObject; config:fixture.configObject; appearance:fixture.appearanceObject; screen:fixture.primary } }
    Component { id: vertical; MockVertical { globalStates:fixture.stateObject; config:fixture.configObject; appearance:fixture.appearanceObject; screen:fixture.primary } }
    Loader { id: h; active:state.barOpen; sourceComponent:horizontal }
    Loader { id: v; active:state.barOpen; sourceComponent:vertical }
    MockHorizontal { id: other; globalStates:fixture.stateObject; config:fixture.configObject; appearance:fixture.appearanceObject; screen:fixture.secondary }
    MockNotification { id: notifications }
    TestCase {
        name: "BarOverlayLifecycle"
        when: windowShown
        function init() {
            state.barOpen=true; state.screenLocked=false
            config.options.bar.autoHide.enable=false; config.options.bar.autoHide.pushWindows=true
            options.reducedMotion=true; options.requested=false
            launchpad.reducedMotion=true; launchpad.requested=false
            state.settingsOverlayMotion=options; state.settingsOverlayScreen=fixture.primary
            state.launchpadOverlayMotions=[]
            state.registerLaunchpadOverlay(fixture.primary,launchpad)
            h.item.hover=false; v.item.hover=false
        }
        function test_normal_bar_preserved_and_shutter_sync() {
            const hbar=h.item, vbar=v.item
            compare(hbar.exclusiveZone,40); compare(vbar.exclusiveZone,42)
            options.reducedMotion=false; options.requested=true; options.driver.pause()
            for (const phase of [.2,.49,.5,.75,1,.75,.5,.49,.2,0]) {
                options.progress=phase
                compare(hbar.visualOpacity, phase>=.5?0:1); compare(vbar.visualOpacity,hbar.visualOpacity)
                verify(!hbar.inputEnabled && !vbar.inputEnabled)
                compare(h.item,hbar); compare(v.item,vbar)
                compare(hbar.exclusiveZone,40); compare(vbar.exclusiveZone,42)
                verify(state.barOpen)
                compare(other.visualOpacity,1); verify(other.inputEnabled)
            }
            options.reducedMotion=true; options.requested=false
            verify(hbar.inputEnabled && vbar.inputEnabled)
        }
        function test_autohide_holds_prior_reserve() {
            config.options.bar.autoHide.enable=true
            compare(h.item.exclusiveZone,0); compare(v.item.exclusiveZone,0)
            h.item.hover=true; v.item.hover=true
            compare(h.item.exclusiveZone,40); compare(v.item.exclusiveZone,42)
            launchpad.requested=true
            h.item.hover=false; v.item.hover=false
            compare(h.item.exclusiveZone,40); compare(v.item.exclusiveZone,42)
            options.requested=true; launchpad.requested=false
            compare(h.item.exclusiveZone,40); compare(v.item.exclusiveZone,42)
            options.requested=false
            compare(h.item.exclusiveZone,0); compare(v.item.exclusiveZone,0)
            launchpad.requested=true
            h.item.hover=true; v.item.hover=true
            compare(h.item.exclusiveZone,0); compare(v.item.exclusiveZone,0)
            launchpad.requested=false
            compare(h.item.exclusiveZone,40); compare(v.item.exclusiveZone,42)
            config.options.bar.autoHide.pushWindows=false
            compare(h.item.exclusiveZone,0); compare(v.item.exclusiveZone,0)
        }
        function test_explicit_closed_lock_and_unregister() {
            state.barOpen=false; options.requested=true; options.requested=false
            compare(h.item,null); compare(v.item,null); verify(!state.barOpen)
            launchpad.requested=true; state.barOpen=true
            verify(h.item && v.item); compare(h.item.visualOpacity,0)
            const hbar=h.item, vbar=v.item
            state.screenLocked=true; compare(h.item,hbar); compare(v.item,vbar)
            verify(!hbar.inputEnabled && !vbar.inputEnabled)
            compare(hbar.visualOpacity,0); compare(vbar.visualOpacity,0)
            verify(state.barOpen); state.screenLocked=false; compare(h.item,hbar); compare(v.item,vbar)
            state.unregisterLaunchpadOverlay(launchpad)
            compare(h.item.visualOpacity,1); verify(h.item.inputEnabled)
            compare(other.visualOpacity,1)
        }
        function test_notification_loader_adopts_size() {
            notifications.unread=0; notifications.silent=false
            verify(!notifications.loaded && !notifications.shown)
            for (let i=0;i<20;++i) {
                notifications.unread=2
                tryVerify(()=>notifications.item!==null)
                compare(notifications.loadedHeight,notifications.item.implicitHeight)
                compare(notifications.loadedWidth,notifications.item.implicitWidth)
                notifications.unread=0
                tryCompare(notifications,"item",null)
                verify(!notifications.shown)
            }
            notifications.silent=true
            tryVerify(()=>notifications.item!==null)
        }
    }
}
