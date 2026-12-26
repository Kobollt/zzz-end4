pragma Singleton
import QtQml
QtObject {
    function env(name) { return "/fixture" }
    function shellPath(path) { return "/fixture/"+path }
    property var calls: []
    function execDetached(command) { calls = calls.concat([command]) }
}
