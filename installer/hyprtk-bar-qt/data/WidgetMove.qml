// Desktop-widget move mode (cursor-polling drag).
//
// A Hyprland bind (Super+Shift+left) writes start/stop to a FIFO the
// widget_move.py streamer relays here; while moving we poll the cursor and
// offset the widget under it, persisting its free position on release.
pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "../config"

Singleton {
    id: root

    readonly property string moveBackend:
        Qt.resolvedUrl("../backend/hyprtk_bar_qt/widget_move.py").toString().replace("file://", "")
    readonly property string saveBackend:
        Qt.resolvedUrl("../backend/hyprtk_bar_qt/widgets_layout.py").toString().replace("file://", "")

    property bool moving: false
    property string movingId: ""
    property bool selecting: false
    property real startX: 0
    property real startY: 0
    property int baseX: 0
    property int baseY: 0
    property real curX: 0
    property real curY: 0
    property string status: ""

    // id -> {x, y, w, h} registered by each widget frame.
    property var rects: ({})

    // Boundary: no widget may pass outside the area inset from every screen
    // edge by the bar height + 3px (matches WidgetFrame / WidgetLayout).
    readonly property int boundary: Math.max(0, BarConfig.barHeight + 3)

    // Clamp a widget rect (x, y, w, h) inside the boundary.
    function _clamp(x, y, w, h) {
        const s = Screens.focused();
        const sw = s ? s.width : 0;
        const sh = s ? s.height : 0;
        const b = root.boundary;
        const maxX = Math.max(b, sw - b - w);
        const maxY = Math.max(b, sh - b - h);
        return {
            x: Math.round(Math.min(Math.max(x, b), maxX)),
            y: Math.round(Math.min(Math.max(y, b), maxY))
        };
    }

    // id -> {x, y}: a just-dropped position held until the config reload
    // confirms it. Without this the widget reverts to its old margin for a
    // frame (the async save has not landed yet) — a "boomerang".
    property var committed: ({})

    function setGeometry(id, x, y, w, h) {
        if (!id)
            return;
        const prev = root.rects[id];
        if (prev && prev.x === x && prev.y === y && prev.w === w && prev.h === h)
            return;
        const r = Object.assign({}, root.rects);
        r[id] = { x: x, y: y, w: w, h: h };
        root.rects = r;
    }

    function overFor(id) {
        // NOTE: must not read root.rects here — this is evaluated in the
        // WidgetFrame `moveOver` binding, and rects is written by setGeometry
        // (triggered by effMarginX), which would loop. Clamping happens in
        // _cursor/_beginAt/stop instead.
        if (root.moving && root.movingId === id)
            return {
                x: Math.round(root.baseX + (root.curX - root.startX)),
                y: Math.round(root.baseY + (root.curY - root.startY)),
                w: -1, h: -1
            };
        const c = root.committed[id];
        if (c)
            return { x: c.x, y: c.y, w: -1, h: -1 };
        return null;
    }

    function hitTest(cx, cy) {
        for (const id in root.rects) {
            const r = root.rects[id];
            if (cx >= r.x && cx <= r.x + r.w && cy >= r.y && cy <= r.y + r.h)
                return id;
        }
        return "";
    }

    function start() {
        if (root.moving)
            return;
        root.selecting = true;
        cursorProc.running = true;
    }
    function _beginAt(cx, cy) {
        const id = root.hitTest(cx, cy);
        root.selecting = false;
        if (!id) {
            root.status = "No widget under cursor";
            return;
        }
        root.movingId = id;
        const r = root.rects[id];
        root.baseX = r.x;
        root.baseY = r.y;
        root.startX = cx;
        root.startY = cy;
        root.curX = cx;
        root.curY = cy;
        root.moving = true;
        root.status = "Moving " + id;
    }
    // Positions in the config are authored on the output's full-size geometry;
    // on a smaller (PiP) screen the widgets are drawn zoomed and their offsets
    // mapped, so a drop has to be converted back before it is stored, or the
    // layout would come back in the small screen's coordinate space.
    function _refFor(name) {
        return WidgetScale.referenceFor(name);
    }
    // Display offset -> authored offset. The box is drawn at `k` of its authored
    // size, so the authored box is box/k (not box scaled by the axis ratio: the
    // zoom is uniform even when only one axis of the screen changed).
    function _toRef(v, box, area, refArea) {
        const s = Screens.focused();
        if (!s || !refArea || !area || area <= 0)
            return v;
        const k = WidgetScale.ratioFor(s.name, s.width, s.height);
        if (k >= 0.999)
            return v;
        const b = root.boundary;
        const tDisp = Math.max(1, area - 2 * b - box);
        const tRef = Math.max(1, refArea - 2 * b - box / k);
        const frac = Math.min(1, Math.max(0, (v - b) / tDisp));
        return Math.round(b + frac * tRef);
    }

    function stop() {
        if (!root.moving) {
            root.selecting = false;
            return;
        }
        const id = root.movingId;
        const r = root.rects[id];
        const cl = root._clamp(root.baseX + (root.curX - root.startX),
                               root.baseY + (root.curY - root.startY),
                               r ? r.w : 0, r ? r.h : 0);
        const s = Screens.focused();
        const sw = s ? s.width : 0;
        const sh = s ? s.height : 0;
        const w = r ? r.w : 0;
        const h = r ? r.h : 0;
        const ref = s ? root._refFor(s.name) : null;
        // A snapped member moves with its group, so the un-map uses the group's
        // room (a full-height column has almost none: it stays at the top).
        const over = WidgetLayout.forId(id);
        const boxW = (over && over.gw > 0) ? over.gw : w;
        const boxH = (over && over.gh > 0) ? over.gh : h;
        // Back to the authored (reference) space before persisting.
        const x = root._toRef(cl.x, boxW, sw, ref ? ref.w : 0);
        const y = root._toRef(cl.y, boxH, sh, ref ? ref.h : 0);
        // A drop against the right/bottom edge is recorded as an anchor, so the
        // layout follows that edge when an output changes size (PiP, a mode
        // switch) instead of staying in the coordinates of the old screen.
        const edgeX = (sw > 0 && cl.x >= sw - root.boundary - w - 1) ? "right" : "none";
        const edgeY = (sh > 0 && cl.y >= sh - root.boundary - h - 1) ? "bottom" : "none";
        // Hold the dropped position until the config reload reflects it.
        const c = Object.assign({}, root.committed);
        c[id] = { x: Math.round(cl.x), y: Math.round(cl.y) };
        root.committed = c;
        // Rects go to the backend in the authored space too, so snapping against
        // a neighbour works the same at any zoom.
        const rects = {};
        for (const oid in root.rects) {
            const rr = root.rects[oid];
            const ov = WidgetLayout.forId(oid);
            const rw = (ov && ov.gw > 0) ? ov.gw : rr.w;
            const rh = (ov && ov.gh > 0) ? ov.gh : rr.h;
            rects[oid] = {
                x: root._toRef(rr.x, rw, sw, ref ? ref.w : 0),
                y: root._toRef(rr.y, rh, sh, ref ? ref.h : 0),
                w: rr.w,
                h: rr.h
            };
        }
        rects[id] = { x: x, y: y, w: w, h: h };
        // Persist + snap to the nearest adjacent widget (if any).
        saveProc.command = ["python3", root.saveBackend, "snap",
            "--id", id, "--x", String(x), "--y", String(y),
            "--edge-x", edgeX, "--edge-y", edgeY,
            "--rects", JSON.stringify(rects)];
        saveProc.running = true;
        settleTimer.interval = 1500;
        settleTimer.restart();
        root.moving = false;
        root.movingId = "";
        root.status = "";
    }

    Timer { id: settleTimer; interval: 500; onTriggered: root.committed = ({}) }

    Process {
        id: fifoProc
        running: true
        command: ["python3", "-u", root.moveBackend]
        stdout: SplitParser {
            onRead: line => {
                try {
                    const c = JSON.parse(line).cmd;
                    if (c === "start")
                        root.start();
                    else if (c === "stop")
                        root.stop();
                    else if (c === "toggle")
                        root.moving ? root.stop() : root.start();
                } catch (e) {}
            }
        }
    }
    Process {
        id: cursorProc
        command: ["hyprctl", "cursorpos"]
        stdout: SplitParser { onRead: line => root._cursor(line) }
    }
    Process {
        id: saveProc
        onExited: (code, status) => {
            root.status = code === 0 ? "Saved" : "Save failed";
            if (code === 0) {
                settleTimer.interval = 500;
                settleTimer.restart();
            } else {
                root.committed = ({});
            }
        }
    }
    Timer {
        running: root.moving
        interval: 70
        repeat: true
        onTriggered: cursorProc.running = true
    }
    function _cursor(line) {
        const m = String(line).match(/(-?\d+)\s*,\s*(-?\d+)/);
        if (!m)
            return;
        const cx = parseInt(m[1]);
        const cy = parseInt(m[2]);
        if (root.selecting) {
            root._beginAt(cx, cy);
        } else if (root.moving) {
            // Clamp the target (base + cursor delta) inside the boundary, then
            // store it back as a cursor offset so overFor (a binding) stays free
            // of the rect read that would otherwise loop via setGeometry.
            const r = root.rects[root.movingId];
            const cl = root._clamp(root.baseX + (cx - root.startX),
                                   root.baseY + (cy - root.startY),
                                   r ? r.w : 0, r ? r.h : 0);
            root.curX = root.startX + (cl.x - root.baseX);
            root.curY = root.startY + (cl.y - root.baseY);
        }
    }
}
