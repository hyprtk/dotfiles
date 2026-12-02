"""Snap-group layout for the desktop widgets.

Widgets that share a non-empty ``snap_group`` are laid out together along
``snap_axis`` (horizontal / vertical), ordered by ``snap_order``, using one
uniform cell (the widest member). Toolkit-free and testable.

Usage::

    python3 widgets_layout.py layout --json '<widgets config block>'
    python3 widgets_layout.py refit --screen DP-2 \
        --old-sig 'DP-2:1920x1080@1' --new-sig 'DP-2:3840x1080@1'
"""

from __future__ import annotations

import argparse
import json
import os
import tempfile
from pathlib import Path

try:
    from .paths import QT_CACHE, QT_CONFIG
except ImportError:  # run as a script (python3 widgets_layout.py)
    from paths import QT_CACHE, QT_CONFIG

# Gap between members of a snap group (matches the GTK bar's SNAP_GAP).
SNAP_GAP = 10
# A dropped widget joins a neighbour when their edges are within this many px.
SNAP_DIST = 40
# Each member's content is scaled to fill the uniform cell; clamp the factor and
# leave a small margin (matches the GTK bar's SNAP_SCALE_*/SNAP_FIT_MARGIN).
SNAP_SCALE_MIN = 0.4
SNAP_SCALE_MAX = 2.0
SNAP_FIT_MARGIN = 0.97

# Backwards-compatible alias (older tests referenced SPACING).
SPACING = SNAP_GAP

BAR_CONFIG = QT_CONFIG
# Remembered full-size geometry per output. Widget positions and sizes are
# authored in that space; a smaller screen (PiP/PBP) renders them zoomed and
# mapped, and the stored values are never rewritten.
AREA_STATE = QT_CACHE / "widgets-area.json"


def load_area(path: Path = AREA_STATE) -> dict:
    """``{output: {w, h}}`` — the largest geometry seen for each output."""
    try:
        data = json.loads(path.read_text())
    except (OSError, ValueError):
        return {}
    return data if isinstance(data, dict) else {}


def note_area(screen: str, w: int, h: int, path: Path = AREA_STATE) -> bool:
    """Record *screen* when it is larger than what is stored. True when written."""
    try:
        w, h = int(w), int(h)
    except (TypeError, ValueError):
        return False
    if not screen or w <= 0 or h <= 0:
        return False
    data = load_area(path)
    old = data.get(screen) or {}
    if int(old.get("w") or 0) >= w and int(old.get("h") or 0) >= h:
        return False
    data[screen] = {"w": w, "h": h}
    try:
        path.parent.mkdir(parents=True, exist_ok=True)
        fd, tmp = tempfile.mkstemp(dir=str(path.parent), prefix=".area.", suffix=".tmp")
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            json.dump(data, f, indent=2)
            f.flush()
            os.fsync(f.fileno())
        os.replace(tmp, path)
        return True
    except OSError:
        return False


def travel_map(offset: float, box_old: float, box_new: float,
               usable_old: float, usable_new: float) -> int:
    """Keep an offset's share of the room it had, when the room changes size.

    Offsets are relative to the usable area's origin. A widget flush against the
    far edge (offset == usable - box) stays flush, one at the origin stays put,
    and anything between keeps its relative place — which is what "the same
    layout on a smaller screen" means.
    """
    t_old = float(usable_old) - float(box_old)
    t_new = float(usable_new) - float(box_new)
    if t_old < 1.0 or t_new < 1.0:
        # No room to offset into (the widget fills or overflows the area): the
        # only meaningful place is the origin.
        return 0
    frac = float(offset) / t_old
    frac = 0.0 if frac < 0 else (1.0 if frac > 1 else frac)
    return int(round(frac * t_new))


def _as_int(v, default: int = 0) -> int:
    try:
        return int(v)
    except (TypeError, ValueError):
        return default


def _groups(widgets: dict) -> dict:
    """``{group_id: [(snap_order, id, block)]}`` for every non-empty snap group."""
    groups: dict[str, list] = {}
    for wid, block in (widgets or {}).items():
        if not isinstance(block, dict):
            continue
        group = str(block.get("snap_group") or "").strip()
        if not group:
            continue
        groups.setdefault(group, []).append((block.get("snap_order", 0), wid, block))
    return groups


