# Changelog

## 0.43.36 — 2026-12-02

- **The desktop widgets scale with the screen.** On a PiP/PBP-sized output
  (1920x1080 on a 32:9 panel) the widget layer stayed full size, so the column
  and the free widgets looked twice as large as the desktop they sat on — only
  the snap group shrank. Every widget is now drawn at
  `min(curW/fullW, curH/fullH)` of its authored size, with its offset mapped
  through the share of the usable area it had, so the desktop reads as the same
  layout at a smaller scale. The full size is remembered per output — the
  largest geometry seen, in `~/.cache/hyprtk-bar-qt/widgets-area.json` — so a
  bar restart while PiP is on still knows it.
  - A free widget is a true zoom: the pill, its border, its text and its cog are
    drawn at the authored size and scaled, so nothing re-flows.
  - A snapped member's cell and gap are scaled (its content scales with the
    cell, as before) and the group's stored anchor is mapped through
    `travel_map`, so a right-edge column stays on the right edge and a
    bottom-left widget stays in the corner.
  - The stored config is never rewritten: switching PiP off returns everything
    to the authored layout. A drag made while zoomed is converted back to the
    authored space before it is saved — against the group's room for a snapped
    member (a full-height column has none, so it stays put), against the
    widget's own for a free one.
  - Backend: `widgets_layout.py area` records an output's full-size geometry;
    `layout --scale --ref` does the mapping; `layout` now also reports each
    group's own box (`gx/gy/gw/gh`) for the drag conversion.
- Verified live on DP-2 at 1920x1080: column 210x96 on the right edge, weather
  250x93 bottom-left, visualizer 210x60 mid-bottom, stable in both directions.
- Tests: 187.

## 0.43.35 — 2026-12-02

- **A snap group no longer shivers when the screen is small.** With PiP on
  (1920x1080) the widget column sat still but *jittered*: the same surfaces
  flipped between two cells about once a second, for ever. The cause was a
  feedback loop in the snap cell, older than the 0.43.34 work: `WidgetFrame`
  registered its **measured** natural size with the layout, the layout made the
  group's cell out of it, the cell scales the widget's content, and a scaled
  widget measures a different natural size — so the cell chased its own scale.
  `sysinfo` is the one widget whose natural width comes from its content, and
  an instrumented run showed exactly that: its width alternating 374 ↔ 351 as
  the cell alternated 348x191 ↔ 359x185, with ~1.3 `widgets_layout.py` runs a
  second, indefinitely.
  - The measured size is now registered only while the widget is **not**
    snapped. The layout already uses `max(config width, measured width)`, so a
    width set in Settings still grows the cell; re-measuring inside the group
    only ever fed the loop.
  - Verified live on DP-2 at 1920x1080: the column holds at the PiP right edge
    (1519,41 360x165), dragging still works (a drop against the edge records
    `anchor_x=right`), and no layout process runs while idle.

## 0.43.34 — 2026-12-02

- **A PiP/PBP switch no longer strands the desktop widgets in the middle of the
  screen.** Widget positions are stored in pixels, so a column on the right edge
  of a 3840x1080 panel is clamped to the PiP-sized (1920x1080) right edge — and
  that clamped position was what ended up saved. Switching PiP off then left the
  column half-way across the desktop, because nothing tied it back to the edge.
  Three changes:
  - **Free placements are clamped for display, not for storage.**
    `WidgetFrame` clamps a free widget's on-screen offset into the usable area
    (`freeX`/`freeY`), so nothing can hang off a shrunken screen; the stored
    margin is untouched, so the widget returns when the screen grows. The move
    hit-test uses the same values, so a clamped widget stays grabbable even when
    its margin is off-screen.
  - **A drop against the right/bottom edge records an anchor.** `WidgetMove`
    now tells `widgets_layout.py snap` when a drop landed on an edge
    (`anchor_x` / `anchor_y` in the widget block, and on the group anchor it
    re-positions). On any output size change the shell runs
    `widgets_layout.py refit` for the screen that changed and the group or
    widget follows its edge; a widget that was not dropped against an edge is
    never relocated, so the visualizer stays where it was put.
  - **Reload no longer bakes a derived position into the config.** The bar
    menu's Reload saved *every* live rect before reloading — including a layout
    that had been clamped to fit a PiP screen — so one Reload inside PiP
    destroyed the real arrangement permanently. It now saves only drops whose
    async write has not been confirmed yet (`WidgetMove.committed`).
  - The widget-surface rebuild that survives a mode change (`shell.qml`) waits
    for the refit to land, with a 2 s watchdog so a backend failure can never
    leave the widgets gone.
- Tests: 182 (new `ScreenRefit` cases cover the anchor maths, the config write
  path, and that a second pass is a no-op).

## 0.43.33 — 2026-11-30

- **pywal works on openSUSE again.** `scripts/fix-imagemagick-policy.sh` only
  matched `<policy domain="module" … TXT …>` on a single line, but Tumbleweed
  wraps the element (`domain="module"` on one line, `pattern="{MSL,…,TXT,…}"`
  on the next), so nothing was patched: every `wal` run spent ~3 minutes
  retrying palette sizes and then wrote no `colors.json` — a silent no-result.
  The match now tolerates the wrapped form, and the openSUSE policy location
  (`/usr/etc/ImageMagick-7/policy.xml`) is in the candidate list. Verified in a
  Tumbleweed container: 17 colours extracted, second run a no-op.

## 0.43.32 — 2026-11-27

- **Vendors hyprtk-term 0.2.9.** Copy and paste were dead in the terminal: its
  view methods (`copy`, `paste`, `selectAll`, `clearScrollback`, `zoom`,
  `kill`, …) were plain Python methods with no `@Slot`, so QML's call raised
  "is not a function" and Ctrl+Shift+C/V, the right-click menu, zoom and tab
  closing did nothing. The vendored copy carries the fix; the bar itself is
  unchanged.

## 0.43.31 — 2026-11-27

- **Vendors hyprtk-term 0.2.8.** The terminal's `applySettings` slot received
  its config as a `QJSValue`, so `dict(cfg)` raised and every launch ran on the
  dataclass defaults instead of the saved config (font size, opacity,
  scrollback). The vendored copy carries the unwrap; the bar itself is
  unchanged.

## 0.43.30 — 2026-11-27

- **The retired GTK bar is gone from the payload.** Four dead legacy copies in
  `scripts/` (`hyprtk-bar-menu-toggle.sh`, `-arc-toggle.sh`,
  `-clipboard-toggle.sh`, `hyprtk-bar-widget-move.sh`) were shadowed by the live
  `bin/hyprtk-bar-qt-*` helpers and nothing invoked them; removed. The shipped
  `config.json` also carried a dead `center.start_command` pointing at
  `~/.local/share/hyprtk-bar/scripts/...`, a tree the GTK bar owned and nothing
  creates any more — no code read the key, so it is dropped. Remaining comments
  and docstrings that still named the old bar now say what they mean (the bar,
  the bar repo). The GTK config migration shim is unchanged: `seed_from_gtk()`
  still reads `~/.config/hyprtk-bar/config.json` once, so an upgrade keeps its
  settings.

## 0.43.29 — 2026-11-27

- **Task-list icons resolve as soon as `DesktopEntries` has loaded.** A bar
  started with windows already open (a restart, not a fresh login) created their
  delegates before the desktop-entry list finished loading (~1 s), so
  `iconFor()` returned the generic `application-x-executable` fallback and the
  button kept it for the rest of the session: a function call is not a binding
  dependency, so nothing re-resolved it. `iconFor()` now reads
  `DesktopEntries.applications.values`, which makes `IconImage.source` a real
  binding — the entry list populating (or changing) re-resolves every icon.
  Verified by restarting the bar with three windows open: they showed fallbacks
  before and their own icons within a second after.

## 0.43.28 — 2026-11-27

- **A dead window can no longer leave a permanent task-list button.** Hyprland's
  `closewindow` event can be missed (an event-socket reconnect loses whatever
  closed while it was down) and Quickshell's `refreshToplevels()` only ever adds
  or updates — it never prunes — so a stale toplevel stayed in
  `Hyprland.toplevels` for the life of the `qs` process. The bar then drew a
  button for a window that no longer existed, and neither killing the app nor a
  QML reload cleared it: the Hyprland singleton outlives a reload, and only a
  new process starts from a clean `clients` poll. `Tasklist` now cross-checks the
  model against `hyprctl -j clients` every 15 s and skips entries Hyprland no
  longer lists, and calls `refreshToplevels()` for the inverse case (a missed
  open). Only toplevels that predate the poll may be pruned, and an unreadable
  poll hides nothing, so a window that opens while the snapshot is in flight is
  never dropped. Seen live with `pamac-tray`, which — with no XEmbed tray host in
  the session — creates an X11 window Hyprland announces and then loses the close
  for.
- **Task-list icons created before `DesktopEntries` had loaded keep their own
  icons** — fixed in 0.43.29; 0.43.28 still showed the generic fallback for a bar
  restarted with windows already open.

## 0.43.27 — 2026-11-26

- **Desktop widgets survive a monitor mode change.** Hyprland drops other
  clients' layer surfaces when an output reconfigures (a PiP/PBP switch, a
  resolution or rotation change), and Quickshell does not re-map a `PanelWindow`
  it did not create again: the widgets stayed gone until the bar was restarted.
  They now sit behind a `Loader` keyed on the screens' geometry signature, so a
  change in any output's size or scale rebuilds them. Verified on DP-2 at
  3840x1080 → 2560x1080: all seven widget surfaces come back without a restart.
  `tests/test_startup_cost.py` fails if `DesktopWidgets` is instantiated
  directly again.

## 0.43.26 — 2026-11-26

- Keep the vendored terminal's README screenshots (`docs/*.png`) with the
  snapshot; 0.43.25 dropped them by excluding the whole `docs/` directory.

## 0.43.25 — 2026-11-26

- Vendor **hyprtk-term 0.2.7**: paste truncation, cached scrollback copy,
  per-line search buckets, zoom preserved across settings reloads, master-fd
  lifecycle, one-call printable paste.

## 0.43.24 — 2026-11-26

- Vendor **hyprtk-file-manager 1.9.3**: share discovery passed
  `smbclient -U user%password`, so an SMB password was readable from
  `/proc/<pid>/cmdline` while the scan ran. Credentials now go to a `0600`
  auth file passed with `-A` and removed afterwards.

## 0.43.23 — 2026-11-26

Performance: the bar was burning a whole core and holding ~590 MB for surfaces
nobody was looking at.

- **Visualizer glow without the software blur.** `ctx.shadowBlur = 10` inside the
  per-frame `Canvas` paint blurred all 48 bars in software at 60 fps: measured at
  **88.9 % of one core**. The glow is now a `MultiEffect` GPU blur of the finished
  canvas, drawn behind the crisp bars: **3.3 %**, same look (bars stay distinct,
  the halo is slightly tighter).
