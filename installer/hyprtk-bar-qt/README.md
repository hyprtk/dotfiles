<div align="center">

<img src="docs/branding/banner.png" alt="hyprtk-bar-qt — part of the hyprtk suite" width="100%" />

[![suite](https://img.shields.io/badge/suite-hyprtk-02DEDE?style=flat-square&labelColor=05060B)](https://github.com/hyprtk)
[![version](https://img.shields.io/badge/version-0.43.36-FD4FB6?style=flat-square&labelColor=05060B)](CHANGELOG.md)
[![wiki](https://img.shields.io/badge/wiki-bar-qt-C084FC?style=flat-square&labelColor=05060B)](https://github.com/hyprtk/hyprtk-bar-qt/wiki)
[![license](https://img.shields.io/badge/license-GPL--2.0-5FB8F5?style=flat-square&labelColor=05060B)](LICENSE)

</div>

# hyprtk-bar-qt

> **Part of the hyprtk suite** — [dotfiles](https://github.com/hyprtk/dotfiles) · [bar-qt](https://github.com/hyprtk/hyprtk-bar-qt) · [file manager](https://github.com/hyprtk/hyprtk-file-manager) · [editor](https://github.com/hyprtk/hyprtk-editor) · [terminal](https://github.com/hyprtk/hyprtk-term) · [calculator](https://github.com/hyprtk/hyprtk-calc) · [screenshot](https://github.com/hyprtk/hyprtk-shot) · [recorder](https://github.com/hyprtk/hyprtk-rec) · [system manager](https://github.com/hyprtk/hyprtk-system-manager) · [config manager](https://github.com/hyprtk/hyprtk-hyprland-config-manager) · [hyprtk-usb](https://github.com/hyprtk/hyprtk-usb) · [ISO creator](https://github.com/hyprtk/Hyprtk-ISO-Creator)

The hyprtk taskbar, rewritten on Qt. **QML presentation + Python/IPC logic**,
built on [Quickshell](https://quickshell.org/) (a QtQuick toolkit that provides
Wayland layer-shell surfaces, Hyprland IPC, SNI tray, MPRIS, PipeWire and more).

This is the hyprtk taskbar, on Qt. The rewrite exists because PySide6/QtWidgets has **no supported layer-shell binding
for Python** — the supported route for a Wayland bar is QML — so the shell is
QML and any logic that is awkward in QML lives in a toolkit-free Python backend.

## Architecture

```
shell.qml                     Quickshell entry — bar per screen + surfaces
bar/
  Bar.qml                     the frosted panel + module row
  ModuleChooser.qml           maps layout entries to module components (file-based DelegateChooser)
  modules/
    Workspaces.qml            Hyprland workspaces (Quickshell.Hyprland), click to switch
    Tasklist.qml              open windows (Toplevel): activate / middle-click close
    Tray.qml                  system tray (SystemTray / SNI); hover info + themed DBusMenu context menu
    Clock.qml                 Quickshell SystemClock (format from Config)
    SysMonitor.qml            CPU/mem % + rolling sparklines (shared SysData)
    Net.qml                   rx/tx rates + rolling sparklines
surface/
  QuickSettings.qml           volume/brightness/Wi-Fi/Bluetooth flyout (wpctl, brightnessctl, nmcli, bluetoothctl)
  Settings.qml                settings panel (centred layer-shell; edits the Qt bar's own config)
  ArcMenu.qml                 corner FAB with an item arc; IPC-toggleable
  SysMonitor.qml              Mission Center-style system monitor dialog (CPU/Mem/Disks/Network/GPU/Apps)
  NotificationCenter.qml      notification history panel (bell)
  Notifications.qml           transient toast stack (opt-in daemon, see below)
  Clipboard.qml               cliphist history (search/copy/delete/wipe)
  Themer.qml                  theming panel (centred layer-shell; Wallpaper grid, bar themes, import)
  About.qml                   about panel (centred layer-shell; bar menu → About)
  DesktopWidgets.qml          instantiates the enabled desktop widgets
  WidgetSettings.qml          per-widget settings dialog (the cog on each widget)
  StartMenu.qml               start menu (whisker/win7/win11/plasma, favourites, recents)
theme/
  Theme.qml                   singleton: live pywal + Qt config colours
  qmldir
config/
  Config.qml                  singleton: own settings (~/.config/hyprtk-bar-qt/config.json)
state/
  UiState.qml                 singleton: which surface is open
data/
  SysData.qml                 singleton: runs the backend once, exposes cpu/mem/net + histories
  MonitorData.qml             singleton: runs the rich monitor backend while the dialog is open
  NotifyData.qml              singleton: notification daemon + history + unread count
  Widgets.qml                 singleton: desktop-widget config (Qt config block)
  WidgetData.qml              singleton: telemetry for the sampled desktop widgets
  WidgetLayout.qml            singleton: snap-group layout overrides
  WidgetMove.qml              singleton: cursor-polling widget move mode
  WidgetOptions.js            per-widget settings catalogue for WidgetSettings
  MenuConfig.qml              singleton: start-menu config (Qt config block)
  BarConfig.qml               singleton: module/font/animation/monitors config (Qt config)
  TrayInfo.qml                singleton: tray-hover info (runs the trayinfo backend, formats tooltip lines)
  TrayMenu.qml                singleton: tray context-menu state (themed DBusMenu popup)
surface/widgets/
  WidgetFrame.qml             desktop-widget base (placement, pill, pywal theming)
  ClockWidget.qml             digital / text clock
  ResourcesWidget.qml         CPU graph + RAM/swap bars + temp/load
  DiskWidget.qml              per-drive usage + I/O rates
  NetworkWidget.qml           interface / IP / rates + download graph
  WeatherWidget.qml           current conditions + daily forecast (Open-Meteo)
  SysInfoWidget.qml           host / OS / kernel / CPU / GPU / memory / disks
  VisualizerWidget.qml        cava audio bars / wave / mirror / dots / glow
components/
  TButton.qml / TTextField.qml / TComboBox.qml / TCheckBox.qml / TSpinBox.qml / TSlider.qml
                              themed QtQuick Controls (replace the default look)
  Toggle.qml                  pill toggle
  Sparkline.qml               Canvas line + gradient-area graph
backend/
  hyprtk_bar_qt/
    paths.py                  config paths (Qt vs GTK) + first-run seed
    config.py                 pywal palette reader (live colours)
    sysmon.py                 /proc sampler (cpu/mem/net), streams JSON lines on stdout
    monitor.py                rich system-monitor sampler (cpu/mem/disk/net/gpu/apps), streams JSON lines
    monitor_data.py           toolkit-free readers (cpu cores/temps, mem, disk, net, gpu, drives, dimms, procs)
    trayinfo.py               tray-hover sampler (network via nmcli, bluetooth via bluetoothctl), streams JSON lines
    proc_action.py            one-shot kill/launch helper for the Apps page
    dimm.py                   one-shot DIMM-slot reader (SMBIOS/dmidecode)
    clipboard.py              cliphist wrapper (list/copy/delete/wipe)
    theme_import.py           waybar-CSS decoder -> palette (ported, toolkit-free)
    themes.py                 list/parse/import/remove the bar themes for the themer
    wallpapers.py             scan a wallpaper folder + apply one (pywal regen)
    weather.py                Open-Meteo weather (geocode + forecast, cached)
    sysinfo.py                host/OS/kernel/CPU/GPU/memory/disks snapshot
    visualizer.py             cava audio levels (synthetic fallback), JSON lines
    menu.py                   start-menu favourites/recents (Qt config)
    matuwall.py               matuwall config.toml read/write (themer page)
    files.py                  directory listing for the plasma file browser
    barsettings.py            Qt bar config editor (settings window)
    widgets_layout.py         desktop-widget snap-group layout + position save
    widget_move.py            desktop-widget move FIFO (start/stop)
tests/
  test_sysmon.py              backend unit tests
  test_monitor.py             monitor backend unit tests
  test_trayinfo.py            tray-info backend unit tests
bin/hyprtk-bar-qt             launcher wrapper (qs -p <root>)
bin/hyprtk-bar-qt-arc-toggle  hotkey helper (qs ipc call arcmenu toggle)
bin/hyprtk-bar-qt-settings-toggle  hotkey helper (qs ipc call settings toggle)
bin/hyprtk-bar-qt-themer-toggle    hotkey helper (qs ipc call themer toggle)
bin/hyprtk-bar-qt-widget-move  desktop-widget move start/stop (Hyprland bind)
bin/hyprtk-screenshot         vendored HyprQuickFrame overlay launcher
vendor/hyprquickframe/        vendored screenshot overlay (see .SOURCE.md)
vendor/hyprtk-file-manager/   vendored file manager (see .SOURCE.md)
vendor/patches/               local patches applied to the vendored overlay
Makefile                      make test / run / install
install.sh                    copy into the Quickshell config dir
```

Singletons avoid QtQuick name clashes: the theme is `Theme` (not `Palette`) and
UI state is `UiState` (not `State`).

**The split:** QML renders; Python computes. Backend modules never import
Qt/PySide, so they are unit-testable headlessly. QML drives them with
Quickshell `Process` (JSON lines on stdout) and Quickshell `IpcHandler` for
the reverse direction.

## Requirements

- Quickshell (`quickshell` / `qs`) — Arch `extra`, Debian, NixOS
- Qt 6 (QtQuick, QtQuick.Layouts) — pulled in by Quickshell
- Python 3.10+ (backend only; no third-party deps)

No PySide6 required: the shell runs inside Quickshell's own Qt.

## Run

```sh
./bin/hyprtk-bar-qt          # from the repo
qs -p /path/to/hyprtk-bar-qt # explicitly
```

Install into the Quickshell config dir:

```sh
./install.sh                 # -> ~/.config/quickshell/hyprtk-bar-qt
hyprtk-bar-qt                # launcher on ~/.local/bin
# or: qs -c hyprtk-bar-qt
```

## Screenshots

`hyprtk-screenshot` (installed to `~/.local/bin`) launches the vendored
**HyprQuickFrame** overlay:

- **Modes**: `r` region, `w` window, `s` full screen, `t` copy-only, `e` edit;
  `Esc`/`q` quits.
- **Output**: saves to `~/Pictures/Screenshots`, copies to the clipboard and
  notifies; the destination honours `XDG_PICTURES_DIR`.
- **Editor**: `satty`, `swappy` (installed on every hyprtk distro) or `gradia`;
  the Edit tab only appears when one is available.
- **KDE Connect**: optional sharing; the toggle is hidden without
  `kdeconnect-cli`.
- **NVIDIA**: the launcher defaults to a no-freeze `grim` + `slurp` capture to
  avoid the known Quickshell ICC/screencopy failures; `HQF_FORCE_OVERLAY=1` opts
  into the frozen overlay. Source builds of Quickshell on NVIDIA disable ICC.
- **Theme**: pywal, via `~/.config/hyprquickframe/theme.toml` (rendered from the
  dotfiles' wal template).

Requirements: `grim`, `slurp`, `wl-clipboard`, `libnotify`; the editors and
KDE Connect are optional. The source is pinned in `vendor/hyprquickframe/`
(provenance in `.SOURCE.md`, local changes in `vendor/patches/`).

## Bundled file manager (hyprtk-fm)

The bar installer also provisions **hyprtk-fm**, the suite's native file manager,
from the vendored snapshot in `vendor/hyprtk-file-manager/`:

- **Installs** the app to `~/.local/share/hyprtk-file-manager`, the `hyprtk-fm`
  launcher to `~/.local/bin`, and a **Files** desktop entry.
- **Default file manager** for the suite — `Super + F`, the bar's **Files**
  quick link and the XDG `inode/directory` handler; Thunar stays installed as a
  fallback.
- **Features**: tabs with history, dual pane, breadcrumb address bar (Home and
  mount paths read as names), list/grid/compact views with real thumbnails,
  previews, search, undo/trash, network (SMB/NFS) share browsing with readable
  LAN host names, and reordable sidebar **Places**.
- The standalone repo
  [`hyprtk/hyprtk-file-manager`](https://github.com/hyprtk/hyprtk-file-manager)
  remains authoritative; the vendored copy is kept byte-identical and the bar's
  `install.sh` runs its installer. `./install.sh --uninstall` leaves the file
  manager in place (it has its own installer).

## Status

Working bar: workspaces, tasklist, tray, clock, CPU/memory sparklines and a
network-rate graph (all fed by the Python backend), plus a quick-settings
flyout, a settings panel, a corner arc menu and a Mission Center-style system
monitor dialog (CPU / Memory / Disks / Network / GPU / Apps, opened from the
sysmon module), a notification center (bell + history panel), cliphist
clipboard history, and seven free-floating desktop widgets (clock, weather,
visualizer, disk, network, resources, system info) driven by the Qt bar's own
`widgets` config. Each widget has a cog for its own settings dialog; widgets can
snap into groups, the Disk widget has an optional two-column layout, and
typography stays consistent across snapped cells. Theming reads the live pywal
palette and its own config's `theme` block, so it matches the desktop.

`make test` runs the toolkit-free backend unit tests. The arc menu, clipboard,
settings and themer panels can be bound to hotkeys with
`hyprtk-bar-qt-arc-toggle`, `hyprtk-bar-qt-clipboard-toggle`,
`hyprtk-bar-qt-settings-toggle` and `hyprtk-bar-qt-themer-toggle` (each calls
`qs ipc call <target> toggle`).

Desktop widgets can be dragged with Super + Shift + left mouse once these
Hyprland binds are set (the bar watches its own move FIFO):

```
bind  = SUPER SHIFT, mouse:272, exec, hyprtk-bar-qt-widget-move start
bindr = SUPER SHIFT, mouse:272, exec, hyprtk-bar-qt-widget-move stop
```

A widget dropped against the right or bottom edge remembers that edge
(`anchor_x` / `anchor_y` in its config block), so it follows the edge when an
output changes size — a PiP/PBP switch or a resolution change — instead of
staying in the coordinates of the old screen. A widget that was not dropped
against an edge keeps its pixel position; anything that would fall outside a
shrunken screen is clamped on screen for display only and returns when the
screen grows back.

The whole widget layer also zooms with the screen: on a PiP-sized output the
widgets are drawn at `min(w/fullW, h/fullH)` of their authored size, with their
offsets keeping the share of the usable area they had (a right-edge column stays
on the right edge). The authored geometry — the largest size each output has
been seen at — lives in `~/.cache/hyprtk-bar-qt/widgets-area.json`, and the
config itself is never rewritten by the zoom.

Notifications (the `org.freedesktop.Notifications` daemon + toasts) are
**enabled by default**; only one process can own that bus name, so the bar kills
any competing daemon (dunst/mako/swaync/xfce4-notifyd) before registering. Opt
out with:

```sh
HYPRTK_BAR_QT_NOTIFICATIONS=0 hyprtk-bar-qt
```

(also settable via `notifications.enabled=false` in the Qt config).

Roadmap (see `CHANGELOG.md`): per-display desktop widgets, MPRIS media-control
polish, and further theme parity.

---

## Branding

<img src="docs/branding/palette.png" alt="hyprtk palette: cyan #02DEDE, magenta #FD4FB6, navy #000044, ink #05060B, white #F2F6FF, muted #8A93A6" width="100%" />

The mark is the suite's **v09** direction: an oversized `ht` monogram on an ink
field, a gradient ring, and the component glyph in a badge. The wordmark is
**KoblenzSerial Bold**, converted to outlines so no font install is needed.
The banner, icon and palette are generated from the brand kit described in the
[dotfiles README](https://github.com/hyprtk/dotfiles#branding).

---

## Part of the hyprtk suite

hyprtk is one desktop kept in twelve repositories: every one of them installs
or configures part of the same pywal-themed, Arch-first Hyprland setup.

| project | what it is |
| --- | --- |
| [**dotfiles**](https://github.com/hyprtk/dotfiles) | the desktop itself: the any-distro installer, the Hyprland Lua config, themes and 60+ scripts |
| [**hyprtk-bar-qt**](https://github.com/hyprtk/hyprtk-bar-qt) | the Qt6/QML (Quickshell) bar and everything it owns: launcher, notifications, tray, quick settings, desktop widgets |
| [**hyprtk-fm**](https://github.com/hyprtk/hyprtk-file-manager) | the Qt6/QML file manager, default for `Super+F` and `inode/directory` |
| [**hyprtk-editor**](https://github.com/hyprtk/hyprtk-editor) | the Qt Quick text editor, default for `text/plain` and `text/markdown` |
| [**hyprtk-term**](https://github.com/hyprtk/hyprtk-term) | the Qt Quick terminal: libvterm core, tabs, scrollback search, pywal palette |
| [**hyprtk-calc**](https://github.com/hyprtk/hyprtk-calc) | the Qt Quick calculator: exact decimal arithmetic, three modes |
| [**hyprtk-shot**](https://github.com/hyprtk/hyprtk-shot) | the screenshot tool: frozen overlay, crop grips, annotations, window picker, pin to screen |
| [**hyprtk-rec**](https://github.com/hyprtk/hyprtk-rec) | the screen recorder: wf-recorder/wl-screenrec, mixed audio, GIF, trim, HUD |
| [**hyprtk-system-manager**](https://github.com/hyprtk/hyprtk-system-manager) | the suite's System Settings: 25 searchable panels for hardware, users, appearance and the apps |
| [**config-manager**](https://github.com/hyprtk/hyprtk-hyprland-config-manager) | the Hyprland settings GUI, opened from the bar's Settings |
| [**hyprtk-usb**](https://github.com/hyprtk/hyprtk-usb) | writes a hyprtk ISO to a USB stick, with optional persistence |
| [**ISO creator**](https://github.com/hyprtk/Hyprtk-ISO-Creator) | builds the installable ISO: `airootfs`, package lists, first-run seed |

**This project is the bar** in that list; the desktop as a whole lives in
the [dotfiles](https://github.com/hyprtk/dotfiles) repository.
