import QtQuick
Item {
    property bool running: false
    property var command: []
    property var stdout: null
    signal exited()
}