- **Surfaces load on first open.** All 12 transient windows (QuickSettings,
  Settings, WidgetSettings, ArcMenu, BarMenu, StartMenu, Launcher, Themer,
  SysMonitor, NotificationCenter, Clipboard, About) were instantiated at startup;
  they now go through a sticky `SurfaceLoader`. RSS **591 → 473 MB** and the QML
  load time **577 → 276 ms**. ArcMenu still loads eagerly when the menu is
  enabled, because its FAB has to be on screen.
- **IPC toggles moved into `shell.qml`.** A keybind must work before the surface
  it opens exists, so the handlers can no longer live inside the surfaces.
  `qs ipc call settings configManager` still opens the config manager, via a
  `UiState.configManagerRequested` flag the Settings window consumes.
- **`monitor.py --light`** for the desktop widgets: they never display the
  process/thread counts, and that `/proc` scan was ~14 ms of every 1 s sample.
  The widgets now also request only the pages they actually show.
- `tests/test_startup_cost.py` guards both regressions (no eager surface, no
  `shadowBlur` assignment, every loader has an IPC target).

## 0.43.22 — 2026-11-26

- Vendor **hyprtk-file-manager 1.9.2**: the 1.9.x dialogs referenced theme
  tokens this app family does not define (`Theme.size()`, `radiusLg`,
  `controlFill`, `rowHover`, `dim`, `fontFamily`, `warn`/`ok`/`info`), so they
  drew with default fonts, invisible fills and colourless git badges. The tokens
  are now in `theme/Theme.qml`, and `scripts/qmlcheck.py` (dev-only) keeps the
  next one from shipping.

## 0.43.21 — 2026-11-26

- Vendor **hyprtk-file-manager 1.9.1**: fixes the 1.9.0 startup failure (dialogs
  referenced non-existent `TButton` / `TTextField` types and `ToolsDialog.qml`
  was missing a brace, so the shell config never loaded) and adds a headless
  boot check to the app's QA. `BUNDLING.md` now lists `scripts/bootcheck.sh`
  among the development-only files kept out of the vendored snapshot.

## 0.43.20 — 2026-11-25

- Vendor **hyprtk-file-manager 1.9.0**: archive browsing, tags and smart
  folders, git badges with a diff dialog, custom actions, duplicate finder /
  usage treemap / folder compare, remote locations, a read-only LAN share and
  local-LLM descriptions. The bar's installer provisions the same version.

## 0.43.19 — 2026-11-24

- **A theme change made outside the bar was ignored until the bar restarted.**
  The Qt override layer (`themeSource`, `themeAccent`, …) was read from
  `config.json` once at startup (`config/Config.qml` did not watch the file),
  so when `hyprtk-system-manager` wrote a new accent the running bar kept the
  old one. The override FileView now watches the file like the nested `theme`
  block and `BarConfig` already do, so an external writer re-themes the bar
  live. Verified: writing `themeAccent` from the settings app re-coloured the
  bar border (pure `#00ff00` → `#ff0000`) without a restart.

## 0.43.18 — 2026-11-23

- **"Log out" in the start menu did nothing.** The power entry ran
  `hyprctl dispatch exit`, which this Hyprland (0.57.2, Lua config) rejects —
  dispatch takes Lua only ("expected a dispatcher") — so the item closed the
  menu and ended nothing. It now uses `hyprctl dispatch 'hl.dsp.exit()'`, the
  same call the Ctrl+Q power menu and `mainMod + X` already use. Existing configs
  are repaired on the next bar start: `paths.repair_legacy_power()` rewrites only
  values that are *exactly* the dead string, so a custom command is never
  overwritten.


## 0.43.17 — 2026-11-20

- **Vendor hyprtk-file-manager 1.8.12** (byte-identical snapshot). The address
  bar no longer keeps stale text pinned in its editable box: navigating from
  the pane, sidebar, toolbar or the other pane now closes the box, and losing
  focus closes it too, so the bar always shows the folder that is open.

## 0.43.16 — 2026-11-18

- **Exact package names on openSUSE and Alpine.** Three entries in this
  installer only resolved as *capabilities*: `python3`/`python3-pip` and
  `pkg-config` on zypper, and `ninja` on apk. They work today because zypper and
  apk resolve provides, but the literal names are wrong — openSUSE ships
  `python313`/`python313-pip` and `pkgconf-pkg-config`, and Alpine's ninja is
  `samurai`. Now that T1/T2 are required to report zero `Extra (TODO)` rows, the
  names are the real ones.

## 0.43.15 — 2026-11-18

- **Vendor hyprtk-term 0.2.6** (byte-identical snapshot). The terminal no longer
  strands zsh's `PROMPT_SP` marker as a highlighted `%` above the prompt: it
  spawns the shell into the settled grid instead of resizing it four times
  during startup, and coalesces layout churn so a resize burst reaches the shell
  once.

## 0.43.14 — 2026-11-18

- **Vendor hyprtk-term 0.2.5** (byte-identical snapshot). Box drawing and block
  elements are now painted as geometry instead of coming from the font, so
  `opencode`'s logo, btop's frames and every other U+2500-U+259F art render
  correctly even though `JetBrainsMono Nerd Font Mono` ships only U+2588 of that
  range.

## 0.43.13 — 2026-11-18

- **Vendor hyprtk-term 0.2.4.** The bar installer now provisions the suite
  terminal alongside the file manager, so a bar-only install has a working
  **Terminal** quick link and "run in terminal" instead of a dead command. It
  sits at `vendor/hyprtk-term/` (byte-identical snapshot), installs to
  `~/.local/share/hyprtk-term` + `~/.local/bin/hyprtk-term` + a Terminal desktop
  entry, and is skipped in `--system` mode (the ISO installs it system-wide).
- libvterm is *not* managed here: the vendored installer checks for it and
  prints the package name per distro when it is missing.

## 0.43.12 — 2026-11-18

- **The terminal quick link follows `$TERMINAL`.** The shipped quicklink no
  longer hard-codes `alacritty`: an empty command makes `Quicklinks` resolve
  `$TERMINAL` (now `hyprtk-term`) and fall back to alacritty. The launcher's
  `run_in_terminal` resolves the same way, so "run in terminal" opens the suite
  terminal too.
- **Arc menu terminal entry** prefers `hyprtk-term` and falls back to alacritty
  with a one-line shell guard, since the arc menu executes its `command`
  verbatim.
- Vendor hyprtk-file-manager 1.8.11 (its "Open Terminal Here" prefers
  hyprtk-term as well).

## 0.43.11 — 2026-11-18

- **Vendor hyprtk-file-manager 1.8.10.** The file manager's window now sets
  `QS_APP_ID`, so it reports `hyprtk-file-manager` instead of Quickshell's
  default `org.quickshell`. The task list resolves its desktop entry again and
  shows the suite mark rather than the generic executable icon.

## 0.43.10 — 2026-11-17

- **New app icon.** The suite's v09 mark (monogram plus a bar badge) replaces
  the third-party `com.gitlab.jnuutinen.minimalmenu` icon. The installer copies
  it into the payload and writes the desktop entry with an absolute `Icon=` path.
- **Vendor hyprtk-file-manager 1.8.9** (icon and installer).

## 0.43.9 — 2026-11-17

- **Vendor hyprtk-file-manager 1.8.8.** The file manager's “Open With” dialog now
  lists every application, not just the ones registered for the file's MIME
  type, so apps without a `MimeType=` line (VectorCraft, for one) can be picked.

### Documentation

- The README and this changelog describe the project as one of the seven
  repositories that make up the hyprtk suite, with links to the rest of them and
  a note on how this one lands in the desktop.

## 0.43.8 — 2026-11-17

- **System-wide install mode (`--system`).** The installer can put the bar
  (shell, venv, scripts, launchers, desktop entry) under `/usr/local` for the
  live ISO, leaving per-user config/themes to first-run. The default per-user
  install is unchanged.
- **Vendor hyprtk-file-manager 1.8.7**, which adds the same `--system` mode.

## 0.43.7 — 2026-11-17

- **Editor quick link.** The quick-links row and the arc menu gain an **Editor**
  entry (`hyprtk-edit`), the suite's new text editor.

## 0.43.6 — 2026-11-16

- **Vendor hyprtk-file-manager 1.8.6.** Settings gains a “Side panel icon size”
  row for the file manager's Places/Devices/Network icons.

## 0.43.5 — 2026-11-16

- **Vendor hyprtk-file-manager 1.8.5.** Ctrl+wheel resizes the file manager's
  icons again (the old handlers were WheelHandlers, which never saw wheel
  events inside a Flickable), and the list view follows the icon size.

## 0.43.4 — 2026-11-16

- **Vendor hyprtk-file-manager 1.8.4.** The Places order is remembered across
  restarts again (list values coming back from the backend were being dropped).

## 0.43.3 — 2026-11-16

- **Vendor hyprtk-file-manager 1.8.3.** Closing the file manager window now
  ends its process instead of leaving a stray `hyprtk-fm` running behind an
  invisible window.

## 0.43.2 — 2026-11-16

- **Vendor hyprtk-file-manager 1.8.2.** Folder icons in the file manager now
  follow a wallpaper change again: icons are resolved to the colour variant the
  Papirus theme links them to, and the window re-fetches its rows (and sidebar
  places) when `papirus-folders` rewrites the theme.

## 0.43.1 — 2026-11-16

- **Fix the bar’s “Apps menu” quicklink.** It still pointed at the deleted
  `appsmenu.sh`, so clicking the app-launcher glyph did nothing. The shipped
  link now carries `action: "launcher"` and `Quicklinks.qml` toggles the
  in-bar launcher for it (same path as the `Super+D` keybind). The installed
  config is updated in place; no re-add needed.

## 0.43.0 — 2026-11-16

- **Launcher themes are now launcher-owned.** `data/LauncherTheme.qml` ports the
  ten old rofi variant palettes to QML (Hyprtk, Pywal, Aero, Clear, Glass,
  Inverse, Light, Liquid Glass, Negative, Reverse) plus **Follow bar theme**
  (default). No rofi rasi file is read; pywal still drives the accents, so
  wallpaper changes re-tint every variant. Select it in Settings → Launcher.
- **New Settings → Launcher page** for the `launcher` block: enabled, theme,
  width/height, grid columns/lines, icon size/theme, placeholder, matching
  (normal/regex/glob/fuzzy/prefix), case/tokenize/sort, hover/click/cycle,
  usage ranking, max results, mode enable/default, run/terminal/history,
  filebrowser, display and window formats. All writes go through the existing
  debounced `barsettings.py` path.