def _natural(block: dict, measured: dict | None):
    """A widget's natural (unconstrained) size — config first, then measured."""
    measured = measured or {}
    cw = max(_as_int(block.get("width"), 0), _as_int(measured.get("w"), 0)) or 200
    ch = max(_as_int(block.get("height"), 0), _as_int(measured.get("h"), 0)) or 120
    return cw, ch


def _anchor_xy(block: dict, default: int = 40) -> tuple[int, int]:
    """The group anchor's stored position; a pinned member falls back to the inset."""
    mx = block.get("margin_x")
    my = block.get("margin_y")
    x = _as_int(mx, default) if mx is not None else default
    y = _as_int(my, default) if my is not None else default
    if str(block.get("position") or "free") != "free":
        return default, default
    return x, y


def layout(widgets: dict, heights: dict | None = None, bounds: dict | None = None,
           scale: float = 1.0, ref=None) -> dict:
    """``{id: {x, y, w, h}}`` for every widget that is in a snap group.

    *heights* maps ``id -> {w, h}`` measured sizes (needed because auto-height
    widgets store ``height: 0`` in the config); *bounds* is the usable area
    ``{w, h}`` the group must fit inside (the cell shrinks to fit, then the
    group is clamped on-screen).

    *scale* shrinks the cell for a smaller screen (the stored sizes are authored
    on the remembered full-size output, *ref* = ``(w, h)``): the cell and the
    gaps are multiplied by it and the group's stored anchor is mapped through
    ``travel_map``, so the layout keeps its share of the usable area.
    """
    heights = heights or {}
    out: dict = {}
    try:
        k = max(0.1, min(1.0, float(scale)))
    except (TypeError, ValueError):
        k = 1.0
    gap = max(1, int(round(SNAP_GAP * k)))
    for members in _groups(widgets).values():
        members.sort(key=lambda m: (m[0], m[1]))
        axis = str(members[0][2].get("snap_axis") or "horizontal")
        nat = [_natural(block, heights.get(wid)) for _order, wid, block in members]
        # Authored (reference) cell, then the on-screen cell at this scale.
        cell_src_w = max(n[0] for n in nat)
        cell_src_h = max(n[1] for n in nat)
        cell_w = max(1, int(round(cell_src_w * k)))
        cell_h = max(1, int(round(cell_src_h * k)))
        count = len(members)

        if bounds and bounds.get("w") and bounds.get("h"):
            bw, bh = int(bounds["w"]), int(bounds["h"])
            total_w = count * cell_w + (count - 1) * gap
            total_h = count * cell_h + (count - 1) * gap
            fit = min(1.0, bw / total_w if total_w else 1.0, bh / total_h if total_h else 1.0)
            cell_w = max(40, int(cell_w * fit))
            cell_h = max(30, int(cell_h * fit))

        # Anchor the group on its first (top/left-most) member, so snapping a
        # widget onto an existing group does not relocate the group. The dropped
        # widget is appended (ordered by its on-screen position in ``snap``).
        base_x, base_y = _anchor_xy(members[0][2])
        # The group's own on-screen span (also reported per member below).
        span_x = cell_w if axis == "vertical" else count * cell_w + (count - 1) * gap
        span_y = cell_h if axis == "horizontal" else count * cell_h + (count - 1) * gap

        # The stored anchor lives in the reference space: map it onto this
        # screen so the group keeps its relative place (a right-edge group stays
        # on the right edge of a PiP-sized output).
        if ref and bounds and bounds.get("w") and bounds.get("h"):
            try:
                rw, rh = int(ref[0]), int(ref[1])
            except (TypeError, ValueError, IndexError):
                rw, rh = 0, 0
            if rw > 0 and rh > 0:
                x0 = int(bounds.get("x0") or 0)
                y0 = int(bounds.get("y0") or 0)
                span_src_x = cell_src_w if axis == "vertical" else count * cell_src_w + (count - 1) * SNAP_GAP
                span_src_y = cell_src_h if axis == "horizontal" else count * cell_src_h + (count - 1) * SNAP_GAP
                usable_r_w = max(1, rw - 2 * x0)
                usable_r_h = max(1, rh - 2 * y0)
                base_x = x0 + travel_map(base_x - x0, span_src_x, span_x,
                                         usable_r_w, int(bounds["w"]))
                base_y = y0 + travel_map(base_y - y0, span_src_y, span_y,
                                         usable_r_h, int(bounds["h"]))

        # Keep the whole group inside the usable area (origin = the bar inset,
        # so the group is shifted as a unit and the top member is not clamped
        # alone by the widget frame — which used to overlap it with the next).
        if bounds and bounds.get("w") and bounds.get("h"):
            bw, bh = int(bounds["w"]), int(bounds["h"])
            x0 = int(bounds.get("x0") or 0)
            y0 = int(bounds.get("y0") or 0)
            base_x = max(x0, min(base_x, x0 + bw - span_x)) if bw >= span_x else x0
            base_y = max(y0, min(base_y, y0 + bh - span_y)) if bh >= span_y else y0

        for i, (_order, wid, _block) in enumerate(members):
            scale = min(cell_w / max(nat[i][0], 1), cell_h / max(nat[i][1], 1))
            scale = max(SNAP_SCALE_MIN, min(SNAP_SCALE_MAX, scale)) * SNAP_FIT_MARGIN
            if axis == "vertical":
                x, y = base_x, base_y + i * (cell_h + gap)
            else:
                x, y = base_x + i * (cell_w + gap), base_y
            # `gx/gy/gw/gh` describe the group itself: a drag is un-mapped back
            # to the authored space against the group's room, not a single cell's.
            out[wid] = {"x": x, "y": y, "w": cell_w, "h": cell_h,
                        "scale": round(scale, 4), "gap": gap,
                        "gx": base_x, "gy": base_y, "gw": span_x, "gh": span_y}
    return out


