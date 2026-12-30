import QtQuick
import QtTest
import "../../modules/ii/polkit"

TestCase {
    name: "PassiveFingerprintNotice"
    FingerprintNoticeState { id: state }
    readonly property string selected: "/net/reactivated/Fprint/Device/0: net.reactivated.Fprint.Device.VerifyFingerSelected ('right-index-finger',)"
    readonly property string status: "/net/reactivated/Fprint/Device/0: net.reactivated.Fprint.Device.VerifyStatus ('verify-match', true)"
    function init() { state.suppressed = true; state.suppressed = false }
    function test_genericAndSpoofedIgnored() {
        state.update("/net/reactivated/Fprint/Device/0: net.reactivated.Fprint.Device: PropertiesChanged ({'finger-needed': <true>})")
        state.update("/elsewhere: net.reactivated.Fprint.Device.VerifyFingerSelected ('right-index-finger',)")
        state.update("unrelated payload: " + selected)
        state.update("/net/reactivated/Fprint/Device/0: net.reactivated.Fprint.Device.EnrollStatus ('enroll-stage-passed', false)")
        verify(!state.showing)
    }
    function test_verificationAndStatus() {
        state.update(selected); compare(state.waiting, true); compare(state.showing, true)
        state.update(status); compare(state.waiting, false); compare(state.showing, true)
        tryCompare(state, "showing", false)
    }
    function test_lockOrPolkitClears() {
        state.update(selected); compare(state.waiting, true)
        state.suppressed = true; compare(state.showing, false); compare(state.waiting, false)
        state.update(selected); compare(state.waiting, false)
        state.suppressed = false; compare(state.showing, false)
        state.update(selected); compare(state.waiting, true)
    }
    function test_ownerLossAndExit() {
        state.update(selected); state.update("The name net.reactivated.Fprint does not have an owner")
        compare(state.waiting, false)
        state.update(selected); state.clear(); compare(state.waiting, false)
    }
}