- **Rofi removed completely.**
  - Launcher: `appsmenu.sh`, `scripts/rofi/`, `sync-rofi-theme.sh` and the
    keybind fallback are gone; `Super+D` / `Super+Ctrl+Return` call
    `hyprtk-bar-qt-launcher-toggle` directly.
  - Themer: the Rofi page is gone; the Import “Browse…” picker is now a native
    QML folder browser (`pickdir.py` removed).
  - Menus ported from rofi to **gum**: power, wallpaper (both pickers),
    templates, Brave bookmarks, icon-colour selector, screenshot/grim and the
    Manjaro scrot helper. A new `installer/scripts/menu.sh` re-opens these in a
    floating `alacritty --class hyprtk-menu` terminal when launched from a
    keybind (no tty), with matching window rules in `hypr/windowrules.lua`.
  - `rofi` dropped from the bar installer extras, the distro package lists and
    the ISO package set; `configs/rofi` removed; docs updated.
- `launcher.terminal` now defaults to `alacritty` (rofi-sensible-terminal is
  gone).

## 0.42.0 — 2026-11-16

- **New in-bar application launcher, replacing the rofi apps menu.** A
  Quickshell overlay (`surface/Launcher.qml`) with five modes — applications
  (drun), categories, run, files (filebrowser) and windows — presented as the
  same 4×4 icon grid as `configs/rofi/config-apps-menu.rasi`. Rofi behaviour is
  preserved: hover-select, click accept, click-outside close, tokenized
  normal/regex/glob/fuzzy/prefix matching, case-smart, sort toggle, cycle,
  run history, and the documented keys (Ctrl+Return literal input,
  Shift+Return terminal, Shift+Delete history/close/hidden, Ctrl+space
  row-select, Ctrl+L file completion, Ctrl+grave case, Alt+grave sort,
  Page/Home/End, Ctrl+PageUp/Down columns).
- **Run mode lists `$PATH` executables** (or `run_list_command`), plus history;
  **Link/URL desktop entries** are resolved through a new `entry-info` backend
  helper; Shift+Delete clears run/app history.
- **New `launcher` config block** with rofi-compatible defaults (700×450, 4×4,
  Papirus-Dark, drun/run/filebrowser/window/categories, display/window
  formats, terminal/run templates, filebrowser command and hidden toggle).
  Config falls back to QML defaults, so existing configs need no migration.
- **Launcher icons now resolve correctly:** `bin/hyprtk-bar-qt` exports
  `QS_ICON_THEME` from `launcher.icon_theme` (default `Papirus-Dark`), since
  Quickshell reads QIcon's theme only at startup and otherwise falls back to
  broken hicolor lookups.
- `files.py list` gained `--hidden`; `TTextField` gained a `radius` property.
- **`Super+D` and `Super+Ctrl+Return` now call
  `hyprtk-bar-qt-launcher-toggle`** (dotfiles), with `appsmenu.sh` kept as the
  rofi fallback.

## 0.41.44 — unreleased

- **Bundled file manager is hyprtk-file-manager 1.8.1.** The vendored snapshot
  under `vendor/hyprtk-file-manager/` is refreshed: the sidebar's Network header
  no longer runs the `Network · scanning…` label underneath the refresh glyph
  (title and glyph are anchored to opposite edges, the title elides), and the
  glyph dims during a scan.
- The vendored snapshot is now taken from the published repo (`git archive`)
  rather than the working tree, so dev-only material (`tests/`, `PLAN.md`,
  `QA.md`, `scripts/qa.sh`) no longer ships inside it.

## 0.41.43 — unreleased

- **Tasklist no longer leaves a phantom button (one app showed up twice).** The
  model regrouped only when the toplevel *list* changed, but a window's `appId`
  and title arrive *after* it is mapped (XWayland especially late). A window
  grouped while its `appId` was still empty left an iconless button behind, and
  the real button appeared next to it — so one app looked duplicated. Every
  toplevel property change now bumps a revision the grouping reads, and windows
  with no `appId` and no title are skipped until they have one.
- **Quickshell source build works on Alpine again.** `QS_BUILD_DEPS[apk]` asked
  for `cli11`, which Alpine does not package (v3.24 has none in
  main/community/testing), and one unknown name makes the whole `apk add`
  transaction fail — so not even the Qt deps got installed and the build could
  never start. `cli11` is dropped from the apk list and, since CLI11 is
  header-only and Quickshell only `#include`s `<CLI/CLI.hpp>` (no
  `find_package`), the v2.7.2 headers are installed under `/usr/local/include`
  when the distro has no package for them.

## 0.41.42 — unreleased

- **Updates module now appears.** The shipped `config.json` writes the notifier's
  `script` as `~/.local/share/hyprtk-bar-qt/scripts/updates.sh`, and the
  allow-list check compared that literal string against absolute repo roots, so
  the module decided its script was untrusted and stayed invisible even with
  `enabled: true` and the widget placed in the layout. `~` (and `~/…`) is now
  expanded before both the check and the `Process` command, so existing configs
  work without migration.

## 0.41.41 — unreleased

- **hyprtk-file-manager 1.8.0 vendored.** Crisp Nerd Font glyphs and themed
  tooltips across every navigation/toolbar control, a correctly drawn search
  icon for the filter, and a **shared desktop clipboard**: file copy/cut uses
  the Wayland `x-special/gnome-copied-files` selection, so cliphist and other
  file managers see the same copy/cut selection.
- **Shared clipboard history.** Clipboard-history entries that are file
  selections (`x-special/gnome-copied-files`: a `copy`/`cut` header followed by
  `file://` URIs) are restored as a real file selection instead of plain text,
  so pasting them in the file manager or another file manager copies/moves the
  files.

## 0.41.40 — unreleased

- **hyprtk-file-manager 1.6.9 vendored.** Sidebar place order now saves
  immediately; the address-bar filter is enabled by default with a settings
  toggle; the grid is tighter and scales with the icon size; and `Ctrl` +
  scroll wheel resizes icons.

## 0.41.39 — unreleased

- **hyprtk-file-manager 1.6.8 vendored.** The **Open With…** dialog gains a
  **Remember as default** toggle: the chosen application is set as the default
  handler for that file type (via `xdg-mime`, with Gio and `mimeapps.list`
  fallbacks) and then opens the file.

## 0.41.38 — unreleased

- **hyprtk-file-manager 1.6.7 vendored.** Sidebar Places can be reordered with
  **Move Up** / **Move Down** (saved in config), and discovered LAN hosts show
  their NetBIOS/DNS machine name (e.g. `192.168.0.230` → **NAS**) instead of the
  IP.

## 0.41.37 — unreleased

- **hyprtk-file-manager 1.6.6 vendored.** The address bar reads friendlier —
  home shows as **Home** and mount paths collapse to the volume name (e.g.
  `/run/media/<user>/OneTouch` → **OneTouch**) — and clicking the bar now opens
  the editable path field.

## 0.41.36 — unreleased

- **hyprtk-file-manager 1.6.5 vendored.** The settings dialog now sizes to the
  window and scrolls its settings list, keeping the version label and Done
  button inside the panel.

## 0.41.35 — unreleased

- **hyprtk-file-manager 1.6.4 vendored.** Files and folders get type-aware
  Papirus icons (source, documents, media, archives, fonts, keys, 3D models,
  executables, special/XDG folders), and grid view shows real cached thumbnails
  for images, video and PDF. A **Grid thumbnails** setting toggles them.

## 0.41.34 — unreleased

- **hyprtk-file-manager 1.6.3 vendored.** Copy/paste no longer pastes older
  items: arrow keys move the selection with the cursor (`Ctrl`+arrows keep the
  selection), navigation and history changes clear the selection, and a
  selection pointing outside the current folder is pruned before copy/cut.

## 0.41.33 — unreleased

- **hyprtk-file-manager 1.6.2 vendored.** The right-click menu is grouped into
  thin-divided sections (Open, Edit, Create, Trash, Organize, Tools, Properties)
  and hides actions that do not apply to the current selection, so it is much
  shorter in normal use. All actions remain available.

## 0.41.32 — unreleased

- **hyprtk-file-manager 1.6.1 vendored.** The settings dialog now shows the
  running file-manager version in its bottom-left corner.

## 0.41.31 — unreleased

- **hyprtk-file-manager 1.6.0 vendored.** The file manager's right-click menu is
  now editable from Settings: show/hide and reorder every context-menu item,
  persisted with the rest of the configuration. The vendored snapshot carries
  runtime files only (planning docs and tests stay out).

## 0.41.30 — unreleased

- **hyprtk-file-manager 1.5.1 vendored.** Sidebar section headings (Places,
  Devices, Network) now use the item font size, with network host rows matching.

### Changed

- **Repository hygiene.** Planning docs, test suites and QA scripts are no
  longer tracked; the vendored file-manager snapshot now carries runtime files
  only.

## 0.41.29 — unreleased

- **hyprtk-file-manager 1.5.0 vendored.** Adds a settings dialog covering every
  editable preference (view mode, icon size, sort, hidden files, dual pane,
  preview, transfers), reachable from a sidebar gear, `Ctrl+,` or the command
  palette. Changes apply live and save automatically.

## 0.41.28 — unreleased

- **hyprtk-file-manager 1.4.0 vendored.** Adds the **Open With…** chooser,
  back/forward/up + Home at the top of the sidebar, a root warning banner in
  elevated windows, elevated **Open as Root** (file manager, not terminal),
  fully colored Papirus folder icons in every view, and restores the view/sort
  cyclers. The bar installer provisions this snapshot.

## 0.41.27 — unreleased

- **hyprtk-file-manager 1.3.0 vendored.** Network browsing now authenticates
  (GVfs share enumeration, keyring-backed mounts), network shares/folders can be
  added to Places, and hosts collapse/expand in the sidebar. The bar installer
  provisions this snapshot. The vendored snapshot now includes the file
  manager's README and INSTALL guide.

## 0.41.26 — unreleased

- **Bundled file manager installed.** `install.sh` now provisions the vendored
  hyprtk-file-manager 1.2.8 alongside HyprQuickFrame and pywal16: the app in
  `~/.local/share/hyprtk-file-manager`, the `hyprtk-fm` launcher, and the Files
  desktop entry. `--uninstall` leaves it in place because the standalone
  installer owns it.

## 0.41.25 — unreleased

- **hyprtk-file-manager 1.2.8 vendored.** The separate file manager is carried
  under `vendor/hyprtk-file-manager/`; the standalone installer remains the
  source of truth and the bar installer provisions it (0.41.26).
- **Hyprland Settings shortcut in the Settings dialogue.** A separated
  "Hyprland Settings" entry at the bottom of the sidebar launches the
  independent config-manager as a layer-shell Overlay, so it opens above this
  dialogue (which stays on the Top layer) instead of behind it. The entry shows
  a clear message when config-manager is not installed, and `qs ipc ... settings
  configManager` can trigger it for keybind/menu integration. The two apps stay
  independent — the bar only executes the launcher.