def parse_sig(sig: str) -> dict:
    """``{output: (w, h)}`` from a screens geometry signature.

    The shell builds it as ``name:WxH@scale`` entries joined by ``|`` (see the
    ``Loader`` in ``shell.qml``); anything unparseable is skipped.
    """
    out: dict = {}
    for entry in str(sig or "").split("|"):
        name, _, geom = entry.partition(":")
        wh = geom.split("@")[0]
        w, _, h = wh.partition("x")
        try:
            out[name.strip()] = (int(w), int(h))
        except ValueError:
            continue
    return out


def refit(widgets: dict, heights: dict | None, old, new, boundary: int) -> dict:
    """``{id: {x, y}}`` re-anchored for an output that changed size.

    Positions are stored in pixels, so a screen that shrinks (picture-by-
    picture, a resolution switch) would leave a right-edge layout stored in the
    small coordinate space — and in the middle of the screen once it grows back.
    A widget (or snap group) only follows an edge it was explicitly dropped
    against: ``WidgetMove`` records ``anchor_x``/``anchor_y`` when a drop lands
    on the right/bottom edge, so a deliberately mid-screen widget is never
    relocated. Left/top edges do not move, so they need no anchor.
    """
    heights = heights or {}
    out: dict = {}
    try:
        ow, oh = int(old[0]), int(old[1])
        nw, nh = int(new[0]), int(new[1])
    except (TypeError, ValueError, IndexError):
        return out
    if min(ow, oh, nw, nh) <= 0 or (ow, oh) == (nw, nh):
        return out
    b = max(0, int(boundary))
    grouped: set = set()

    for members in _groups(widgets).values():
        members.sort(key=lambda m: (m[0], m[1]))
        grouped.update(wid for _order, wid, _block in members)
        anchor = members[0][2]
        axis = str(anchor.get("snap_axis") or "horizontal")
        nat = [_natural(block, heights.get(wid)) for _order, wid, block in members]
        cell_w = max(n[0] for n in nat)
        cell_h = max(n[1] for n in nat)
        count = len(members)
        span_x = cell_w if axis == "vertical" else count * cell_w + (count - 1) * SNAP_GAP
        span_y = cell_h if axis == "horizontal" else count * cell_h + (count - 1) * SNAP_GAP
        base_x, base_y = _anchor_xy(anchor)
        dx = dy = 0
        if nw != ow and str(anchor.get("anchor_x") or "") == "right":
            dx = max(b, nw - b - span_x) - base_x
        if nh != oh and str(anchor.get("anchor_y") or "") == "bottom":
            dy = max(b, nh - b - span_y) - base_y
        if not dx and not dy:
            continue
        # Only the anchor's margin is read when the group is laid out — each
        # member's own margin is stale by design (see ``snap``). Rewriting them
        # with a shared delta compounds on a second pass, so leave them alone.
        anchor_wid = members[0][1]
        out[anchor_wid] = {"x": max(b, base_x + dx), "y": max(b, base_y + dy)}

    for wid, block in (widgets or {}).items():
        if wid in grouped or not isinstance(block, dict):
            continue
        if str(block.get("position") or "free") != "free":
            continue
        w, h = _natural(block, heights.get(wid))
        x = _as_int(block.get("margin_x"), 40)
        y = _as_int(block.get("margin_y"), 40)
        nx, ny = x, y
        if nw != ow and str(block.get("anchor_x") or "") == "right":
            nx = max(b, nw - b - w)
        if nh != oh and str(block.get("anchor_y") or "") == "bottom":
            ny = max(b, nh - b - h)
        if (nx, ny) != (x, y):
            out[wid] = {"x": nx, "y": ny}
    return out


