// Base layer-shell surface for a desktop widget: placement, size, pill
// background/border and pywal theming. Children go into the padded column.
import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Wayland
import "../../theme"
import "../../data"
import "../../state"

PanelWindow {
    id: frame

    // ── placement ──────────────────────────────────────────────────────
    property string widgetId: ""           // for snap-group overrides
    property string position: "top-left"   // free | 9-way
    property int marginX: 40
    property int marginY: 40
    property string layer: "bottom"        // background | bottom | top

    // Placement overrides: an active move wins over a snap-group override, which
    // wins over the widget's own config.
    readonly property var moveOver: WidgetMove.overFor(frame.widgetId)
    readonly property var snapOver: WidgetLayout.forId(frame.widgetId)
    readonly property var over: frame.moveOver !== null ? frame.moveOver : frame.snapOver
    readonly property bool hasOver: over !== null
    readonly property string effPos: frame.hasOver ? "free" : frame.position
    readonly property int effMarginX: frame.hasOver ? frame.over.x : frame.marginX
    readonly property int effMarginY: frame.hasOver ? frame.over.y : frame.marginY
    readonly property int effWidth: (frame.hasOver && frame.over.w > 0) ? frame.over.w : frame.widgetWidth
    readonly property int effHeight: (frame.hasOver && frame.over.h > 0) ? frame.over.h : frame.widgetHeight
    // Snap-group reflow scales each member's content to fill the uniform cell
    // (GTK parity). ``snapScale`` is 0 unless the widget is in a live snap group.
    readonly property real snapScale: (frame.snapOver && frame.snapOver.scale > 0) ? frame.snapOver.scale : 0
    readonly property real effScale: frame.snapScale > 0 ? frame.snapScale : frame.scale
    // Snap groups scale a member's content up to fill the uniform cell. Text
    // must not inflate with it: a narrower member (disk/network) would then
    // show larger type than its neighbours. Geometry still fills the cell;
    // fonts cap at the widget's base size.
    readonly property real textScale: Math.min(frame.effScale, 1.0)

    // ── zoom for a smaller screen ───────────────────────────────────────
    // Positions and sizes are authored on the output's remembered full-size
    // geometry (WidgetScale). A smaller screen (PiP/PBP, a resolution switch)
    // draws every widget zoomed and maps its offset through the same relative
    // share, so the desktop reads as the same layout at a smaller scale. The
    // stored config is never rewritten; switching back is automatic.
    readonly property bool snapped: frame.snapScale > 0
    readonly property string outputName: frame.screen ? frame.screen.name : ""
    readonly property int outputW: frame.screen ? frame.screen.width : 0
    readonly property int outputH: frame.screen ? frame.screen.height : 0
    readonly property var refGeo: WidgetScale.areas[frame.outputName] || null
    readonly property real screenScale: {
        const r = frame.refGeo;
        if (!r || !frame.outputW || !frame.outputH)
            return 1;
        return Math.max(0.25, Math.min(1, frame.outputW / r.w, frame.outputH / r.h));
    }
    // A snap group's cell is already computed at the zoomed size, so only the
    // widgets outside a group are transformed here.
    readonly property real displayScale: frame.snapped ? 1.0 : frame.screenScale

    // Reference-space box (the layout cell when snapped, else the widget's own
    // size) and the box actually drawn.
    readonly property int baseWidth: frame.effWidth
    readonly property int baseHeight: frame.effHeight > 0
        ? frame.effHeight
        : contentCol.implicitHeight + frame.padding * 2
    readonly property int displayWidth: Math.round(frame.baseWidth * frame.displayScale)
    readonly property int displayHeight: Math.round(frame.baseHeight * frame.displayScale)

    // Map a stored offset from the reference usable area onto this screen.
    function _travel(v, boxOld, boxNew, usableOld, usableNew) {
        if (!frame.refGeo || !frame.outputW || !frame.outputH)
            return v;
        const b = frame.boundary;
        return b + WidgetScale.travelMap(v - b, boxOld, boxNew, usableOld, usableNew);
    }

    // Global rect (single monitor origin) for hit-testing a move.
    function _gx() {
        const sw = frame.screen ? frame.screen.width : 0;
        if (pos.left)
            return frame.freeX;
        if (pos.right)
            return sw - frame.effMarginX - frame.width;
        return Math.round((sw - frame.width) / 2);
    }
    function _gy() {
        const sh = frame.screen ? frame.screen.height : 0;
        if (pos.top)
            return frame.freeY;
        if (pos.bottom)
            return sh - frame.effMarginY - frame.height;
        return Math.round((sh - frame.height) / 2);
    }
    // A free position is stored in pixels, so a screen that shrinks (PiP/PBP)
    // would otherwise leave the widget hanging off the right/bottom edge. The
    // *displayed* offset is mapped into the usable area; the stored margin is
    // untouched, so the widget returns when the screen grows back (and a widget
    // dropped against an edge is re-anchored by the refit in shell.qml).
    // _gx/_gy use the same values, so the move hit-test tracks what is on screen.
    readonly property int freeX: {
        const raw = Math.max(frame.effMarginX, frame.boundary);
        if (frame.snapped)
            return raw;
        const b = frame.boundary;
        return frame._travel(raw, frame.baseWidth, frame.displayWidth,
                             Math.max(1, (frame.refGeo ? frame.refGeo.w : 0) - 2 * b),
                             Math.max(1, frame.outputW - 2 * b));
    }
    readonly property int freeY: {
        const raw = Math.max(frame.effMarginY, frame.boundary);
        if (frame.snapped)
            return raw;
        const b = frame.boundary;
        return frame._travel(raw, frame.baseHeight, frame.displayHeight,
                             Math.max(1, (frame.refGeo ? frame.refGeo.h : 0) - 2 * b),
                             Math.max(1, frame.outputH - 2 * b));
    }
    // Natural (unconstrained) content size — used for snap-group cells. Measured
    // at the widget's base scale and FROZEN while snapped, so the cell size never
    // feeds back into the widget's own scale (that oscillation was the snap
    // "jerking": scaled content changed the measured height, which changed the
    // cell, which changed the scale, ...).
    property int _frozenNaturalH: 0
    readonly property int naturalWidth: frame.widgetWidth
    readonly property int naturalHeight: frame.widgetHeight > 0
        ? frame.widgetHeight
        : (frame._frozenNaturalH > 0
            ? frame._frozenNaturalH
            : contentCol.implicitHeight + frame.padding * 2)

    function _register() {
        WidgetMove.setGeometry(frame.widgetId, frame._gx(), frame._gy(), frame.width, frame.height);
        // Register the measured size only while this widget is NOT snapped. A
        // widget whose natural width comes from its content (sysinfo measures
        // its rows) shrinks when the snap cell scales it down, and feeding that
        // back made the cell chase its own scale — an endless
        // cell↔scale oscillation (348x191 ↔ 359x185). The layout takes
        // max(config width, measured width), so a width set in Settings still
        // grows the cell; nothing is gained by re-measuring inside the group.
        if (frame.snapScale === 0)
            WidgetLayout.setSize(frame.widgetId, frame.naturalWidth, frame.naturalHeight);
    }
    // Place on the monitor that is focused when the shell starts (the GTK
    // manager does the same); captured once so widgets do not hop on focus change.
    property var targetScreen: null
    screen: targetScreen
    Component.onCompleted: {
        frame.targetScreen = Screens.focused();
        frame._frozenNaturalH = contentCol.implicitHeight + frame.padding * 2;
        _register();
    }
    onWidthChanged: _register()
    onHeightChanged: _register()
    onHasOverChanged: _register()
    // A persisted move (or a snap-group reflow) changes the effective position
    // without changing width/height/hasOver, so re-register on those too — else
    // the hit-test rect goes stale and the widget can no longer be grabbed.
    onEffMarginXChanged: _register()
    onEffMarginYChanged: _register()
    // The display clamp moves a widget when its screen shrinks, which the
    // margins above do not reflect.
    onFreeXChanged: _register()
    onFreeYChanged: _register()
    // Natural height can change as content loads (e.g. sysinfo/weather), so
    // re-register the size when the content's implicit height changes. Only
    // re-freeze while unsnapped: a snapped widget's content is scaled, and
    // re-measuring it would reintroduce the cell↔scale feedback loop.
    Connections {
        target: contentCol
        function onImplicitHeightChanged() {
            if (frame.snapScale === 0)
                frame._frozenNaturalH = contentCol.implicitHeight + frame.padding * 2;
            frame._register();
        }
    }

    // ── appearance ─────────────────────────────────────────────────────
    property int widgetWidth: 280
    property int widgetHeight: 0           // 0 = auto
    property real widgetOpacity: 0.75
    property int radius: 16
    property int padding: 18
    property real scale: 1.0
    property color backgroundOverride: "transparent"
    property color foregroundOverride: "transparent"
    property color accentOverride: "transparent"

    // Per-widget settings dialog (cog, bottom-right) — surface/WidgetSettings.
    readonly property bool settingsOpen:
        UiState.widgetSettingsOpen && UiState.widgetSettingsId === frame.widgetId
    onVisibleChanged: if (!frame.visible && frame.settingsOpen)
        UiState.widgetSettingsOpen = false

    // Widgets follow the bar's *resolved* theme (manual / imported / pywal), so
    // changing the bar theme repaints them too; a per-widget colour overrides it.
    readonly property color widgetBackground: frame._pick(frame.backgroundOverride, Theme.background, Theme.background)
    readonly property color widgetForeground: frame._pick(frame.foregroundOverride, Theme.foreground, Theme.foreground)
    readonly property color widgetAccent: frame._pick(frame.accentOverride, Theme.accent, Theme.accent)

    default property alias contentData: contentCol.data

    color: "transparent"
    exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: frame._layer()
    WlrLayershell.keyboardFocus: WlrKeyboardFocus.None

    // Boundary: a widget may not pass outside the area inset from every screen
    // edge by the bar height + 3px. Used as the minimum margin for pinned
    // placements; free moves are clamped in WidgetMove, snap groups in
    // WidgetLayout.
    readonly property int boundary: Math.max(0, BarConfig.barHeight + 3)

    readonly property var pos: frame._pos()
    anchors.top: pos.top
    anchors.bottom: pos.bottom
    anchors.left: pos.left
    anchors.right: pos.right
    margins.top: pos.top ? frame.freeY : 0
    margins.bottom: pos.bottom ? Math.max(frame.effMarginY, frame.boundary) : 0
    margins.left: pos.left ? frame.freeX : 0
    margins.right: pos.right ? Math.max(frame.effMarginX, frame.boundary) : 0

    implicitWidth: frame.displayWidth
    implicitHeight: frame.displayHeight

    function _pick(override, base, fallback) {
        if (override.a > 0)
            return override;
        return base || fallback;
    }
    function _pos() {
        if (frame.effPos === "free")
            return { top: true, bottom: false, left: true, right: false };
        const parts = frame.effPos.split("-");
        const v = parts.length > 1 ? parts[0] : (parts[0] === "top" || parts[0] === "bottom" ? parts[0] : "center");
        const h = parts.length > 1 ? parts[1] : "center";
        return { top: v === "top", bottom: v === "bottom", left: h === "left", right: h === "right" };
    }
    function _layer() {
        if (frame.layer === "background")
            return WlrLayer.Background;
        if (frame.layer === "top")
            return WlrLayer.Top;
        return WlrLayer.Bottom;
    }

    Rectangle {
        id: bg
        // Authored (reference) size; the whole pill, border, text and cog are
        // drawn at this size and zoomed by `displayScale`, so a smaller screen
        // is a true scale of the layout rather than a re-flow.
        width: frame.baseWidth
        height: frame.baseHeight
        scale: frame.displayScale
        transformOrigin: Item.TopLeft
        radius: frame.radius
        color: Widgets.transparent
            ? "transparent"
            : Qt.rgba(frame.widgetBackground.r, frame.widgetBackground.g, frame.widgetBackground.b, frame.widgetOpacity)

        // Border follows the bar: the same width (`Border width` on the Bar page)
        // and the same animated accent↔accent2 cycle (via the shared Chrome
        // helper), so changing either keeps the widgets in step with the bar.
        readonly property bool borderOn: !Widgets.transparent && Widgets.border
        readonly property color borderA: Qt.rgba(frame.widgetAccent.r, frame.widgetAccent.g, frame.widgetAccent.b, 0.25)
        readonly property color borderB: Qt.rgba(Theme.accent2.r, Theme.accent2.g, Theme.accent2.b, 0.25)
        border.width: bg.borderOn ? BarConfig.borderWidth : 0
        border.color: bg.borderA
        SequentialAnimation on border.color {
            running: bg.borderOn && Chrome.animated
            loops: Animation.Infinite
            ColorAnimation { to: bg.borderB; duration: Chrome.periodMs; easing.type: Easing.InOutSine }
            ColorAnimation { to: bg.borderA; duration: Chrome.periodMs; easing.type: Easing.InOutSine }
        }

        ColumnLayout {
            id: contentCol
            anchors.fill: parent
            anchors.margins: frame.padding
            spacing: Math.round(8 * frame.effScale)
        }

        // Cog — opens this widget's own settings popup (separate from the bar's
        // Settings panel). Kept subtle until hovered so it does not fight the
        // widget content, and it sits inside the bottom-right padding corner.
        Rectangle {
            id: cog
            anchors.right: parent.right
            anchors.bottom: parent.bottom
            anchors.rightMargin: Math.max(1, Math.round(frame.padding - 16))
            anchors.bottomMargin: Math.max(1, Math.round(frame.padding - 16))
            width: 16
            height: 16
            radius: 5
            z: 20
            color: frame.settingsOpen
                ? Theme.alpha(Theme.accent2, 0.3)
                : cogHover.hovered ? Theme.alpha(Theme.accent2, 0.2) : "transparent"

            Text {
                anchors.centerIn: parent
                text: "\uf013"
                color: frame.settingsOpen ? Theme.accent : frame.widgetAccent
                opacity: frame.settingsOpen || cogHover.hovered ? 0.95 : 0.35
                font.family: BarConfig.glyphFont
                font.pixelSize: 10
            }

            HoverHandler { id: cogHover }
            MouseArea {
                anchors.fill: parent
                cursorShape: Qt.PointingHandCursor
                onClicked: {
                    UiState.widgetSettingsId = frame.widgetId;
                    UiState.widgetSettingsOpen = !frame.settingsOpen;
                }
            }
        }
    }

}