## 0.41.24 — unreleased

- **System Monitor opens under the sysmon module on every screen size.** The
  dialog used a fixed 920px width anchored at the module's left edge; when that
  overflowed the bar's 75%-width pill the clamp shoved the panel to the far-left
  edge (under the start button). It now sizes to the screen and lines its right
  edge up with the module (left edge when the module is on the left half), and
  falls back to the bar's right edge if the module never registered. The module
  also re-registers its anchor at click time, so a stale first-frame position
  can no longer persist.

## 0.41.23 — unreleased

- **No more boot-time theme/module flash.** The bar's first frame was drawn
  before its config and pywal palette had loaded, so it appeared with the
  fallback module layout and default colours, then snapped to the real ones a
  moment later. `BarConfig`, `Theme`, `MenuConfig`, `Widgets` and `Config` now
  load (and parse) synchronously before the first frame is rendered.

## 0.41.22 — unreleased

- **Folder colours follow the wallpaper reliably.** The pywal auto-match built
  its palette from a hard-coded 56-colour Catppuccin subset, compared the light
  Papirus hexes while recolouring `Papirus-Dark`, and matched in plain RGB, so
  neutral wallpapers landed on saturated pastels. It also skipped the update
  when a cached "last colour" matched, which went stale once a colour was
  applied from the Icons page or a helper script. The script now derives all 81
  folder colours from the installed theme, matches in CIE L\*a\*b\*, and reads
  the colour actually linked in the theme instead of a cache.
- **Documentation + housekeeping.** README documents the vendored
  HyprQuickFrame screenshots (modes, save/clipboard, swappy/satty editors,
  optional KDE Connect, pywal theme, NVIDIA no-freeze fallback and
  `HQF_FORCE_OVERLAY=1`), the seven desktop widgets, snap groups, the Disk
  two-column option and the current roadmap.
- **Planning notes are no longer shipped.** `PLAN*.md` is gitignored and the
  vendored `PLAN-HYPRQUICKFRAME.md` is untracked; plans remain local dev notes
  only.

## 0.41.21 — unreleased

- **NVIDIA best-effort screenshots.** `hyprtk-screenshot` detects NVIDIA
  (`/proc/driver/nvidia/version` or `nvidia-smi`) and defaults to the no-freeze
  `grim` + `slurp` path, avoiding the known Quickshell ICC/dual-GPU races,
  phantom-screen crashes and the direct-scanout latch; `HQF_FORCE_OVERLAY=1`
  opts back into the frozen overlay. When the installer builds Quickshell from
  source on NVIDIA it now passes `-DSCREENCOPY_ICC=OFF`, forcing wlr-screencopy.
  Documented in `PLAN-HYPRQUICKFRAME.md`; no NVIDIA hardware was available to
  validate this best-effort path.

## 0.41.20 — unreleased

- **Screenshot editor/sharing hardening.** Probes `satty`, `swappy` and `gradia`
  at startup and adds a **swappy** mode (the editor hyprtk installs on every
  distro; satty is absent from Debian/Ubuntu/Mint/Fedora/openSUSE). The Edit tab
  and floating toggle are hidden when no editor is installed, and
  `HQF_ACTION=edit` survives the probe.
- **KDE Connect share is gated on availability.** The share toggle is hidden
  when `kdeconnect-cli` is missing, and device-id parsing uses POSIX `awk`
  instead of GNU `grep -oP` (BusyBox/Alpine safe).
- **Gradia launch fixed** for Hyprland 0.55+ Lua dispatch: no more
  `hyprctl dispatch exec --`; it is launched detached with `setsid`.
- Verified on AMD: Edit tab/visibility, swappy capture → Ctrl+S → clipboard
  round-trip; no share toggle without kdeconnect. Patch set updated in
  `vendor/patches/hyprquickframe-hyprtk.patch`; Phase 3 marked done in
  `PLAN-HYPRQUICKFRAME.md`.

## 0.41.19 — unreleased

- **HyprQuickFrame vendored as the screenshot overlay.** The upstream project
  (MIT, pinned `a411411`) now lives in `vendor/hyprquickframe/` and is installed
  to `~/.local/share/hyprtk-bar-qt/hyprquickframe`; `bin/hyprtk-screenshot`
  launches it with `qs -p` (PATH-safe `qs` resolution, `grim` preflight).
  `grim` and `slurp` are added to EXTRAS for every package family.
- **No-freeze fallback for unsupported capture paths.** If `ScreencopyView`
  produces no frame within 2s (known NVIDIA/screencopy failures), the frozen
  overlay is replaced by a live `grim` + `slurp` capture (focused output/full
  screen when slurp is unavailable), with notifications and the usual save/temp
  behaviour. `HQF_FORCE_FALLBACK=1` skips the overlay; `HQF_FALLBACK_GEOM`
  overrides the selection (scripts/tests). `captureSource` is guarded against
  stale/phantom outputs.
- Requirements/design/GPU matrix documented in `PLAN-HYPRQUICKFRAME.md`; the
  local fallback patch is recorded in
  `vendor/patches/hyprquickframe-no-freeze-fallback.patch`.

## 0.41.18 — unreleased

- **Disk widget: optional two-column layout.** New `columns` option (1 or 2,
  default 1). In two-column mode the drives render in a grid and each drive's
  used/total size moves under the model name — a one-line glyph + name row
  keeps long model names readable at half width. When no explicit `width` is
  set, the widget defaults to 470 px in two-column mode (300 px otherwise).
  Exposed on **Settings → Widgets → Disk** and in the widget's cog dialog.

## 0.41.17 — unreleased

- **Fix**: snapped desktop widgets no longer get oversized type. A snap group
  scales each member's content to fill the uniform cell, so a narrower widget
  such as **Disk** or **Network** (300 px vs a ~430 px cell) had its fonts
  inflated by the same ~1.4x factor while **System Info** and **Resources**
  looked normal. Fonts (and glyph icons) now use a `textScale` capped at the
  widget's base size (`min(effScale, 1.0)`); geometry, bars and graphs still
  scale to fill the cell. Applied to every text-bearing widget, so all snap
  members share the same type aesthetic.

## 0.41.16 — unreleased

- **Per-widget settings.** Every desktop widget now shows a small cog in its
  bottom-right corner. Clicking it opens a dedicated settings dialog for that
  widget (`surface/WidgetSettings.qml`) — placement (position, layer, margins,
  size, radius, padding, scale, opacity, snap group/axis/order), colours
  (background / foreground / accent) and the widget's own options (clock faces
  and formats, weather city/units/fields, visualizer style/colour/source,
  disk/network/resources/sysinfo toggles).
  - Edits are written through `backend/hyprtk_bar_qt/barsettings.py` to the same
    `widgets.<id>` block used by **Settings → Widgets**, so both views stay in
    sync and the widget updates live (the config file is watched).
  - The option catalogue lives in `data/WidgetOptions.js`; `WidgetFrame` is
    shared, so all seven widgets get the cog without per-widget code.
  - Kept as a centred layer-shell panel (like the bar's Settings) rather than an
    anchored popup: QtWayland cannot reliably grab a popup from a layer-shell
    parent, which broke focus for text fields.

## 0.41.15 — unreleased

- **Fix**: the bar rendered **empty** (no module glyphs at all) on Qt < 6.9 —
  e.g. the Qt 6.8 bundled with the prebuilt Quickshell on Debian/Ubuntu/Mint.
  `Bar.qml` declared the module chooser as an inline component
  (`component ModuleChooser: DelegateChooser { … }`) used directly as a
  `Repeater` delegate. On Qt < 6.9 an inline component whose root is a
  `DelegateChooser` is not recognised as a delegate component, so the `Repeater`
  logged `Delegate must be of Item type` and created no items (0.41.14 resolved
  the earlier `DelegateChooser is not a type` error but not this). The chooser
  now lives in its own file, `bar/ModuleChooser.qml`, which resolves on every
  supported Qt version (6.0–6.8 and ≥ 6.9).

## 0.41.14 — unreleased

- **Fix**: the bar failed to load on distros with Qt < 6.9 (e.g. the Qt 6.8
  bundled with the prebuilt Quickshell on Debian/Ubuntu/Mint) with
  `DelegateChooser is not a type`. `Bar.qml` used `DelegateChooser` without
  importing its module — it only resolved by accident on Qt ≥ 6.9, where the
  type moved into `QtQml.Models` (pulled in transitively by `QtQuick`). The
  module is now imported explicitly as `Qt.labs.qmlmodels`, where the type lives
  on Qt 6.0–6.8, so it resolves on every supported Qt version.

## 0.41.13 — unreleased

- **Fix**: the tray context-menu popup (0.41.12) opened on top of the bar instead
  of below it — it anchored to the icon's bottom, which sits inside the bar. It
  now anchors at the bar's outer edge (offset by the icon's centring inside the
  bar + a 6px gap) and grows inwards from the icon, so it clears the bar and
  stays on screen. Its border is now `bar.border_width` (2px) to match the bar.

## 0.41.12 — unreleased

- **Themed tray context menu.** The right-click menu on a tray item was a native
  Qt platform menu (`QsMenuAnchor`), so it ignored the bar's pywal theme. It is
  now rendered by `components/TrayMenuPopup.qml` — a frosted panel matching the
  bar (rounded, `@accent2` border, hover highlight, dimmed disabled rows, check
  states and separators) — driven by `QsMenuOpener` over the item's DBusMenu.
  Submenus (e.g. nm-applet's *VPN Connections*) drill down in place with a Back
  row, since Quickshell popups don't map inside a Repeater. `data/TrayMenu.qml`
  holds the shared state; `bar/Bar.qml` declares the popup once.
  - The `//@ pragma UseQApplication` pragma is dropped again — it was only needed
    for the native menus — so the shell is back to a plain `QGuiApplication`.

## 0.41.11 — unreleased

- **Tray hover info.** Hovering a tray icon now shows what the app actually
  reports: the network indicator (nm-applet) shows the active connection,
  device, IPv4/gateway and live up/down rates; blueman shows the adapter state
  and the connected devices. Other items fall back to their title.
  - `backend/hyprtk_bar_qt/trayinfo.py`: toolkit-free sampler (nmcli +
    bluetoothctl + the shared `monitor_data.NetSampler` for the /proc rates),
    streamed as JSON lines; every reader degrades to `available: false` rather
    than raising.
  - `data/TrayInfo.qml`: singleton that runs it while the tray is enabled and
    formats the sample into tooltip lines; `data/Tooltips.qml` +
    `components/BarTooltip.qml` gained multi-line support for it.
  - Tests: `tests/test_trayinfo.py`.
- **Fix**: right-clicking a tray icon did **not** open its NetworkManager /
  DBusMenu context menu. `QsMenuAnchor.open()` is refused unless Quickshell runs
  in `QApplication` mode, so `shell.qml` now carries
  `//@ pragma UseQApplication` — the network indicator's own menu (Wi-Fi/VPN
  toggles, Connection Information, Edit Connections…) opens as before.