def refit_config(old_sig: str, new_sig: str, screen: str, heights: dict | None,
                 config_path: Path = BAR_CONFIG, *, boundary: int = 41) -> dict:
    """Re-anchor edge-dropped widgets for an output that changed size.

    Both signatures come from the shell: the one it had before the change and
    the one it has now. Only *screen*'s own size difference is used, so another
    monitor's change (or a focus change) can never move this layout.
    """
    old = parse_sig(old_sig)
    new = parse_sig(new_sig)
    before = old.get(screen)
    after = new.get(screen)
    if not screen or before is None or after is None:
        return {"ok": False, "changed": 0, "reason": "screen not in both signatures"}
    try:
        data = json.loads(config_path.read_text())
    except (OSError, ValueError):
        return {"ok": False, "changed": 0, "reason": "no config"}
    widgets = data.get("widgets") or {}
    shifts = refit(widgets, heights, before, after, boundary)
    for wid, pos in shifts.items():
        block = widgets.get(wid)
        if isinstance(block, dict):
            block["margin_x"] = int(pos["x"])
            block["margin_y"] = int(pos["y"])
    if shifts:
        _write(data, config_path)
    return {"ok": True, "changed": len(shifts), "from": list(before), "to": list(after)}


def set_position(widget_id: str, x: int, y: int, config_path: Path = BAR_CONFIG,
                 edge_x: str = "none", edge_y: str = "none") -> bool:
    """Persist a dragged widget's free position into the widgets block.

    A dragged widget is detached from its snap group (its ``snap_group`` is
    cleared) so the group layout does not immediately snap it back, matching
    the GTK bar. ``edge_x``/``edge_y`` record a drop made *against* the
    right/bottom edge, so the widget follows that edge when an output changes
    size (see ``refit``).
    """
    try:
        data = json.loads(config_path.read_text())
    except (OSError, ValueError):
        return False
    widgets = data.setdefault("widgets", {})
    block = widgets.setdefault(widget_id, {})
    block["position"] = "free"
    block["margin_x"] = int(x)
    block["margin_y"] = int(y)
    block["snap_group"] = ""
    block["anchor_x"] = edge_x if edge_x in ("right", "left") else "none"
    block["anchor_y"] = edge_y if edge_y in ("bottom", "top") else "none"
    block.pop("snap_anchor", None)
    try:
        config_path.parent.mkdir(parents=True, exist_ok=True)
        fd, tmp = tempfile.mkstemp(dir=str(config_path.parent), prefix=".config.", suffix=".tmp")
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            json.dump(data, f, indent=2, ensure_ascii=False)
            f.flush()
            os.fsync(f.fileno())
        os.replace(tmp, config_path)
        return True
    except OSError:
        return False


def _write(data: dict, config_path: Path) -> bool:
    try:
        config_path.parent.mkdir(parents=True, exist_ok=True)
        fd, tmp = tempfile.mkstemp(dir=str(config_path.parent), prefix=".config.", suffix=".tmp")
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            json.dump(data, f, indent=2, ensure_ascii=False)
            f.flush()
            os.fsync(f.fileno())
        os.replace(tmp, config_path)
        return True
    except OSError:
        return False


