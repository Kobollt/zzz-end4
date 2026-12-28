import QtQuick

// A framed bar reserves its own edge while the three frame-margin surfaces
// reserve the other edges. Layer-shell compositors can inset the bar by the
// side reservations. Reclaim those ends so the whole bar is one background,
// not three independently blurred translucent surfaces.
QtObject {
    required property bool framed
    required property real thickness
    required property real panelSpan
    required property real screenSpan

    readonly property real expansion: framed ? Math.max(1, Math.min(32, thickness)) : 0
    // Keep icons in their original reserved-area positions. Measure the actual
    // granted span rather than assuming that a compositor applied the margins.
    readonly property real contentEndInset: framed && screenSpan > 0
        ? Math.max(0, (panelSpan - screenSpan) / 2 + expansion)
        : 0
}