## 0.41.10 — unreleased

- **Themer — Lock Screen shows the whole lock config.** The page listed only the
  pywal colour fragment; it now renders every block of the active locker's config
  grouped and editable, plus the hypridle daemon:
  - **hyprlock** — the live pywal colours (`$lock_*`) *and* every block of
    `~/.config/hypr/hyprlock.conf` (`general`, `auth`, `animations`,
    `background`, `input-field`, each `label`).
  - **hypridle** — `~/.config/hypr/hypridle.conf` (`general` and each `listener`).
  Edits write back to the exact source line (key-guarded; colour values show a
  swatch). Writes are restricted to the known lock/idle files.

## 0.41.9 — unreleased

- **Fix**: the start-menu and quick-settings **Lock** button ran `swaylock`
  first. The shipped `config.json`'s `menu.power.lock` (`pidof swaylock hyprlock
  || swaylock || hyprlock`) shadowed the correct default (`Config.menuPower`,
  which routes through `~/.config/hypr/scripts/lock.sh` and prefers hyprlock),
  so locks initiated from the bar used swaylock and ignored the pywal-tinted
  `~/.cache/wal/hyprlock-colors.conf`. The default now matches the `menuPower`
  command (`pidof hyprlock swaylock || …/lock.sh || hyprlock || swaylock`).

## 0.41.8 — unreleased

- **Fix**: the widget boundary (0.41.7) made widgets unable to move — they
  snapped back on release. Two bugs: the `moveOver` binding looped (it read
  `WidgetMove.rects`, which `setGeometry` writes and which derives from the
  margin), and `Screens.focused` was used without calling it, so the clamp
  produced `NaN`. The clamp now runs only in the cursor/drop handlers, never in
  the binding.

## 0.41.7 — unreleased

- **Fix**: desktop widgets could be moved outside the screen — overlapping the
  bar or running off an edge. A boundary now keeps every widget inside an area
  inset from each screen edge by the bar height + 3px, enforced for free
  drags/drops (`WidgetMove`), pinned margins (`WidgetFrame`) and snap groups
  (`WidgetLayout`).

## 0.41.6 — unreleased

- **Fix**: the System Monitor's **Apps** page was broken. A QML binding loop in
  the process-list model (the model binding wrote the cache it also read) left
  the list blank, and the sampler backend was never re-told the active page, so
  the Apps process walk never ran — which also left **Launch / Kill / Force
  kill** with nothing to act on. The list is now rebuilt outside the model
  binding, the sampler restarts when the dialog crosses the Apps boundary, and
  the action bar is pinned below the list so the buttons are always visible
  (no scrolling).
- **Add**: the start menu now asks for confirmation (Yes / No) before **Log
  out**, **Restart** or **Shut down**, so an accidental click can no longer end
  the session. Lock and the other footer buttons stay immediate.

## 0.41.5 — unreleased

- **Fix**: left-clicking the nm-applet tray icon (the NetworkManager indicator)
  did nothing — its `activate()`/menu is a no-op under a Quickshell SNI host. It
  now opens `nm-connection-editor`, matching the GTK bar.

## 0.41.4 — unreleased

- **Fix**: clicking a task in the task list did nothing (focus / minimise /
  close all failed). Quickshell reports `HyprlandToplevel.address` as hex
  **without** the `0x` prefix, but the Hyprland dispatchers expect it **with**
  the prefix, so every `address:…` dispatch failed with `hl.focus: window not
  found`. Addresses are now normalised (`0x` prepended when missing) in the
  `Hypr` dispatch helper.

## 0.41.3 — unreleased

- **Fix**: the quick-settings Bluetooth toggle could not enable Bluetooth —
  `bluetoothctl power on` failed with `org.bluez.Error.Failed` while the adapter
  was rfkill **soft-blocked** (its out-of-the-box state on many systems).
  Enabling now clears the soft block first (`rfkill unblock bluetooth`) before
  powering on; disabling is unchanged. The GTK bar had the same bug.

## 0.41.2 — unreleased

- **Fix**: the clock's calendar popup overlapped the bar — it was anchored to
  the clock label's bottom edge (which sits mid-bar), so it started inside the
  bar. It is now window-anchored to the bar's bottom edge with a 6px gap, centred
  on the clock, matching the GTK bar's popup placement.
- **Fix**: the calendar used `panelOpacityStrong` (≥0.96) instead of the bar's
  configured opacity, so it read as a separate surface. It now shares the bar's
  effective opacity via a new `Theme.barOpacity` token (also used by `Bar.qml`).

## 0.41.1 — unreleased

- **Fix**: `Theme.onAccent` / `Theme.onDanger` were invalid QML property names —
  QML parsed `onAccent` as a signal handler for the existing `accent` property,
  so the whole shell failed to load (`Cannot assign a value to a signal`).
  Renamed to `Theme.textOnAccent` / `Theme.textOnDanger`.

## 0.41.0 — unreleased

Full review pass: bugs, security, performance and look & feel consistency.

- **Fix**: the DIMM slot cache raised `NameError` (`DIMM_TTL`) on every cached
  read; added the constant and a regression test.
- **Fix**: `Sparkline` plotted up to 60 history points across a fixed 40 slots
  (line ran past the right edge); it now tracks the value count.
- **Fix**: quick-settings volume/mic/brightness sliders desynced from the real
  value after a drag; state is re-applied on refresh and on each reader.
- **Fix**: the SysMonitor kill-confirm scrim let clicks fall through to the
  process list; it now swallows input.
- **Fix**: start-menu default pins/recommended never resolved (case mismatch);
  `byId` is now case-insensitive.
- **Fix**: backend `Process` failures (dimm read, main streamer, theme/rofi sync,
  start-menu writes) are surfaced instead of leaving stale UI.
- **Security**: swaylock config writes reject newline/`=` injection and write
  atomically via `mkstemp`; theme import rejects `.`/`..` names and confines
  `@import` to `$HOME`; non-dict JSON is rejected in config/bar-settings.
- **Perf**: `/sys/class/hwmon` walk TTL-cached; `top_processes` reads
  `/proc/<pid>/status` once; KbState poll slowed to 2 s and gated on visibility;
  drag cursor poll relaxed; About's processes start lazily.
- **Robustness**: `/proc` read failures no longer kill the sysmon streamer;
  timeouts added to the rofi picker and clipboard helpers; broad excepts narrowed.
- **Look & feel**: shared `Theme` tokens (panel opacity, radii, `onAccent`/
  `onDanger`, interaction/border alphas, scrim); unified panel/menu opacity,
  radii, borders and insets; hardcoded colours → theme tokens; panel fonts follow
  the configured size while keeping their hierarchy; unified motion; new
  `MeterBar`/`ChipButton` components; `TButton`/`TTextField` reuse.
- **Shell/install**: the widget-move FIFO no longer blocks with no reader;
  `install.sh` stages subtrees before swapping (no half-deleted tree), guards
  empty vars, builds package lists as arrays and writes a safe desktop `Exec`.

## 0.40.0 — unreleased

Bar opacity ↔ widgets linking.

- The Theme Manager "Bar opacity" slider now steps in **5% increments**
  (stepSize 0.05).
- Changing the bar opacity now **syncs every desktop widget's opacity** to match
  (Themer and Settings sliders; via `widgets_layout.py set-opacity`).
- Widget colours now follow the bar's **resolved** theme
  (background/foreground/accent — manual, imported or pywal) instead of reading
  pywal directly, so switching the bar theme repaints the widgets too. A
  per-widget colour override still wins.

## 0.39.0 — unreleased

Theme Manager import browse + arc menu interactions.

- **Theme Manager → Import**: added a **Browse…** button that opens a rofi
  folder picker (`backend/.../pickdir.py`) and fills the path field.
- **Arc menu**:
  - The FAB now **left-clicks to open/close the items** (fan in/out) and
    **middle-clicks to close** the menu, instead of any click closing it.
  - Respects `arcmenu.enabled` (it drives `visible`).
- **Keybind helpers** (`hyprtk-bar-qt-*-toggle`) now target the **running**
  instance (they resolve the live root via `pgrep`), so hotkeys work whether the
  bar runs from the installed dir or a dev checkout — previously they always
  addressed the installed copy and missed the running bar.

## 0.38.0 — unreleased

- Fixed the bar right-click menu opening shifted left: `barMenuX` is the cursor
  x relative to the bar window, but the menu is anchored to the screen, so the
  bar's left inset is now added (and the menu is clamped on-screen). It opens
  right under the cursor.
- Settings & Themer: the animated accent border is now drawn **on top** of the
  sidebar + content instead of behind them, so it reads the same on every edge
  (the sidebar used to cover the left/top-left/bottom-left) and animates all
  around.

## 0.37.0 — unreleased

About dialog, settings toggles, and the Modules/Widgets pages.

- Removed all GTK references from the About box.
- Added live version readouts: **hyprtk-bar-qt** (from `__init__.__version__`),
  **Qt** (`qmake6 -query QT_VERSION`) and **Quickshell** (`qs --version`).
- Settings toggles now render as traditional radio buttons (ring + inner dot)
  instead of a square tick box; the check glyph (which fell back to a broken
  `8`) is gone.
- **Modules** and **Widgets** pages rebuilt as clean accordion cards: one card
  per module/widget with a readable name, its Enabled/On toggle, placement and
  reorder controls on the header row, and a chevron that reveals its options
  (grouped as Placement / Colours / Options) — instead of a dense list followed
  by a disconnected wall of controls.

## 0.36.0 — unreleased

Wallpaper thumbnails are cached — the Theme Manager opens with every thumbnail
visible instantly.

- **Thumbnail cache** in the Qt bar's own tree (`~/.cache/hyprtk-bar-qt/thumbs/`):
  `wallpapers.py scan` now returns `{path, thumb}` items and generates missing
  thumbnails (PIL, falling back to ImageMagick/vips). The Wallpaper grid no
  longer decodes full-resolution images (up to ~30s for a large folder).
- **Pre-built on install**: `install.sh` runs `wallpapers.py build-thumbs` for
  the configured wallpaper folder, so thumbnails are ready on first open.
- The `wallpaper` quicklink is renamed to **Theme Manager** (it opens the
  themer); `install.sh` migrates the label.

## 0.35.0 — unreleased

**Fully separated from the GTK `hyprtk-bar`.** The Qt bar now owns its own
scripts, themes, caches and runtime channels instead of reaching into the GTK
bar's tree.

- **Own runtime tree**: scripts + rofi config are vendored into the repo
  (`scripts/`) and installed to `~/.local/share/hyprtk-bar-qt/scripts/`
  (`appsmenu.sh`, `change-icons.sh`, `wallpaper-colors.sh`, `updatewal-awww.sh`,
  `updates.sh`, `installupdates.sh`, `sync-rofi-theme.sh`, `wal-watcher.sh`,
  `rofi/`, …). `Themer`, `Updates`, `icons`, `wallpapers` all point there.
- **Own themes/widget-themes**: the 9 bar themes and the clock widget themes are
  vendored (`themes/`, `assets/widgets/clock/`) and installed to
  `~/.config/hyprtk-bar-qt/{themes,widget-themes/clock}/`.
- **Own caches**: `~/.cache/hyprtk-bar-qt/` (`weather.json`, `dimm.json`,
  `gpu.json`, `cava-hyprtk.conf`).
- **Own runtime channels**: the widget-move FIFO is `hyprtk-bar-qt-widget-move.fifo`
  and the keybind lock is `hyprtk-bar-qt-<uid>.lock` (no longer shared with the
  GTK bar). New `startmenu` IPC + `hyprtk-bar-qt-menu-toggle` helper.
- **install.sh** lays down the scripts/themes/widget-themes and rewrites any
  `hyprtk-bar/scripts` command paths in the Qt config to the Qt tree.
- **Hyprland config** (`keybindings.lua` / `autostart.lua`) switched to bar-qt:
  Super+Space → `hyprtk-bar-qt-menu-toggle`, Super+D / Super+Ctrl+Return →
  `~/.local/share/hyprtk-bar-qt/scripts/appsmenu.sh`, Super+Shift+W → its
  `updatewal-awww.sh`, Super+Ctrl+C/M → the Qt clipboard/arc toggles,
  Super+Shift+LMB → `hyprtk-bar-qt-widget-move`, autostart launches
  `hyprtk-bar-qt`.
- The GTK config is still read **once** for first-run migration (`paths.py`),
  but nothing else crosses over.
- **Quicklink fix**: the `apps` quicklink now runs its configured command
  (`appsmenu.sh` → rofi drun) instead of opening the Qt start menu.

## 0.34.0 — unreleased

Optional extras and remaining parity polish (the non-blocking frontier from the
0.33.0 session).

- **Media (MPRIS) module** — new optional `media` bar module (`bar/modules/Media.qml`)
  built on Quickshell's MPRIS service: now-playing text plus previous / play-pause /
  next controls, a hover tooltip (title · artist · album) and right-click to raise
  the player. Hidden when no player is present. Config block `media`
  (`enabled` / `show_controls` / `show_text` / `max_length` / `text_width`) with a
  Modules-page editor; place it left/center/right like any other module. Note: the
  reference GTK bar has no media module — this is purely additive.
- **Snap groups: full GTK layout parity** — each member's content now scales to fill
  the uniform cell (`SNAP_SCALE_MIN/MAX` 0.4/2.0 × `SNAP_FIT_MARGIN` 0.97; consumed
  via `WidgetFrame.effScale`), and a dropped widget becomes the group anchor so it
  stays where released while the others reflow (mirrors GTK `_snap_anchor`). The
  inter-member gap is now `SNAP_GAP=10` (was 8) to match the GTK bar.
- **Weather forecast fits one row** — the forecast cells shrink (`forecastCellW`)
  to the widget's actual width so a snap cell shrunk to the usable area still shows
  the whole forecast in one row instead of wrapping.
- **Start-menu places** — added **Games** to the Win7 places and **Trash** /
  **Network** to the Plasma file-browser sidebar; URI places (`network:///`) open in
  the desktop file manager, local places browse in-menu.

