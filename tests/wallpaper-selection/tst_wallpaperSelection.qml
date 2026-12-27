import QtQuick
import QtTest
import "../../services"

TestCase {
    name: "WallpaperSelectionState"
    WallpaperSelectionState { id: state; confirmationTimeout: 40 }
    function init() {
        state.configuredPath = "/test/first.png"
        state.confirmedPath = ""
        state.previewPath = ""
    }
    function test_own_confirmation_is_transient() {
        state.previewPath = "/test/preview.png"
        state.confirm("/test/second.png")
        compare(state.effectivePath, "/test/second.png")
        compare(state.previewPath, "")
        state.configuredPath = "/test/second.png"
        compare(state.confirmedPath, "")
        compare(state.effectivePath, "/test/second.png")
        state.configuredPath = "/test/third.png"
        compare(state.effectivePath, "/test/third.png")
    }
    function test_external_update_wins_even_during_preview() {
        state.confirm("/test/second.png")
        state.previewPath = "/test/hover.png"
        state.configuredPath = "/test/external.png"
        compare(state.confirmedPath, "")
        compare(state.previewPath, "")
        compare(state.effectivePath, "/test/external.png")
    }
    function test_timeout_recovers_from_failed_switch() {
        state.confirm("/test/missing.png")
        tryCompare(state, "confirmedPath", "", 500)
        compare(state.effectivePath, "/test/first.png")
    }
    function test_confirm_current_is_noop() {
        state.confirm("/test/first.png")
        compare(state.confirmedPath, "")
        compare(state.effectivePath, "/test/first.png")
    }
    function test_preview_does_not_change_config() {
        state.previewPath="/test/preview.png"
        compare(state.effectivePath, "/test/preview.png")
        compare(state.configuredPath, "/test/first.png")
        state.previewPath=""
        compare(state.effectivePath, "/test/first.png")
    }
}