def _rect(r: dict) -> tuple[int, int, int, int]:
    return int(r.get("x") or 0), int(r.get("y") or 0), int(r.get("w") or 0), int(r.get("h") or 0)


def _bbox_rect(boxes: list) -> dict:
    """Bounding box ``{x, y, w, h}`` of a list of ``(x, y, w, h)`` rects."""
    x0 = min(b[0] for b in boxes)
    y0 = min(b[1] for b in boxes)
    x1 = max(b[0] + b[2] for b in boxes)
    y1 = max(b[1] + b[3] for b in boxes)
    return {"x": x0, "y": y0, "w": x1 - x0, "h": y1 - y0}


def snap_axis(a: dict, b: dict) -> tuple[int | None, str | None]:
    """Return ``(gap, axis)`` when *a* and *b* are adjacent, else ``(None, None)``."""
    ax, ay, aw, ah = _rect(a)
    bx, by, bw, bh = _rect(b)
    hgap = max(ax, bx) - min(ax + aw, bx + bw)
    vgap = max(ay, by) - min(ay + ah, by + bh)
    v_overlap = min(ay + ah, by + bh) - max(ay, by)
    h_overlap = min(ax + aw, bx + bw) - max(ax, bx)
    h_ok = hgap <= SNAP_DIST and v_overlap > min(ah, bh) * 0.4
    v_ok = vgap <= SNAP_DIST and h_overlap > min(aw, bw) * 0.4
    if h_ok and (not v_ok or hgap <= vgap):
        return hgap, "horizontal"
    if v_ok:
        return vgap, "vertical"
    return None, None


def _new_group_id(widgets: dict) -> str:
    existing = {
        str(b.get("snap_group") or "").strip()
        for b in widgets.values() if isinstance(b, dict)
    }
    index = 1
    while f"g{index}" in existing:
        index += 1
    return f"g{index}"