## 0.33.0 — unreleased

Widget parity, drag-to-snap, and border widths.

- **Drag-to-snap**: dropping a widget next to another joins them into a snap
  group (`widgets_layout.snap`, `SNAP_DIST=28`, axis detection) and the group
  reflows to a uniform cell so the smaller widgets resize to the largest.
  `WidgetMove` now passes the on-screen rects so the nearest neighbour is
  chosen and members are ordered along the axis.
- **Snap cell sizing**: widgets register their **natural** (unconstrained)
  size, so the snap cell = the largest natural member instead of collapsing to
  the last constrained height (sysinfo is no longer squashed).
- **Border width**: new top-level `border_width` (default **2**) drives the bar,
  the dialogue panels and the desktop-widget borders. Added a "Border width
  (bar & panels)" spin on Settings → Bar. The bar keeps a 2px border even when
  the border animation is off.
- **Animated dialogue borders**: Settings / Themer / SysMonitor / Clipboard /
  Notification Center / Quick Settings / Start Menu / Bar Menu / About now draw
  a 2px border that cycles accent↔accent2 like the bar (new `data/Chrome.qml`,
  honouring `theme.border_animation` + the UI-animations switch and the real
  Hyprland animation speed).
- **Widget content parity with GTK**:
  - Weather: details read "Humidity X%" / "Wind X km/h", temp shows "13°", and
    the forecast is a horizontal day/icon/hi-lo row that **wraps** (and widens
    the widget) so a 7-day forecast is never clipped.
  - SysInfo: glyphs pinned to the Nerd Font (restores the Uptime clock glyph)
    and the widget sizes to its content so long CPU/GPU model names aren't cut.
  - Resources: label dim / value accent (was reversed); SysInfo/Network/Disk
    font sizes, weights and accent colours aligned to the GTK theme.

## 0.32.0 — unreleased

Desktop-widget fixes.

