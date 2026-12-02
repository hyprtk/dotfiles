// Desktop-widget zoom for a smaller screen (PiP/PBP, a resolution switch).
//
// Widget positions and sizes are authored on the *reference* geometry — the
// largest size each output has been seen at, remembered in
// ~/.cache/hyprtk-bar-qt/widgets-area.json. On a smaller screen every widget is
// drawn zoomed by `ratio` and its offset is mapped through `travelMap`, so the
// desktop reads as the same layout at a smaller scale. The stored config is
// never touched: switching back is automatic.
pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

Singleton {
    id: root

    readonly property string home: Quickshell.env("HOME") || ""
    readonly property string areaPath: root.home + "/.cache/hyprtk-bar-qt/widgets-area.json"

    // output -> {w, h}: the largest geometry seen since it was last cleared.
    property var areas: ({})

    FileView {
        id: areaFile
        path: root.areaPath
        watchChanges: true
        // Read synchronously so the widgets are created at the right zoom.
        blockLoading: true
        printErrors: false
        onLoaded: root._parse()
        onTextChanged: root._parse()
        onFileChanged: reload()
    }
    Component.onCompleted: root._parse()

    function _parse() {
        try {
            root.areas = JSON.parse(areaFile.text()) || ({});
        } catch (e) {
            root.areas = ({});
        }
    }

    // The remembered full-size geometry for an output, or null.
    function referenceFor(name) {
        const r = root.areas[name];
        return (r && r.w > 0 && r.h > 0) ? r : null;
    }

    // Uniform zoom: 1 on (or above) the reference geometry, smaller on a
    // smaller screen. Clamped so a bogus geometry cannot collapse the widgets.
    function ratioFor(name, w, h) {
        const r = root.referenceFor(name);
        if (!r || !(w > 0) || !(h > 0))
            return 1;
        return Math.max(0.25, Math.min(1, w / r.w, h / r.h));
    }

    // Keep *offset*'s share of the room it had. Offsets are relative to the
    // usable-area origin; a widget flush against the far edge stays flush, one
    // at the origin stays put, anything between keeps its relative place.
    function travelMap(offset, boxOld, boxNew, usableOld, usableNew) {
        const tOld = Math.max(1, usableOld - boxOld);
        const tNew = Math.max(1, usableNew - boxNew);
        const frac = Math.min(1, Math.max(0, offset / tOld));
        return Math.round(frac * tNew);
    }
}