def snap(widget_id: str, x: int, y: int, rects: dict, config_path: Path = BAR_CONFIG,
         edge_x: str = "none", edge_y: str = "none") -> dict:
    """Persist a dropped position and join the nearest adjacent widget's group.

    *rects* maps ``id -> {x, y, w, h}`` (on-screen) for every widget; the moved
    widget's entry is overridden with the dropped ``x``/``y``. ``edge_x``/
    ``edge_y`` record a drop made against the right/bottom edge so the widget
    follows that edge when an output changes size. Returns
    ``{"ok", "snapped", ...}``.
    """
    rects = {k: dict(v) for k, v in (rects or {}).items()}
    if widget_id in rects:
        rects[widget_id]["x"] = int(x)
        rects[widget_id]["y"] = int(y)
    try:
        data = json.loads(config_path.read_text())
    except (OSError, ValueError):
        return {"ok": False, "snapped": False}
    widgets = data.setdefault("widgets", {})
    block = widgets.setdefault(widget_id, {})
    block["position"] = "free"
    block["margin_x"] = int(x)
    block["margin_y"] = int(y)
    block["anchor_x"] = edge_x if edge_x in ("right", "left") else "none"
    block["anchor_y"] = edge_y if edge_y in ("bottom", "top") else "none"

    moved = rects.get(widget_id)
    best = None  # (gap, target_group, target_wid, axis)
    if moved:
        # Match against each existing group's bounding box (forgiving of the gaps
        # between members, so a widget dropped anywhere along a column/row joins)
        # and against each standalone widget.
        groups: dict[str, list] = {}
        singles: dict[str, dict] = {}
        for oid, r in rects.items():
            if oid == widget_id:
                continue
            b = widgets.get(oid) or {}
            gid = str(b.get("snap_group") or "").strip()
            if gid:
                groups.setdefault(gid, []).append(_rect(r))
            else:
                singles[oid] = r
        for gid, boxes in groups.items():
            gap, axis = snap_axis(moved, _bbox_rect(boxes))
            if gap is not None and (best is None or gap < best[0]):
                best = (gap, gid, None, axis)
        for oid, r in singles.items():
            gap, axis = snap_axis(moved, r)
            if gap is not None and (best is None or gap < best[0]):
                best = (gap, None, oid, axis)

    if best is None:
        block["snap_group"] = ""
        block.pop("snap_anchor", None)
        ok = _write(data, config_path)
        return {"ok": ok, "snapped": False}

    _gap, target_group, target_wid, axis = best
    if target_group:
        group = target_group
    else:
        other = widgets.setdefault(target_wid, {})
        group = str(other.get("snap_group") or "").strip() or _new_group_id(widgets)
        if not str(other.get("snap_group") or "").strip():
            # The neighbour that was already there becomes the anchor (order 0).
            other["snap_group"] = group
            other["snap_order"] = 0
    members = [
        wid for wid, b in widgets.items()
        if isinstance(b, dict) and str(b.get("snap_group") or "").strip() == group
    ]
    if widget_id not in members:
        members.append(widget_id)
    # The group keeps its existing axis; the dropped widget follows it (falls
    # back to the freshly detected axis for a brand new group).
    group_axis = ""
    for wid in members:
        if wid == widget_id:
            continue
        ax = str((widgets.get(wid) or {}).get("snap_axis") or "").strip()
        if ax:
            group_axis = ax
            break
    if not group_axis:
        group_axis = axis or "horizontal"
    # Append the dropped widget after the existing members. Do NOT re-sort by
    # position: that can promote the dropped widget to order 0, and because each
    # member keeps its own (stale) cross-axis margin the whole group would jump
    # to that widget's coordinate. The anchor stays put.
    prev_group = str(block.get("snap_group") or "").strip()
    prev_order = block.get("snap_order")
    max_order = max(
        (int(widgets[wid].get("snap_order", 0) or 0) for wid in members if wid != widget_id),
        default=-1,
    )
    for wid in members:
        widgets[wid]["snap_group"] = group
        widgets[wid]["snap_axis"] = group_axis
        widgets[wid].pop("snap_anchor", None)
    if prev_group == group and prev_order is not None:
        # Re-joined its own group (e.g. nudged/re-dropped in place): keep its
        # slot so the group neither reorders nor moves.
        widgets[widget_id]["snap_order"] = int(prev_order or 0)
        repositioning = True
    else:
        widgets[widget_id]["snap_order"] = max_order + 1
        repositioning = False
    # Translate the group so the dragged widget stays where the user dropped it:
    # for a re-dropped existing member, or when forming a brand-new pair. Adding
    # a widget to an ALREADY-existing group leaves the group put (the reason the
    # group used to jump to the dropped widget's coordinate).
    if target_group is None or repositioning:
        ordered = sorted(members, key=lambda w: int(widgets[w].get("snap_order", 0) or 0))
        idx = ordered.index(widget_id) if widget_id in ordered else max(0, len(ordered) - 1)
        mrect = rects.get(widget_id) or {}
        if group_axis == "vertical":
            step = int(mrect.get("h") or 0) + SNAP_GAP
            base_x, base_y = int(x), int(y) - idx * step
        else:
            step = int(mrect.get("w") or 0) + SNAP_GAP
            base_x, base_y = int(x) - idx * step, int(y)
        anchor = ordered[0]
        ab = widgets.setdefault(anchor, {})
        ab["margin_x"] = base_x
        ab["margin_y"] = base_y
        # The group follows the dropped widget's edge anchoring (the group's
        # position is the anchor's).
        ab["anchor_x"] = block["anchor_x"]
        ab["anchor_y"] = block["anchor_y"]
    ok = _write(data, config_path)
    return {"ok": ok, "snapped": True, "group": group, "axis": group_axis}


def set_opacity(value: float, config_path: Path = BAR_CONFIG) -> bool:
    """Set every desktop widget's opacity (keeps them in step with the bar)."""
    try:
        data = json.loads(config_path.read_text())
    except (OSError, ValueError):
        return False
    widgets = data.setdefault("widgets", {})
    try:
        v = max(0.0, min(1.0, float(value)))
    except (TypeError, ValueError):
        return False
    for b in widgets.values():
        if isinstance(b, dict):
            b["opacity"] = v
    return _write(data, config_path)


