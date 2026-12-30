import QtQuick

// No PAM conversation or fingerprint device action. A generic device presence
// or finger-needed property is not evidence that a verification was requested.
QtObject {
    id: state
    property bool suppressed: false
    property bool waiting: false
    readonly property bool showing: !suppressed && (waiting || linger.running)
    function clear() {
        expiry.stop()
        waiting = false
    }
    function update(line) {
        if (suppressed) return
        // gdbus monitor --dest net.reactivated.Fprint only reports this name.
        // Anchor to the actual interface, member and numbered device path;
        // payload text containing a method name must not create a notice.
        if (/^\/net\/reactivated\/Fprint\/Device\/[0-9]+:\s+net\.reactivated\.Fprint\.Device\.VerifyStatus\s+\(/.test(line)
                || /(?:does not have an owner|has no owner|no owner)/.test(line)
                || /'finger-needed': <false>/.test(line)) {
            clear()
        } else if (/^\/net\/reactivated\/Fprint\/Device\/[0-9]+:\s+net\.reactivated\.Fprint\.Device\.VerifyFingerSelected\s+\(/.test(line)) {
            waiting = true
            expiry.restart()
        }
    }
    property Timer expiry: Timer { interval: 30000; onTriggered: state.clear() }
    property Timer linger: Timer { interval: 150 }
    onWaitingChanged: {
        if (waiting || suppressed) linger.stop()
        else linger.restart()
    }
    onSuppressedChanged: {
        if (suppressed) {
            clear()
            linger.stop()
        }
    }
}