- **Drag now sticks**: `widgets_layout.set_position` clears the widget's
  `snap_group` when it is moved, so a dragged widget is detached from its snap
  group instead of snapping straight back (matches the GTK bar's `_detach`).
- **Drag keeps working after the first move**: `WidgetFrame` only re-registered
  its hit-test rect on width/height/`hasOver` changes, so after a move (which
  changes the margin) the rect went stale and the widget could no longer be
  grabbed. It now re-registers when the effective position changes too.
- **No more drop "boomerang"**: on release the move override was dropped
  immediately, so the widget snapped back to its old margin for a frame while
  the async save landed, then jumped to the new spot. The dropped position is
  now held (`WidgetMove.committed`) until the config reload confirms it.
- **Clock content centred**: the clock's time/date used `Layout.alignment:
  Qt.AlignHCenter`, which did not centre them; they now fill the column with
  `horizontalAlignment: Text.AlignHCenter`, so they sit centred in the widget.
- **Snap groups actually apply**: `data/WidgetLayout.qml` re-ran its backend
  with a stale (empty) config because the `Process` started before the config
  binding settled; it now reloads explicitly on config/size changes, and feeds
  the backend each widget's **measured** size so auto-height widgets no longer
  collapse onto each other (uniform cell = tallest member), scaled/clamped to
  fit the monitor.
- **Clock widget theming**: `ClockWidget` passed an empty override colour to
  `WidgetFrame`, which QML treats as opaque black — hence black-on-charcoal.
  Empty overrides now fall back to `transparent` like every other widget, so the
  clock uses the same pywal background/foreground/accent.

## 0.31.0 — unreleased

Separate config from the GTK bar.

- **Own config file**: the Qt bar now reads and writes
  `~/.config/hyprtk-bar-qt/config.json` exclusively (`data/BarConfig.qml`,
  `data/MenuConfig.qml`, `data/Widgets.qml`, `theme/Theme.qml`,
  `config/Config.qml`) instead of sharing `~/.config/hyprtk-bar/config.json`
  with the GTK bar, so the two can be configured independently.
- **First-run migration**: the launcher (`bin/hyprtk-bar-qt`) and `install.sh`
  build the Qt config from the GTK config (full bar schema), re-applying any
  Qt-only keys from an existing legacy Qt config, so an existing setup carries
  over before the two diverge (new `backend/.../paths.py`).
- **`Config.animations` → `Config.uiAnimations`**: the Qt-only "UI animations"
  toggle no longer clashes with the shared `animations` block (mode/speed) now
  that both live in one file.
- Backends repointed at the Qt config: `barsettings.py`, `menu.py`,
  `widgets_layout.py`, `hypr_animations.py`.

## 0.30.0 — unreleased

Themer parity + arc keybind.

- **Notifications on by default**: the `org.freedesktop.Notifications` daemon is
  now enabled automatically (competing daemons — dunst/mako/swaync/xfce4-notifyd
  — are killed so the bar owns the bus name); opt out with
  `HYPRTK_BAR_QT_NOTIFICATIONS=0` or `notifications.enabled=false`.
- **Themer — Wallpaper**: search, "Apply Selected" + "Random" buttons, selectable
  thumbnails (single-click selects, double-click applies), and a rescan that also
  refreshes the current-wallpaper preview.
- **Themer — Pywal**: 16-colour palette grid (was 7), click-to-inspect, special
  background/foreground swatches, wal dir + re-run + refresh, and the saved
  colour-scheme list from `~/.cache/wal/schemes` (click to apply).
- **Themer — Bar Themes**: 16-colour palette swatches (was 7).
- **Themer — Lock Screen**: lists every setting from the active lock config
  (swaylock or hyprlock) with editable values + colour swatches, plus re-apply.
- **Themer — Icons**: current folder colour + preview row, the 25 Papirus preset
  grid (with folder SVGs), custom hex, and the pywal auto-match button.
- **System monitor**: glyphs pinned to the Nerd Font family (were rendering via
  fallback); new `sysmon` IPC handler.
- **Arc menu**: `signal_bridge.py` handles the dotfiles' `Super+Ctrl+M` keybind
  (SIGUSR2 to the lock-file PID) to the Qt bar, so it opens without a Qt-specific
  bind.
- New toolkit-free backends: `pywal.py`, `icons.py`, `lock.py`, `signal_bridge.py`
  (+ tests).

## 0.29.1 — unreleased

Desktop-widget move fixed.

- `backend/.../widget_move.py` now watches the **shared** control FIFO
  (`hyprtk-bar-widget-move.fifo`), so the existing `Super + Shift + left mouse`
  bind (which calls `hyprtk-bar-widget-move.sh`) drives the Qt bar too —
  previously the bind reached only the GTK bar and, with no reader, the write
  blocked. Also arms `PR_SET_PDEATHSIG` so a killed bar no longer leaves
  orphaned FIFO readers (which raced over the command).
- `bin/hyprtk-bar-qt-widget-move`: writes to the shared FIFO and opens it
  read-write so it never blocks when no bar is running.

## 0.29.0 — unreleased

Bar icons standardised on Nerd Font glyphs.

- **All bar glyphs pinned to a Nerd Font family** (`BarConfig.glyphFont`,
  default `Symbols Nerd Font`, overridable via `quicklinks.glyph_font`) instead
  of relying on per-codepoint font fallback — which rendered some glyphs wrong
  or blank (e.g. the start button).
- **Text/unicode symbols → glyphs** (matching the GTK bar): start button now
  reads the shared `center.start_glyph` (`\uf015`), quick settings `\uf013`,
  sysmon `\uf2db`/`\uefc5`, kbstate `\uf023`/`\uf11c`, updates `\uf0ab`,
  net `\uf063`/`\uf062`, arc button `\uf0e7`.
- **System tray** draws a per-item glyph chosen from the SNI id/icon/title
  (e.g. nm-applet's wired vs wireless icon → ethernet vs Wi-Fi glyph, blueman →
  bluetooth glyph, dimmed when disabled) instead of the app-provided pixmap.

## 0.28.0 — unreleased

Dialogue polish: floating panels.

- **Settings / Themer / About** converted from `FloatingWindow` (xdg toplevels,
  which Hyprland tiles) to centred layer-shell `PanelWindow`s, so they float
  over the desktop like the bar's other panels (own rounded background + border,
  same reveal animation). Sidebars round their left corners to match.
- **IPC toggles**: `settings`, `themer` and `about` surfaces gain `IpcHandler`s
  (`toggle`/`open`/`close`), matching `clipboard`/`arcmenu`; new
  `bin/hyprtk-bar-qt-settings-toggle` and `bin/hyprtk-bar-qt-themer-toggle`.

## 0.27.0 — unreleased

Dialogue parity round 2.

- **Animated bar border**: `Bar.qml` animates its border colour when
  `theme.border_animation` is on, at the `animations` mode/speed (low/high/
  custom) — matching the GTK bar.
- **Quick Settings**: adds the microphone slider + mute (wpctl
  `@DEFAULT_AUDIO_SOURCE@`) alongside volume/brightness/Wi-Fi/Bluetooth.
- **Bar menu**: adds "About hyprtk-bar" and a themed `surface/About.qml`.

## 0.26.0 — unreleased

Look-and-feel parity with the GTK bar.

- **Themed controls**: `components/TButton|TTextField|TComboBox|TCheckBox|
  TSpinBox|TSlider` replace the raw QtQuick Controls (no more default white
  boxes/buttons); swapped in across every dialog.
- **Shared bar geometry/layout**: `shell.qml`, `Bar.qml` and the overlay margins
  (sysmon/clipboard/notification center/bar menu) now read the shared top-level
  config (`position`/`height`/`gap_in`/`gap_out`/`radius`/`opacity`/`width`/
  `align`) and the shared `layout` block — the Qt bar now renders at the same
  2880×38 / 75% / centred geometry as the GTK bar.
- **Shared quicklinks**: `Quicklinks.qml` reads the shared `quicklinks.links`
  (icon/command/command_right/command_middle + `icon_size`), with id-based
  surface actions (apps/cliphist/wallpaper).
- **Settings rewritten** to edit `~/.config/hyprtk-bar/config.json` via
  `backend/.../barsettings.py` (debounced atomic patches): full Bar / Themes /
  Fonts / Animations / Arc Menu / Menu / Quicklinks / Modules / Widgets pages.
- Tests: `tests/test_barsettings.py`.

## 0.25.0 — unreleased

Parity pass 22: desktop-widget drag (move mode).

- `backend/.../widget_move.py`: a FIFO streamer (`hyprtk-bar-qt-widget-move.fifo`)
  that relays `start` / `stop` from a Hyprland bind.
- `data/WidgetMove.qml`: while moving, polls `hyprctl cursorpos` and offsets the
  widget under the cursor; on release persists its free `margin_x/y` via
  `widgets_layout.py set`. `WidgetFrame` registers its rect and applies the
  move override (move > snap > config).
- `bin/hyprtk-bar-qt-widget-move`: writes start/stop to the FIFO (bind Super +
  Shift + left mouse press/release).
- Tests: `widgets_layout.set_position`.

## 0.24.0 — unreleased

Parity pass 21: desktop-widget snap groups.

- `backend/.../widgets_layout.py`: lays out widgets sharing a `snap_group` along
  `snap_axis`, ordered by `snap_order`, in a uniform cell.
- `data/WidgetLayout.qml` + `WidgetFrame` read the override per widget id, so a
  configured snap group is positioned and sized together.

## 0.23.0 — unreleased

Parity pass 20: per-module `enabled` flags.

- Modules honour the shared `enabled` key from their config block (workspaces,
  clock, sysmon, updates, window, tray, quicksettings, notifications, themer,
  quicklinks, arcmenu): a disabled module is hidden.
- `notifications.enabled` also gates the daemon.

## 0.22.0 — unreleased

Parity pass 19: live surface animations.

- Overlays (quick settings, system monitor, notification center, clipboard,
  start menu, bar menu, settings, themer) fade + slide in on open, gated by the
  `animations` switch and `animationDuration`.

## 0.21.0 — unreleased

Parity pass 18: arc-menu config + animation.

- `surface/ArcMenu.qml` reads the shared `arcmenu` block: position, radius,
  fab/item size, margin, colours (`use_pywal` / fab_color / item_color),
  `animation_time` (gated by the `animations` mode) via animated fan
  transitions, `close_on_click`, items, and `enabled`.
- `ArcButton` hides when `arcmenu.enabled` is false.

## 0.20.0 — unreleased

Parity pass 17: Plasma in-menu file browser.

- `surface/StartMenu.qml`: the plasma layout gains Applications / Computer /
  Recently Used tabs; Computer is an in-menu file browser (places sidebar,
  back/up/path nav, directory listing, click to enter folders or open files).
- `backend/.../files.py`: directory listing (dirs first, hidden skipped).
- Tests: `tests/test_files.py`.

## 0.19.0 — unreleased

Parity pass 16: small config/placement completions.

- Desktop widgets: a usable-area clamp keeps every widget clear of the bar
  (whichever edge it is on).
- `notifications` config (`max_stored`, `default_timeout`) is honoured by the
  center + toasts.
- `font` family/size now also applied to the tasklist, kbstate and quicklinks
  modules; `BarConfig` exposes the `notifications` / `arcmenu` blocks.

## 0.18.0 — unreleased

Parity pass 15: in-bar Matuwall TOML editor (themer complete).

- `surface/Themer.qml`: the Matuwall page is now a full form (every schema
  section: general/window/input/animation/grid/thumbnail/colors/backends/hooks)
  with bool/int/str/choice/list controls and Save.
- `backend/.../matuwall.py`: reads/parses `~/.config/matuwall/config.toml`,
  writes through the pywal symlink and rewrites existing template key lines
  (preserving comments, skipping pywal-rendered colour keys). Ported from the
  GTK themer.
- Tests: `tests/test_matuwall.py`.

## 0.17.0 — unreleased

Parity pass 14: shared bar config (module options, font, monitors).

- `data/BarConfig.qml`: reads the shared hyprtk-bar config blocks.
- `shell.qml`: the `monitors` selector (`primary` / `all` / `[connector, …]`)
  now controls which screens show the bar.
- `workspaces` (show_empty, max), `clock` (strftime `format`), `updates`
  (interval + scripts), `window` (max_length/width) and `tray` (icon_size)
  options are honoured; `font` family/size applied to the clock, workspaces,
  active-window, net, updates, sysmon and tray modules.

## 0.16.0 — unreleased

Parity pass 13: start-menu categories + places.

- `surface/StartMenu.qml`: the whisker sidebar now lists the app categories
  (Accessories / Development / … from the XDG categories), and the win7 layout
  gains a Places panel (Documents / Pictures / Music / Videos / Computer).

## 0.15.0 — unreleased

Parity pass 12: start-menu layouts + favourites/recents.

- `surface/StartMenu.qml`: layout variants (whisker / win7 / win11 / plasma),
  a whisker sidebar (All / Favorites / Recently Used) + recent panel, an app
  list or grid per layout, favourite toggles, and a power footer.
- `data/MenuConfig.qml`: reads the shared hyprtk-bar `menu` block.
- `backend/.../menu.py`: favourites/recents store (atomic writes into the shared
  config) — `record` / `favorite` / `unfavorite` / `get`.
- Tests: `tests/test_menu.py`.

## 0.14.0 — unreleased

Parity pass 11: visualizer + clock dials (desktop widgets complete).

- `surface/widgets/VisualizerWidget.qml` + `backend/.../visualizer.py`: cava
  raw-ascii levels streamed as JSON (synthetic fallback when cava is absent),
  drawn on a Canvas as bars / wave / mirror / dots / glow with accent / pywal /
  gradient / custom colours.
- `surface/widgets/ClockWidget.qml`: `dials` style — a Canvas analog face
  (ticks + hour/minute/second hands) alongside the existing digital/text.
- All seven desktop widgets now have a Qt implementation; only drag / snap /
  usable-area placement remains.

## 0.13.0 — unreleased

Parity pass 10: weather + sysinfo desktop widgets.

- `surface/widgets/WeatherWidget.qml` + `backend/.../weather.py`: Open-Meteo
  geocode + current/daily forecast (keyless), cached to
  `~/.cache/hyprtk-bar/weather.json`; renders icon/condition/feels/humidity/wind
  and a daily forecast with WMO/Nerd-Font-Weather-Icons mapping.
- `surface/widgets/SysInfoWidget.qml` + `backend/.../sysinfo.py`: host, OS,
  kernel, uptime, CPU, GPU, memory and disk summary.
- Tests: `tests/test_widgets.py` (weather codes/cache, sysinfo shape).

## 0.12.0 — unreleased

Parity pass 9: desktop widgets (framework + four widgets).

- `data/Widgets.qml`: reads the shared hyprtk-bar `widgets` config block.
- `data/WidgetData.qml`: runs the monitor backend only while a sampled widget is
  on, exposing sample + histories.
- `surface/widgets/WidgetFrame.qml`: layer-shell base — 9-way / `free` placement,
  size, opacity, radius, padding and pywal theming (`transparent` master switch).
- Widgets: **clock** (digital/text), **resources** (CPU graph, RAM/swap bars,
  temp/load), **disk** (per-drive bars + I/O rates), **network** (iface/IP/rates
  + download graph). Weather/visualizer/sysinfo are a later pass.
- `surface/DesktopWidgets.qml` instantiates the enabled widgets.

## 0.11.0 — unreleased

Parity pass 8 (theming, part 3): the remaining Themer pages.

- `surface/Themer.qml` now has all nine pages: **Pywal** (live swatches +
  regenerate), **Rofi** (variant list, apply via symlink + `sync-rofi-theme.sh`,
  regenerate), **Lock Screen** (re-apply pywal + current `hyprlock-colors.conf`),
  **Icons** (papirus pywal colour match + custom hex), **SDDM & GRUB**
  (pkexec `update.sh` with wallpaper preview) and **Matuwall** (opens its
  config; in-bar TOML editor deferred).

## 0.10.0 — unreleased

Parity pass 7 (theming, part 2): Wallpaper picker + theme import.

- `surface/Themer.qml`: restructured into a sidebar of pages.
  - **Wallpaper**: current-wallpaper preview + a thumbnail grid of the folder;
    click applies via the hyprtk wallpaper script (regenerates pywal).
  - **Bar Themes**: the 9 shipped themes (unchanged picker).
  - **Import**: importable waybar themes from disk (name + path) and an
    imported-themes list with remove.
- `backend/hyprtk_bar_qt/wallpapers.py`: scan a folder for images, report the
  current wallpaper, apply one (runs `wallpaper-colors.sh`).
- `backend/hyprtk_bar_qt/themes.py`: `installed` / `import` / `remove`
  subcommands.
- `Config`: `wallpaperDir`.
- Tests: `tests/test_wallpapers.py`, import/remove coverage in `test_themes.py`.

## 0.9.0 — unreleased

Parity pass 6 (theming, part 1): shipped bar themes.

- `backend/hyprtk_bar_qt/theme_import.py`: ported the toolkit-free waybar-CSS
  decoder (resolve `@import`/`@define-color`, derive
  background/foreground/accent/etc.).
- `backend/hyprtk_bar_qt/themes.py`: CLI over `theme_import` — `list` returns
  the installed themes with hexified swatches, `palette <name>` one theme.
- `backend/hyprtk_bar_qt/config.py`: `PYWAL_PATH` + `load_pywal_colors`.
- `surface/Themer.qml`: a "Bar themes" picker (name + swatches) writes Theme
  overrides; "Follow hyprtk-bar / pywal" clears them.
- Tests: `tests/test_themes.py`.

## 0.8.0 — unreleased

Parity pass 5: clipboard history + tray context menu.

- `surface/Clipboard.qml`: in-bar clipboard history (cliphist) — search, click to
  copy (text/image), per-row delete, two-step "Clear all", Esc to close. Toggle
  from the clipboard quicklink or `qs ipc call clipboard toggle`
  (`bin/hyprtk-bar-qt-clipboard-toggle`).
- `backend/hyprtk_bar_qt/clipboard.py`: toolkit-free cliphist wrapper
  (list/copy/delete/wipe) with a testable `parse_list`.
- `bar/modules/Tray.qml`: right-click now opens the item's DBusMenu via
  `QsMenuAnchor` (items with `onlyMenu` open it on left-click too).
- `bar/modules/Quicklinks.qml`: quicklinks can carry a built-in `action`
  (`clipboard` / `themer` / `settings`) instead of a command; defaults now
  include Wallpaper and Clipboard.

## 0.7.0 — unreleased

Parity pass 4: notification center.

- `data/NotifyData.qml`: singleton owning the notification daemon (gated behind
  `HYPRTK_BAR_QT_NOTIFICATIONS=1`), the tracked history, arrival timestamps, the
  unread count and the transient toast queue.
- `surface/NotificationCenter.qml`: Win11-style history panel — newest first,
  per-row dismiss + actions, "Clear all", relative time, unread badge reset on
  open.
- `bar/modules/NotificationsButton.qml`: bell with a numbered unread badge;
  registered in the default right layout and the Settings module list.
- `surface/Notifications.qml`: reworked to render only the transient toasts from
  `NotifyData` (history outlives the toast).

## 0.6.0 — unreleased

Parity pass 3: Mission Center-style system monitor dialog.

- `surface/SysMonitor.qml`: layer-shell panel floated above the bar, opened by
  left-clicking the sysmon module. Sidebar (CPU / Memory / Disks / Network /
  GPU / Apps) + `StackLayout`, live QML graphs (`Sparkline`), stat readouts, a
  per-core bar grid, a clickable drive grid, a network-interface list and an
  Apps page (user/system apps + processes, Launch / Kill / Force kill with a
  confirm dialog). Page set follows `Config.sysmonPages`; graph colours follow
  the live pywal palette.
- `backend/hyprtk_bar_qt/monitor.py`: streams a full JSON sample per interval
  (selected pages only) — a `MonitorSampler` over the ported readers. The
  process walk is gated on `--active apps` so it only runs while the Apps page
  is on screen.
- `backend/hyprtk_bar_qt/proc_action.py`: one-shot `kill` / `launch` helper the
  Apps page buttons invoke (reuses `monitor_data.kill_process`/`launch_process`).
- Memory Slots section on the Memory page: DIMM cards (populated/size/locator)
  from SMBIOS, read from the cache on first open and refreshed on demand via
  `backend/hyprtk_bar_qt/dimm.py` (may prompt once through pkexec).
- `backend/hyprtk_bar_qt/monitor_data.py`: ported the GTK bar's toolkit-free
  readers (CPU cores/load/temps, memory, disk I/O, network interfaces, GPU across
  AMD/NVIDIA/Intel, drives via lsblk, processes, DIMMs). Shares the
  `~/.cache/hyprtk-bar` caches with the GTK bar.
- `data/MonitorData.qml`: singleton that runs the backend only while the dialog
  is open and exposes the latest sample + rolling histories.
- `Config`: `sysmonMonitor`, `sysmonInterval`, `sysmonDataPoints`,
  `sysmonDiskPath`, `sysmonNetworkIface`, `sysmonPages`.
- `Theme.walColor(n, fallback)` helper for arbitrary pywal palette indices.
- Tests: `tests/test_monitor.py`.

## 0.5.0 — unreleased

Parity pass 2: data-driven layout, full settings window, config writer.

- **Data-driven bar layout**: `Config.layoutLeft/Center/Right` hold module names;
  `Bar.qml` renders them via a `DelegateChooser` registry. `shell.qml` honours
  `barPosition`, `barHeight`, `gapOut`, `radius`, `barWidth` (px or %) and
  `barAlign`, computing layer-shell margins per screen.
- **Settings window**: nine pages (Bar / Themes / Fonts / Animations / Arc Menu /
  Menu / Quicklinks / Modules / Widgets) with a sidebar + StackLayout.
- **Config writer**: `Config` now persists ~30 keys generically (`_keys`
  load/save); geometry, layout, theme overrides, fonts, animations, quicklinks,
  menu, arc menu, power.
- **Theme overrides**: `Config.themeBackground/Foreground/Accent/themeName/source`
  take precedence over the hyprtk-bar config, then pywal.
- New `Quicklinks` module + `BarIconButton` component; button modules
  (`StartButton`/`ThemerButton`/`SettingsButton`/`ArcButton`/`QuickSettingsButton`)
  registered in the layout.

## 0.4.0 — unreleased

Parity pass 1: bar menu, start menu, themer, more modules.

- `surface/BarMenu.qml`: right-click the bar → Start Menu / Settings / Themer /
  Quick Settings / Arc Menu / Reload / Lock.
- `surface/StartMenu.qml`: searchable app grid (`DesktopEntries` + icon lookup),
  Settings/Themer shortcuts, power footer (lock/suspend/logout/reboot/shutdown).
- `surface/Themer.qml` v1: live palette swatches, bar-opacity override,
  regenerate-palette / save / close.
- Modules: `ActiveWindow.qml` (focused title), `KbState.qml` (Caps/Num LEDs via
  new `backend/.../kbleds.py`), `Updates.qml` (pending-update count).
- `Config`: opacity override, `showWindow`/`showUpdates`/`showKbState`,
  `menuPower`. `UiState`: `startMenuOpen`/`themerOpen`/`barMenuOpen`/`barMenuX`.
- Bar: start button (left) + Themer/Settings/Arc/Quick-Settings buttons (right).
- `PARITY.md`: full like-for-like matrix vs `hyprtk-bar`.

## 0.3.0 — unreleased

Graph widgets + arc menu.

- `components/Sparkline.qml`: Canvas line + gradient-area graph.
- `data/SysData.qml`: shared singleton running the backend once, exposing
  cpu/mem/net + rolling histories.
- `Net` module (rx/tx rates + sparklines) and `SysMonitor` now shows CPU/mem
  sparklines; backend `sysmon.py` extended with network byte rates.
- `surface/ArcMenu.qml`: corner FAB with items fanned along an arc
  (position/items from `Config`), toggleable via `qs ipc call arcmenu toggle`
  (`bin/hyprtk-bar-qt-arc-toggle`).
- `Config` gained `arcMenuPosition` / `arcMenuItems`; `UiState` gained
  `arcMenuOpen`.
- Added `tests/test_sysmon.py` + `Makefile` (`make test`).

## 0.2.0 — unreleased

Modules and surfaces.

- Modules: `Tasklist` (open windows — activate / middle-click close), `Tray`
  (SNI system tray), plus the existing `Workspaces`, `Clock`, `SysMonitor`.
- `surface/QuickSettings.qml`: volume (wpctl), brightness (brightnessctl),
  Wi-Fi (nmcli), Bluetooth (bluetoothctl) + Settings/Lock shortcuts.
- `surface/Settings.qml`: edits `config/Config.qml` (bar height, clock format,
  module visibility) and writes `~/.config/hyprtk-bar-qt/config.json`.
- `surface/Notifications.qml`: notification daemon + toast stack, opt-in behind
  `HYPRTK_BAR_QT_NOTIFICATIONS=1` (one owner of the notifications bus name).
- New singletons `Config` and `UiState` (named to avoid QtQuick `Palette`/`State`
  clashes) and a `Toggle` component.

## 0.1.0 — unreleased

Initial Qt/QML rewrite scaffold (Quickshell + Python backend).

- `shell.qml`: layer-shell `PanelWindow` per screen via Quickshell.
- `bar/`: frosted panel with `Workspaces` (Hyprland), `Clock` (SystemClock) and
  `SysMonitor` modules.
- `theme/Palette.qml`: singleton resolving live pywal colours + the existing
  `hyprtk-bar` config (source, theme block, opacity).
- `backend/hyprtk_bar_qt/`: toolkit-free Python logic — `palette.py`,
  `config.py`, and `sysmon.py` (streams CPU/memory as JSON lines over stdout).
- `bin/hyprtk-bar-qt`, `install.sh`, packaging metadata.

Chosen architecture: QML presentation + Python/IPC logic, because PySide6/
QtWidgets has no supported Wayland layer-shell binding.

---

Part of the **hyprtk suite** — [dotfiles](https://github.com/hyprtk/dotfiles) · [bar-qt](https://github.com/hyprtk/hyprtk-bar-qt) · [file manager](https://github.com/hyprtk/hyprtk-file-manager) · [editor](https://github.com/hyprtk/hyprtk-editor) · [config manager](https://github.com/hyprtk/hyprtk-hyprland-config-manager) · [hyprtk-usb](https://github.com/hyprtk/hyprtk-usb) · [ISO creator](https://github.com/hyprtk/Hyprtk-ISO-Creator)