def save_layout(layout: dict, config_path: Path = BAR_CONFIG) -> bool:
    """Persist a *user-made* widget arrangement (set each margin to its x/y).

    Only positions the user actually dropped belong here: a live rect can be
    the derived, clamped on-screen position (a layout that was shrunk to fit a
    PiP screen), and writing that back would destroy the arrangement. The
    caller passes ``WidgetMove.committed`` (drops not yet confirmed), never the
    computed layout.
    """
    try:
        data = json.loads(config_path.read_text())
    except (OSError, ValueError):
        return False
    widgets = data.setdefault("widgets", {})
    for wid, pos in (layout or {}).items():
        b = widgets.get(wid)
        if not isinstance(b, dict) or not isinstance(pos, dict):
            continue
        if "x" in pos:
            b["margin_x"] = int(pos["x"])
        if "y" in pos:
            b["margin_y"] = int(pos["y"])
    return _write(data, config_path)


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(description="desktop-widget snap-group layout")
    sub = ap.add_subparsers(dest="action", required=True)
    lp = sub.add_parser("layout")
    lp.add_argument("--json", required=True)
    lp.add_argument("--heights")
    lp.add_argument("--bounds")
    lp.add_argument("--scale", type=float, default=1.0)
    lp.add_argument("--ref")
    ar = sub.add_parser("area")
    ar.add_argument("--screen", required=True)
    ar.add_argument("--w", type=int, required=True)
    ar.add_argument("--h", type=int, required=True)
    sp = sub.add_parser("set")
    sp.add_argument("--id", required=True)
    sp.add_argument("--x", type=int, required=True)
    sp.add_argument("--y", type=int, required=True)
    sp.add_argument("--edge-x", default="none")
    sp.add_argument("--edge-y", default="none")
    np_ = sub.add_parser("snap")
    np_.add_argument("--id", required=True)
    np_.add_argument("--x", type=int, required=True)
    np_.add_argument("--y", type=int, required=True)
    np_.add_argument("--rects", required=True)
    np_.add_argument("--edge-x", default="none")
    np_.add_argument("--edge-y", default="none")
    sv = sub.add_parser("save")
    sv.add_argument("--layout", required=True)
    rf = sub.add_parser("refit")
    rf.add_argument("--old-sig", default="")
    rf.add_argument("--new-sig", default="")
    rf.add_argument("--screen", required=True)
    rf.add_argument("--heights")
    rf.add_argument("--boundary", type=int, default=41)
    so = sub.add_parser("set-opacity")
    so.add_argument("--value", type=float, required=True)
    args = ap.parse_args(argv)

    if args.action == "area":
        ok = note_area(args.screen, args.w, args.h)
        print(json.dumps({"ok": True, "noted": ok, "areas": load_area()}))
        return 0

    if args.action == "refit":
        try:
            heights = json.loads(args.heights) if args.heights else None
        except ValueError:
            heights = None
        print(json.dumps(refit_config(args.old_sig, args.new_sig, args.screen,
                                      heights, boundary=args.boundary)))
        return 0

    if args.action == "set-opacity":
        ok = set_opacity(args.value)
        print(json.dumps({"ok": ok}))
        return 0 if ok else 1

    if args.action == "set":
        ok = set_position(args.id, args.x, args.y, edge_x=args.edge_x, edge_y=args.edge_y)
        print(json.dumps({"ok": ok}))
        return 0 if ok else 1

    if args.action == "save":
        try:
            layout_json = json.loads(args.layout)
        except ValueError:
            layout_json = {}
        ok = save_layout(layout_json)
        print(json.dumps({"ok": ok}))
        return 0 if ok else 1

    if args.action == "snap":
        try:
            rects = json.loads(args.rects)
        except ValueError:
            rects = {}
        print(json.dumps(snap(args.id, args.x, args.y, rects,
                              edge_x=args.edge_x, edge_y=args.edge_y)))
        return 0

    try:
        widgets = json.loads(args.json)
        heights = json.loads(args.heights) if args.heights else None
        bounds = json.loads(args.bounds) if args.bounds else None
        ref = json.loads(args.ref) if args.ref else None
    except ValueError:
        print(json.dumps({"layout": {}}))
        return 1
    print(json.dumps({"layout": layout(widgets, heights, bounds,
                                       scale=args.scale, ref=ref)}))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
