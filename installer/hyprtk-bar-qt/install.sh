#!/bin/bash
# hyprtk-bar-qt installer for Hyprtk
# Installs the Quickshell/QML shell + a Python venv (for the bundled pywal16),
# the vendored file manager (hyprtk-fm), drops launcher/toggle helpers on PATH,
# and registers the Hyprland autostart.
# Usage: ./install.sh             — install (system deps + venv)
#        ./install.sh --dry-run   — check requirements, install nothing
#        ./install.sh --no-deps   — install without touching system packages
#        ./install.sh --no-extras — install without the optional feature binaries
#        ./install.sh --system    — install under /usr/local for all users (ISO)
#        ./install.sh --wal-only  — provision only the bundled pywal16 (wal)
#        ./install.sh --uninstall — remove everything
#        ./install.sh --help      — show this message

set -euo pipefail

APP_NAME="hyprtk-bar-qt"
INSTALL_DIR="${HYPRTK_BAR_DIR:-${HOME:?}/.local/share/$APP_NAME}"
QS_DIR="${HYPRTK_QS_DIR:-${XDG_CONFIG_HOME:-${HOME:?}/.config}/quickshell/$APP_NAME}"
BIN_DIR="${HYPRTK_BIN_DIR:-${HOME:?}/.local/bin}"
APPS_DIR="${HYPRTK_APPS_DIR:-${HOME:?}/.local/share/applications}"
SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
CONFIG_DIR="${XDG_CONFIG_HOME:-${HOME:?}/.config}/$APP_NAME"
CONFIG_FILE="$CONFIG_DIR/config.json"
CACHE_DIR="${XDG_CACHE_HOME:-${HOME:?}/.cache}/$APP_NAME"

usage() {
    echo "Usage: $0 [--dry-run|--no-deps|--no-extras|--wal-only|--uninstall|--help]"
    echo "  (no args)     Install the bar with system deps + feature dependencies."
    echo "  --dry-run     Check requirements and report what is missing; change nothing."
    echo "  --no-deps     Skip system package installation (assume Quickshell/Qt present)."
    echo "  --no-extras   Skip the optional feature binaries (quick settings, monitor,"
    echo "                clipboard, theming, etc. — those features then degrade)."
    echo "  --wal-only    Provision only the bundled pywal16 (wal) and exit. Used by"
    echo "                the merged 1-install.sh before the bar itself is installed."
    echo "  --uninstall   Remove the bar, its launcher and desktop entry."
}

DRY_RUN=0
SKIP_DEPS=0
SKIP_EXTRAS=0
WAL_ONLY=0
DO_UNINSTALL=0
SYSTEM_INSTALL=0

for _arg in "$@"; do
    case "$_arg" in
        -h|--help) usage; exit 0 ;;
        -u|--uninstall) DO_UNINSTALL=1 ;;
        --dry-run) DRY_RUN=1 ;;
        --no-deps) SKIP_DEPS=1 ;;
        --no-extras) SKIP_EXTRAS=1 ;;
        --system) SYSTEM_INSTALL=1 ;;
        --wal-only)
            # pywal16 is pure vendored Python: provisioning `wal` needs neither
            # Quickshell/Qt nor any optional feature binaries. Skipping both means
            # --wal-only never touches the package manager and never needs root.
            WAL_ONLY=1
            SKIP_DEPS=1
            SKIP_EXTRAS=1 ;;
        *) echo ":: WARN: unknown option '$_arg' (ignored)" >&2 ;;
    esac
done

if [ "$SYSTEM_INSTALL" -eq 1 ]; then
    # System-wide install (used by the live ISO): /usr/local, all users.
    # Per-user config/state still lives under $HOME; first-run seeds it.
    INSTALL_DIR="${HYPRTK_BAR_DIR:-/usr/local/share/$APP_NAME}"
    QS_DIR="${HYPRTK_QS_DIR:-$INSTALL_DIR/shell}"
    BIN_DIR="${HYPRTK_BIN_DIR:-/usr/local/bin}"
    APPS_DIR="${HYPRTK_APPS_DIR:-/usr/local/share/applications}"
    THEME_DIR="$INSTALL_DIR/themes"
    WIDGET_DIR="$INSTALL_DIR/widget-themes"
    FONT_DIR="${HYPRTK_FONT_DIR:-/usr/local/share/fonts}"
else
    THEME_DIR="$CONFIG_DIR/themes"
    WIDGET_DIR="$CONFIG_DIR/widget-themes"
    FONT_DIR="$HOME/.local/share/fonts"
fi

if [ "$DO_UNINSTALL" -eq 1 ]; then
    echo ":: Uninstalling $APP_NAME..."
    if [ "$SYSTEM_INSTALL" -eq 1 ]; then
        rm -rf "${INSTALL_DIR:?}" "${QS_DIR:?}"
    else
        rm -rf "${INSTALL_DIR:?}" "${QS_DIR:?}" "${CACHE_DIR:?}"
    fi
    rm -f "$BIN_DIR/wal"
    # Remove the prebuilt-Quickshell launcher only if it is ours (never a system qs).
    if [ -f "$BIN_DIR/qs" ] && grep -q 'hyprtk-bar-qt prebuilt Quickshell launcher' "$BIN_DIR/qs" 2>/dev/null; then
        rm -f "$BIN_DIR/qs"
    fi
    for h in "$SCRIPT_DIR"/bin/*; do
        [ -f "$h" ] || continue
        rm -f "$BIN_DIR/$(basename "$h")"
    done
    rm -f "$APPS_DIR/$APP_NAME.desktop"
    update-desktop-database "$APPS_DIR" 2>/dev/null || true
    rm -f "$FONT_DIR/SymbolsNerdFont-Regular.ttf"
    command -v fc-cache >/dev/null 2>&1 && fc-cache -f "$FONT_DIR" >/dev/null 2>&1 || true
    for f in "$HOME/.config/hypr/autostart.lua" "$HOME/.config/hypr/hyprland.lua"; do
        [ -f "$f" ] || continue
        if grep -q -- "-- >>> hyprtk-bar-qt autostart" "$f" 2>/dev/null \
            && grep -q -- "-- <<< hyprtk-bar-qt autostart <<<" "$f" 2>/dev/null; then
            sed -i '/-- >>> hyprtk-bar-qt autostart/,/-- <<< hyprtk-bar-qt autostart <<</d' "$f"
            echo ":: Removed hyprtk-bar-qt autostart from $f"
        fi
    done
    if [ "$(id -u)" -eq 0 ]; then
        rm -f /usr/local/bin/$APP_NAME /usr/local/bin/wal /usr/local/bin/qs /usr/local/bin/$APP_NAME-* 2>/dev/null || true
    elif command -v sudo >/dev/null 2>&1; then
        sudo rm -f /usr/local/bin/$APP_NAME /usr/local/bin/wal /usr/local/bin/qs /usr/local/bin/$APP_NAME-* 2>/dev/null || true
    fi
    if [ -e "$HOME/.local/share/hyprtk-file-manager" ] || [ -e "$BIN_DIR/hyprtk-fm" ]; then
        echo ":: NOTE: hyprtk-file-manager is managed by its own installer; left in place."
    fi
    echo ":: Done. $APP_NAME has been uninstalled."
    exit 0
fi

# ── Package-manager detection ──────────────────────────────────────────────
detect_pkg_manager() {
    if command -v pacman >/dev/null 2>&1; then echo pacman; return; fi
    if command -v apt-get >/dev/null 2>&1; then echo apt; return; fi
    if command -v dnf >/dev/null 2>&1; then echo dnf; return; fi
    if command -v zypper >/dev/null 2>&1; then echo zypper; return; fi
    if command -v xbps-install >/dev/null 2>&1; then echo xbps; return; fi
    if command -v apk >/dev/null 2>&1; then echo apk; return; fi
    if command -v emerge >/dev/null 2>&1; then echo emerge; return; fi
    if command -v nix >/dev/null 2>&1; then echo nix; return; fi
    echo none
}

# ── System runtime deps ─────────────────────────────────────────────────────
# The bar is a Quickshell (Qt6) app: it needs the `qs` binary plus the Qt6 QML
# modules (QtQuick, Layouts, Controls) and SVG for icons. The Python backend is
# stdlib-only; the venv provisioned below exists only to run the bundled pywal16
# `wal` CLI. Only families that actually package Quickshell (Arch, Gentoo, Nix)
# list it here; on the others it is NOT in the archive, so it is git-cloned and
# built from source (see QS_BUILD_DEPS + build_quickshell_from_source below) —
# omit it here so the package step does not fail on an unknown name.
declare -A DEPS
DEPS[pacman]="quickshell qt6-base qt6-declarative qt6-svg python python-pip"
DEPS[apt]="qt6-base-dev qt6-declarative-dev libqt6svg6-dev python3 python3-venv python3-pip"
DEPS[dnf]="qt6-qtbase qt6-qtdeclarative qt6-qtsvg python3 python3-pip"
DEPS[zypper]="libQt6Core6 libQt6Gui6 libQt6Qml6 libQt6Quick6 libQt6Svg6 python313 python313-pip"
DEPS[xbps]="qt6-base qt6-declarative qt6-svg python3 python3-pip python3-virtualenv"
DEPS[apk]="qt6-qtbase qt6-qtdeclarative qt6-qtsvg python3 py3-pip py3-virtualenv"
DEPS[emerge]="gui-apps/quickshell dev-qt/qtbase dev-qt/qtdeclarative dev-qt/qtsvg dev-lang/python"
DEPS[nix]="quickshell qt6.qtbase qt6.qtdeclarative qt6.qtsvg python3"

# Quickshell build deps (Qt6/CMake + private headers, Wayland, cli11, jemalloc).
# Only reached on families that do not package Quickshell. Quickshell needs
# Qt >= 6.6, so the build only succeeds where the system Qt is new enough (e.g.
# Fedora/openSUSE/Void); Debian 12 / Ubuntu 24.04 / Mint 22 ship Qt 6.4 and the
# build will fail there with a clear warning.
declare -A QS_BUILD_DEPS
QS_BUILD_DEPS[apt]="git build-essential cmake ninja-build pkg-config qt6-base-dev qt6-base-private-dev qt6-declarative-dev qt6-declarative-private-dev qt6-wayland-dev libqt6svg6-dev qt6-shadertools-dev libspirv-tools-dev libcli11-dev libjemalloc-dev libdrm-dev libgbm-dev libegl1-mesa-dev libwayland-dev wayland-protocols libxcb1-dev"
QS_BUILD_DEPS[dnf]="git gcc-c++ cmake ninja-build pkgconf-pkg-config qt6-qtbase-devel qt6-qtdeclarative-devel qt6-qtsvg-devel cli11-devel jemalloc-devel libdrm-devel wayland-devel wayland-protocols-devel libxcb-devel"
QS_BUILD_DEPS[zypper]="git gcc-c++ cmake ninja pkgconf-pkg-config qt6-base-devel qt6-declarative-devel qt6-svg-devel cli11-devel jemalloc-devel libdrm-devel wayland-devel wayland-protocols-devel libxcb-devel"
QS_BUILD_DEPS[xbps]="git base-devel cmake ninja pkg-config qt6-base-devel qt6-declarative-devel qt6-svg-devel cli11 jemalloc-devel libdrm-devel wayland-devel wayland-protocols libxcb-devel"
QS_BUILD_DEPS[apk]="git build-base cmake samurai pkgconf qt6-qtbase-dev qt6-qtdeclarative-dev qt6-qtsvg-dev jemalloc-dev libdrm-dev wayland-dev wayland-protocols libxcb-dev"

# CLI11 is a header-only library Quickshell #includes directly (<CLI/CLI.hpp>) —
# it does not call find_package, so headers on the default include path are
# enough. Every family here packages it except Alpine (v3.24 has no `cli11` in
# main/community/testing), and one unknown name in the apk transaction would
# make the whole dep install fail, so it is omitted above and fetched here.
CLI11_VER="v2.7.2"

have_cli11() { [ -f /usr/include/CLI/CLI.hpp ] || [ -f /usr/local/include/CLI/CLI.hpp ]; }

install_cli11_headers() {
    have_cli11 && return 0
    if ! command -v git >/dev/null 2>&1; then
        echo ":: WARN: CLI11 headers missing and git unavailable — Quickshell will not build." >&2
        return 1
    fi
    echo ":: CLI11 headers missing (no package on this distro) — installing $CLI11_VER headers ..."
    local tmp; tmp="$(mktemp -d)" || return 1
    if git clone --depth=1 --branch "$CLI11_VER" https://github.com/CLIUtils/CLI11.git "$tmp/cli11" >/dev/null 2>&1 \
       && run_root mkdir -p /usr/local/include \
       && run_root cp -r "$tmp/cli11/include/CLI" /usr/local/include/; then
        rm -rf "$tmp"
        return 0
    fi
    rm -rf "$tmp"
    echo ":: WARN: could not install CLI11 headers — Quickshell will not build." >&2
    return 1
}

# Optional feature dependencies — external binaries the bar shells out to. Each
# feature degrades gracefully when its tool is missing (skip with --no-extras).
declare -A EXTRAS
EXTRAS[pacman]="networkmanager bluez bluez-utils pipewire pipewire-pulse wireplumber brightnessctl hyprsunset dmidecode pciutils cliphist grim slurp wl-clipboard libnotify wob papirus-icon-theme polkit awww matugen cava imagemagick python-pillow"
EXTRAS[apt]="network-manager bluez pipewire pipewire-pulse wireplumber brightnessctl dmidecode pciutils grim slurp wl-clipboard libnotify-bin papirus-icon-theme polkitd pkexec cava imagemagick python3-pil"
EXTRAS[dnf]="NetworkManager bluez pipewire pipewire-pulseaudio wireplumber brightnessctl dmidecode pciutils grim slurp wl-clipboard libnotify papirus-icon-theme polkit cava ImageMagick python3-pillow"
EXTRAS[zypper]="NetworkManager bluez pipewire pipewire-pulseaudio wireplumber brightnessctl dmidecode pciutils grim slurp wl-clipboard libnotify-tools papirus-icon-theme polkit cava ImageMagick python313-Pillow"
EXTRAS[xbps]="NetworkManager bluez pipewire wireplumber brightnessctl dmidecode pciutils grim slurp wl-clipboard libnotify papirus-icon-theme polkit cava ImageMagick python3-Pillow"
EXTRAS[apk]="networkmanager bluez pipewire wireplumber brightnessctl dmidecode pciutils grim slurp wl-clipboard libnotify papirus-icon-theme polkit cava imagemagick py3-pillow"
EXTRAS[emerge]="net-misc/networkmanager net-wireless/bluez media-video/pipewire media-video/wireplumber gui-apps/grim gui-apps/slurp gui-apps/wl-clipboard x11-libs/libnotify media-sound/cava media-gfx/imagemagick dev-python/pillow"
EXTRAS[nix]="networkmanager bluez pipewire wireplumber grim slurp wl-clipboard libnotify cava imagemagick python3Packages.pillow"

# AUR-only extras (Arch) — installed via yay/paru when an AUR helper is present.
EXTRAS_AUR="papirus-folders"

# True when the runtime the bar cannot run without is present.
deps_ok() {
    { command -v qs >/dev/null 2>&1 || command -v quickshell >/dev/null 2>&1; } \
        && command -v python3 >/dev/null 2>&1 \
        && python3 -c 'import venv' >/dev/null 2>&1
}

run_root() {
    if [ "$(id -u)" -eq 0 ]; then
        "$@"
    elif command -v sudo >/dev/null 2>&1; then
        sudo "$@"
    else
        echo ":: ERROR: need root to install system packages; no sudo found." >&2
        echo ":: Run as root:  $*" >&2
        return 1
    fi
}

install_pkgs() {
    local pm="$1"; shift
    case "$pm" in
        pacman) run_root pacman -S --noconfirm --needed "$@" ;;
        apt)    run_root apt-get install -y "$@" ;;
        dnf)    run_root dnf install -y "$@" ;;
        zypper) run_root zypper --non-interactive install "$@" ;;
        xbps)   run_root xbps-install -Sy "$@" ;;
        apk)    run_root apk add --no-cache "$@" ;;
        emerge)
            echo ":: Gentoo detected — install manually, then rerun with --no-deps:" >&2
            echo "     emerge -av $*" >&2
            return 1 ;;
        nix)
            echo ":: Nix detected — prefer a flake/derivation with these inputs:" >&2
            echo "     $*" >&2
            return 1 ;;
        *) return 1 ;;
    esac
}

# Pinned AUR commit for the yay bootstrap (makepkg runs whatever PKGBUILD it finds).
YAY_REF="cb43f84828ab4f9700f7c6f9c6d7a923d4cfaff0"

install_yay() {
    if [ "$(id -u)" -eq 0 ]; then
        echo ":: NOTE: running as root — cannot build yay; install an AUR helper manually." >&2
        return 1
    fi
    echo ":: No AUR helper found — building yay from the AUR (pinned ${YAY_REF:0:12}) ..."
    install_pkgs pacman base-devel git || return 1
    local tmp
    tmp="$(mktemp -d)"
    if git clone https://aur.archlinux.org/yay.git "$tmp/yay" \
        && git -C "$tmp/yay" checkout --quiet "$YAY_REF" \
        && ( cd "$tmp/yay" && makepkg -si --noconfirm ); then
        rm -rf "$tmp"
        return 0
    fi
    rm -rf "$tmp"
    echo ":: WARN: could not build yay — AUR extras will be skipped." >&2
    return 1
}

install_extras() {
    local pm="$1"
    if [ -n "${EXTRAS[$pm]:-}" ]; then
        echo ":: Installing optional feature dependencies via $pm ..."
        read -ra pkgs <<<"${EXTRAS[$pm]:-}"
        install_pkgs "$pm" "${pkgs[@]}" || \
            echo ":: WARN: some optional packages failed to install — those features degrade gracefully."
    fi
    if [ "$pm" = "pacman" ] && [ -n "${EXTRAS_AUR:-}" ]; then
        local aur=""
        command -v yay >/dev/null 2>&1 && aur=yay
        [ -z "$aur" ] && command -v paru >/dev/null 2>&1 && aur=paru
        if [ -z "$aur" ] && [ "$SKIP_DEPS" -eq 0 ]; then
            install_yay && aur=yay
        fi
        if [ -n "$aur" ]; then
            echo ":: Installing AUR extras via $aur ..."
            "$aur" -S --noconfirm --needed ${EXTRAS_AUR} || \
                echo ":: WARN: some AUR packages failed to install."
        else
            echo ":: NOTE: no AUR helper (yay/paru) found — install manually: ${EXTRAS_AUR}"
        fi
    fi
}

on_path() {
    case ":$PATH:" in *":$1:"*) return 0 ;; *) return 1 ;; esac
}

# ── Bundled pywal16 ────────────────────────────────────────────────────────
# The `wal` CLI is vendored under vendor/pywal16 (see VENDOR.md), so neither the
# bar nor the merged 1-install.sh needs a separate AUR/PyPI pywal install. It
# runs from a venv via PYTHONPATH — no pip, no build, no network.
copy_vendor() {
    [ -d "$SCRIPT_DIR/vendor/pywal16/pywal" ] || return 1
    rm -rf "$INSTALL_DIR/vendor/pywal16"
    mkdir -p "$INSTALL_DIR/vendor"
    cp -r "$SCRIPT_DIR/vendor/pywal16" "$INSTALL_DIR/vendor/"
}

write_wal_launcher() {
    cat > "$INSTALL_DIR/venv/bin/wal" << WAL_LAUNCHER
#!/bin/bash
export PYTHONPATH="$INSTALL_DIR/vendor/pywal16\${PYTHONPATH:+:\$PYTHONPATH}"
exec "$INSTALL_DIR/venv/bin/python3" -m pywal "\$@"
WAL_LAUNCHER
    chmod +x "$INSTALL_DIR/venv/bin/wal"
    mkdir -p "$BIN_DIR"
    ln -sf "$INSTALL_DIR/venv/bin/wal" "$BIN_DIR/wal"
}

provision_wal() {
    if ! copy_vendor; then
        echo ":: WARN: vendored pywal16 missing ($SCRIPT_DIR/vendor/pywal16) — skipping wal." >&2
        return 1
    fi
    mkdir -p "$BIN_DIR"
    if [ ! -x "$INSTALL_DIR/venv/bin/python3" ]; then
        python3 -m venv --system-site-packages "$INSTALL_DIR/venv"
    fi
    write_wal_launcher
    "$BIN_DIR/wal" -v >/dev/null 2>&1
}

# ── Quickshell provisioning ─────────────────────────────────────────────────
# Distros that do not package Quickshell (Debian/Ubuntu/Mint/Fedora/openSUSE/Void)
# need it obtained at install time. Two routes, chosen by the system Qt:
#   * Qt >= 6.6 → git clone quickshell-mirror/quickshell + cmake/ninja build → /usr
#   * Qt <  6.6 → fetch a prebuilt relocatable bundle (bundles its own Qt) from
#                 the upstream releases at install time (nothing committed to git)
# Qt 6.4 and older cannot build Quickshell — Debian 12 / Ubuntu 24.04 / Mint 22.
have_qs() { command -v qs >/dev/null 2>&1 || command -v quickshell >/dev/null 2>&1; }

# System Qt6 version (pkg-config, then qmake/qtpaths fallbacks).
qt6_version() {
    pkg-config --modversion Qt6Core 2>/dev/null && return 0
    local q
    for q in qmake6 qmake-qt6 qtpaths6 qtpaths; do
        command -v "$q" >/dev/null 2>&1 || continue
        "$q" -query QT_VERSION 2>/dev/null || "$q" --qt-version 2>/dev/null
        return 0
    done
    return 1
}

# True when version $1 < $2 (e.g. 6.4.2 < 6.6.0).
version_lt() { [ "$(printf '%s\n%s\n' "$1" "$2" | sort -V | head -n1)" = "$1" ] && [ "$1" != "$2" ]; }

build_quickshell_from_source() {
    have_qs && return 0
    if [ -z "${QS_BUILD_DEPS[$PM]:-}" ]; then
        echo ":: NOTE: no Quickshell source recipe for '$PM' — install qs manually." >&2
        return 1
    fi
    if [ "$SKIP_DEPS" -eq 1 ]; then
        echo ":: NOTE: --no-deps — not building Quickshell from source." >&2
        return 1
    fi
    if ! command -v cmake >/dev/null 2>&1 || ! command -v ninja >/dev/null 2>&1 \
       || ! command -v git >/dev/null 2>&1; then
        echo ":: WARN: cmake/ninja/git missing — cannot build Quickshell." >&2
        return 1
    fi
    echo ":: Quickshell is not packaged here — installing build deps + building from source ..."
    read -ra qdeps <<<"${QS_BUILD_DEPS[$PM]}"
    install_pkgs "$PM" "${qdeps[@]}" || true
    install_cli11_headers || true
    local tmp; tmp="$(mktemp -d)" || return 1
    local src="$tmp/quickshell" build
    build="$src/build"
    echo ":: Cloning + building Quickshell (needs Qt >= 6.6) ..."
    # NVIDIA: the ext-image-copy-capture (ICC) screencopy backend has known
    # dual-GPU races and phantom-screen crashes; wlr-screencopy is what grim
    # uses and is reliable there. Only affects this source build (packaged and
    # prebuilt Quickshell use the overlay's no-freeze fallback instead).
    local cmake_extra=()
    if [ -e /proc/driver/nvidia/version ] || command -v nvidia-smi >/dev/null 2>&1; then
        echo ":: NVIDIA detected — building Quickshell without the ICC screencopy backend ..." >&2
        cmake_extra+=(-DSCREENCOPY_ICC=OFF)
    fi
    if git clone --depth=1 https://github.com/quickshell-mirror/quickshell.git "$src" >/dev/null 2>&1 \
       && cmake -S "$src" -B "$build" -G Ninja -DCMAKE_BUILD_TYPE=Release \
            -DCMAKE_INSTALL_PREFIX=/usr -DDISTRIBUTOR=hyprtk "${cmake_extra[@]}" >/dev/null 2>&1 \
       && cmake --build "$build" -j"$(nproc 2>/dev/null || echo 2)" >/dev/null 2>&1 \
       && run_root cmake --install "$build" >/dev/null 2>&1; then
        run_root ldconfig >/dev/null 2>&1 || true
        hash -r 2>/dev/null || true
        rm -rf "$tmp"
        if have_qs; then
            echo ":: Quickshell built + installed ($(command -v qs))."
            return 0
        fi
    fi
    rm -rf "$tmp"
    echo ":: WARN: Quickshell source build failed (needs Qt >= 6.6 + private Qt headers)." >&2
    return 1
}

# Choose how to obtain Quickshell when none is installed: build from source where
# the system Qt is new enough, otherwise fetch a prebuilt bundle (bundled Qt).
install_quickshell_fallback() {
    have_qs && return 0
    local qt; qt="$(qt6_version || true)"
    if [ -n "$qt" ] && ! version_lt "$qt" 6.6.0; then
        build_quickshell_from_source && return 0
    else
        echo ":: Quickshell: system Qt is ${qt:-none} (< 6.6) — fetching a prebuilt bundle instead of building." >&2
    fi
    fetch_prebuilt_quickshell
}

# Fetch a prebuilt relocatable Quickshell (bundles its own Qt) from the upstream
# releases at install time — used where the system Qt is too old to build (e.g.
# Debian 12 / Ubuntu 24.04 / Mint 22). Nothing is committed to git.
fetch_prebuilt_quickshell() {
    have_qs && return 0
    if [ "$(uname -m)" != "x86_64" ]; then
        echo ":: NOTE: prebuilt Quickshell is amd64-only (host is $(uname -m)) — install qs manually." >&2
        return 1
    fi
    local dl; dl="$(command -v curl || command -v wget || true)"
    [ -n "$dl" ] || { echo ":: WARN: curl/wget missing — cannot fetch a prebuilt Quickshell." >&2; return 1; }
    echo ":: Fetching a prebuilt Quickshell (bundled Qt) ..."
    local api json url=""
    api="https://api.github.com/repos/actions-precompiled/quickshell-bin/releases/latest"
    case "$dl" in
        *curl) json="$(curl -fsSL "$api" 2>/dev/null || true)" ;;
        *)     json="$(wget -qO- "$api" 2>/dev/null || true)" ;;
    esac
    if [ -n "$json" ] && command -v python3 >/dev/null 2>&1; then
        url="$(printf '%s' "$json" | python3 -c 'import sys,json
try:
    d=json.load(sys.stdin)
    print(next((a["browser_download_url"] for a in d.get("assets",[]) if a["name"].endswith("-linux-amd64.tar.gz")), ""))
except Exception:
    print("")' 2>/dev/null)"
    fi
    if [ -z "$url" ]; then
        echo ":: WARN: could not resolve a prebuilt Quickshell download (network/API)." >&2
        return 1
    fi
    local tmp; tmp="$(mktemp -d)" || return 1
    local ok=1
    case "$dl" in
        *curl) curl -fsSL -o "$tmp/qs.tar.gz" "$url" && ok=0 ;;
        *)     wget -qO "$tmp/qs.tar.gz" "$url" && ok=0 ;;
    esac
    if [ "$ok" -ne 0 ]; then echo ":: WARN: download failed ($url)." >&2; rm -rf "$tmp"; return 1; fi
    local dest="$INSTALL_DIR/vendor/quickshell"
    rm -rf "$dest"; mkdir -p "$dest"
    if ! tar -xzf "$tmp/qs.tar.gz" -C "$dest" --strip-components=1 || [ ! -x "$dest/bin/quickshell" ]; then
        echo ":: WARN: could not unpack the prebuilt Quickshell bundle." >&2; rm -rf "$tmp"; return 1
    fi
    rm -rf "$tmp"
    # The bundle's bin/quickshell wrapper resolves its root from BASH_SOURCE, so
    # exec it by real path via a launcher (a symlink into BIN_DIR would break it).
    mkdir -p "$BIN_DIR"
    cat > "$BIN_DIR/qs" << QS_LAUNCHER
#!/usr/bin/env bash
# hyprtk-bar-qt prebuilt Quickshell launcher — do not edit (reinstalled on upgrade)
exec "$dest/bin/quickshell" "\$@"
QS_LAUNCHER
    chmod +x "$BIN_DIR/qs"
    hash -r 2>/dev/null || true
    if "$BIN_DIR/qs" --version >/dev/null 2>&1; then
        echo ":: prebuilt Quickshell ready: $("$BIN_DIR/qs" --version 2>&1)"
        return 0
    fi
    echo ":: WARN: the prebuilt Quickshell failed to run." >&2
    return 1
}

PM="$(detect_pkg_manager)"

# ── Dry run ─────────────────────────────────────────────────────────────────
if [ "$DRY_RUN" -eq 1 ]; then
    echo ":: Dry run — nothing will be installed or modified."
    echo ":: Package manager: $PM"
    printf ':: qs (Quickshell): %s\n' "$(command -v qs || command -v quickshell || echo MISSING)"
    printf ':: python3: %s\n' "$(command -v python3 || echo MISSING)"
    if python3 -c 'import venv' >/dev/null 2>&1; then
        echo ":: venv module: OK"
    else
        echo ":: venv module: MISSING (install your distro's python venv package)"
    fi
    case ":$PATH:" in
        *":$HOME/.local/bin:"*) echo ":: ~/.local/bin on PATH: yes" ;;
        *) echo ":: ~/.local/bin on PATH: NO — install will link into /usr/local/bin" ;;
    esac
    echo ":: WAYLAND_DISPLAY: ${WAYLAND_DISPLAY:-<unset>}"
    echo ":: HYPRLAND_INSTANCE_SIGNATURE: ${HYPRLAND_INSTANCE_SIGNATURE:-<unset>}"
    if [ -d "$SCRIPT_DIR/vendor/pywal16/pywal" ]; then
        echo ":: Bundled pywal16: vendor/pywal16 (provides wal; no AUR/PyPI needed)"
    else
        echo ":: Bundled pywal16: MISSING (vendor/pywal16)"
    fi
    if [ -f "$SCRIPT_DIR/vendor/hyprtk-file-manager/install.sh" ]; then
        echo ":: Bundled hyprtk-file-manager: vendor/hyprtk-file-manager (installs hyprtk-fm)"
    else
        echo ":: Bundled hyprtk-file-manager: MISSING (vendor/hyprtk-file-manager)"
    fi
    if [ -n "${QS_BUILD_DEPS[$PM]:-}" ]; then
        echo ":: Quickshell: not packaged for $PM — built from source where Qt >= 6.6, else a prebuilt bundle is fetched"
    fi
    if [ "$PM" != "none" ]; then
        echo ":: System packages that would be installed: ${DEPS[$PM]:-}"
    fi
    if deps_ok; then
        echo ":: Result: Quickshell + python present."
    else
        echo ":: Result: Quickshell (qs) and/or python3 MISSING — the bar cannot start."
    fi
    exit 0
fi

# ── System dependencies ─────────────────────────────────────────────────────
if [ "$SKIP_DEPS" -eq 0 ]; then
    if deps_ok; then
        echo ":: System dependencies present."
    elif [ "$PM" = "none" ]; then
        echo ":: WARN: no supported package manager detected." >&2
        echo ":: Install Quickshell (qs) + Qt6 QML modules manually, then rerun with --no-deps." >&2
    else
        echo ":: Installing system dependencies via $PM ..."
        read -ra pkgs <<<"${DEPS[$PM]:-}"
        if ! install_pkgs "$PM" "${pkgs[@]}"; then
            echo ":: WARN: could not install all system dependencies via $PM (see above)." >&2
        fi
    fi
fi

# Quickshell fallback: if no system qs/quickshell is available, build it from
# source where the system Qt is new enough, else fetch a prebuilt bundle.
if ! have_qs; then
    install_quickshell_fallback || true
fi

# ── Optional feature dependencies ─────────────────────────────────────────
if [ "$SKIP_EXTRAS" -eq 0 ] && [ "$SKIP_DEPS" -eq 0 ] && [ "$PM" != "none" ]; then
    install_extras "$PM"
elif [ "$SKIP_EXTRAS" -eq 0 ] && [ "$SKIP_DEPS" -eq 1 ]; then
    echo ":: NOTE: --no-deps implies --no-extras (system packages not managed here)."
fi

# ── --wal-only ──────────────────────────────────────────────────────────────
if [ "$WAL_ONLY" -eq 1 ]; then
    echo ":: Provisioning bundled pywal16 (wal) ..."
    if ! provision_wal; then
        echo ":: ERROR: could not provision the bundled wal." >&2
        exit 1
    fi
    echo ":: wal ready: $BIN_DIR/wal ($("$BIN_DIR/wal" -v 2>&1))"
    if ! on_path "$BIN_DIR"; then
        if [ "$(id -u)" -eq 0 ] || command -v sudo >/dev/null 2>&1; then
            run_root ln -sf "$BIN_DIR/wal" "/usr/local/bin/wal" 2>/dev/null || true
            echo ":: $BIN_DIR is not on PATH — linked wal into /usr/local/bin"
        else
            echo ":: NOTE: add $BIN_DIR to PATH so scripts can find wal." >&2
        fi
    fi
    exit 0
fi

echo ":: Installing $APP_NAME..."

mkdir -p "$INSTALL_DIR" "$QS_DIR" "$BIN_DIR" "$APPS_DIR"
if [ "$SYSTEM_INSTALL" -eq 0 ]; then
    mkdir -p "$CONFIG_DIR" "$CACHE_DIR"
fi

# ── Nerd Font for the glyph icons ──────────────────────────────────────────
if [ -f "$SCRIPT_DIR/assets/fonts/SymbolsNerdFont-Regular.ttf" ]; then
    mkdir -p "$FONT_DIR"
    cp -n "$SCRIPT_DIR/assets/fonts/SymbolsNerdFont-Regular.ttf" "$FONT_DIR/"
    command -v fc-cache >/dev/null 2>&1 && fc-cache -f "$FONT_DIR" >/dev/null 2>&1 || true
    echo ":: Installed Symbols Nerd Font into $FONT_DIR"
fi

# ── Bundled bar themes ─────────────────────────────────────────────────────
if [ -d "$SCRIPT_DIR/themes" ]; then
    mkdir -p "$THEME_DIR"
    cp -rf "$SCRIPT_DIR/themes/." "$THEME_DIR/"
    echo ":: Installed bundled bar themes into $THEME_DIR"
fi

# ── Bundled desktop-widget themes ──────────────────────────────────────────
if [ -d "$SCRIPT_DIR/assets/widgets" ]; then
    mkdir -p "$WIDGET_DIR"
    cp -rf "$SCRIPT_DIR/assets/widgets/." "$WIDGET_DIR/"
    echo ":: Installed bundled widget themes into $WIDGET_DIR"
fi

# ── Bundled wallpapers ─────────────────────────────────────────────────────
if [ "$SYSTEM_INSTALL" -eq 0 ] && [ -d "$SCRIPT_DIR/Wallpapers" ]; then
    WALL_DIR="$HOME/Pictures/Wallpapers"
    mkdir -p "$WALL_DIR"
    cp -n "$SCRIPT_DIR"/Wallpapers/* "$WALL_DIR/" 2>/dev/null || true
    echo ":: Installed bundled wallpapers into $WALL_DIR"
fi

# ── Preserve the user's live config across install/update ─────────────────
if [ "$SYSTEM_INSTALL" -eq 0 ] && [ -f "$CONFIG_FILE" ]; then
    cp -f "$CONFIG_FILE" "$CONFIG_DIR/config.json.bak" 2>/dev/null || true
    echo ":: Backed up existing config to $CONFIG_DIR/config.json.bak"
fi

# ── Install the QML shell tree (Quickshell reads it from the config dir) ────
# Replace the runtime subtrees so modules removed upstream do not linger.
dirs=(bar surface components config data state theme backend bin)
mkdir -p "${QS_DIR:?}"
cp "$SCRIPT_DIR/shell.qml" "$QS_DIR/"
if pgrep -f "qs.*-p.*$APP_NAME" >/dev/null 2>&1; then
    echo ":: WARN: $APP_NAME appears to be running — restart it after install to load the new shell." >&2
fi
for d in "${dirs[@]}"; do
    staged="$QS_DIR/.$d.stage.$$"
    rm -rf "$staged"
    if cp -a "$SCRIPT_DIR/$d" "$staged" 2>/dev/null; then
        rm -rf "${QS_DIR:?}/$d"
        mv -f "$staged" "$QS_DIR/$d"
    else
        rm -rf "$staged"
        echo ":: WARN: could not stage $d — keeping the existing tree." >&2
    fi
done
find "$QS_DIR" -type d -name __pycache__ -prune -exec rm -rf {} + 2>/dev/null || true

# ── Bundled scripts (installed tree the QML + launcher call) ────────────────
if [ -d "$SCRIPT_DIR/scripts" ]; then
    rm -rf "${INSTALL_DIR:?}/scripts"
    cp -a "$SCRIPT_DIR/scripts" "$INSTALL_DIR/scripts"
    chmod +x "$INSTALL_DIR/scripts"/*.sh 2>/dev/null || true
fi

# ── Vendored HyprQuickFrame (screenshot overlay; launched by hyprtk-screenshot) ──
if [ -d "$SCRIPT_DIR/vendor/hyprquickframe" ]; then
    rm -rf "${INSTALL_DIR:?}/hyprquickframe"
    cp -a "$SCRIPT_DIR/vendor/hyprquickframe" "$INSTALL_DIR/hyprquickframe"
    echo ":: Installed HyprQuickFrame into $INSTALL_DIR/hyprquickframe"
else
    echo ":: WARN: vendored HyprQuickFrame missing — hyprtk-screenshot unavailable." >&2
fi

# ── Vendored hyprtk-file-manager (separate installer) ─────────────────────
if [ "$SYSTEM_INSTALL" -eq 1 ]; then
    echo ":: System install — hyprtk-file-manager is installed separately."
elif [ -f "$SCRIPT_DIR/vendor/hyprtk-file-manager/install.sh" ]; then
    echo ":: Installing vendored hyprtk-file-manager ..."
    if PATH="$BIN_DIR:$PATH" bash "$SCRIPT_DIR/vendor/hyprtk-file-manager/install.sh"; then
        echo ":: Installed hyprtk-file-manager (hyprtk-fm)"
    else
        echo ":: WARN: vendored hyprtk-file-manager installer failed — hyprtk-fm unavailable." >&2
    fi
else
    echo ":: WARN: vendored hyprtk-file-manager missing — hyprtk-fm unavailable." >&2
fi

# ── Vendored hyprtk-term (separate installer) ─────────────────────────────
# Optional: the bar's Terminal quick link and "run in terminal" open it, but the
# session terminal is $TERMINAL, so a machine without it still works.
if [ "$SYSTEM_INSTALL" -eq 1 ]; then
    echo ":: System install — hyprtk-term is installed separately."
elif [ -f "$SCRIPT_DIR/vendor/hyprtk-term/install.sh" ]; then
    echo ":: Installing vendored hyprtk-term ..."
    if PATH="$BIN_DIR:$PATH" bash "$SCRIPT_DIR/vendor/hyprtk-term/install.sh"; then
        echo ":: Installed hyprtk-term"
    else
        echo ":: WARN: vendored hyprtk-term installer failed — hyprtk-term unavailable." >&2
    fi
else
    echo ":: WARN: vendored hyprtk-term missing — hyprtk-term unavailable." >&2
fi

# ── Seed the default config on a fresh install ─────────────────────────────
# bar-qt has its own config; on a machine that also has the GTK bar the backend
# migrates from it once. Ship a default so a standalone install works too.
if [ "$SYSTEM_INSTALL" -eq 1 ]; then
    [ -f "$INSTALL_DIR/config.json" ] || cp -f "$SCRIPT_DIR/config.json" "$INSTALL_DIR/config.json"
else
    if [ ! -f "$CONFIG_FILE" ] && [ -f "$SCRIPT_DIR/config.json" ]; then
        cp -f "$SCRIPT_DIR/config.json" "$CONFIG_FILE"
    fi
    # Seed from the GTK config when present (the backend's own migrator).
    python3 "$INSTALL_DIR/backend/hyprtk_bar_qt/paths.py" >/dev/null 2>&1 || true
    python3 "$QS_DIR/backend/hyprtk_bar_qt/paths.py" >/dev/null 2>&1 || true
fi

# ── Bundled `wal` (vendored pywal16) + venv ────────────────────────────────
if [ -d "$SCRIPT_DIR/vendor/pywal16/pywal" ]; then
    copy_vendor || echo ":: WARN: could not copy vendor/pywal16." >&2
    if [ ! -x "$INSTALL_DIR/venv/bin/python3" ]; then
        python3 -m venv --system-site-packages "$INSTALL_DIR/venv" \
            || echo ":: WARN: could not create the venv — is python3 (with venv) installed?" >&2
    fi
    write_wal_launcher
else
    echo ":: WARN: vendored pywal16 missing — pywal theming unavailable." >&2
fi

# ── Launcher + toggle helpers on PATH ──────────────────────────────────────
for s in "$SCRIPT_DIR"/bin/*; do
    [ -f "$s" ] || continue
    chmod +x "$s"
    ln -sf "$QS_DIR/bin/$(basename "$s")" "$BIN_DIR/$(basename "$s")"
done

# App icon: absolute path into the install dir. A bare Icon=<name> would fall
# back to whichever icon package happens to be installed.
install -Dm644 "$SCRIPT_DIR/assets/icons/$APP_NAME.svg" "$INSTALL_DIR/$APP_NAME.svg"

# Rewrite Exec and Icon to this user's actual paths.
if [ -f "$SCRIPT_DIR/$APP_NAME.desktop" ]; then
    awk -v e="$BIN_DIR/$APP_NAME" -v i="$INSTALL_DIR/$APP_NAME.svg" \
        '/^Exec=/{print "Exec=\"" e "\""; next} /^Icon=/{print "Icon=" i; next} {print}' \
        "$SCRIPT_DIR/$APP_NAME.desktop" > "$APPS_DIR/$APP_NAME.desktop"
    update-desktop-database "$APPS_DIR" 2>/dev/null || true
fi

# ── Hyprland autostart ──────────────────────────────────────────────────────
configure_autostart() {
    local dir="$HOME/.config/hypr" target=""
    if [ -f "$dir/autostart.lua" ]; then
        target="$dir/autostart.lua"
    elif [ -f "$dir/hyprland.lua" ]; then
        target="$dir/hyprland.lua"
    else
        echo ":: NOTE: no ~/.config/hypr/autostart.lua or hyprland.lua — add the"
        echo "   bar to autostart manually:"
        echo "     hl.on(\"hyprland.start\", function() hl.exec_cmd(\"~/.local/bin/$APP_NAME &\") end)"
        return 0
    fi
    if grep -q -- "-- >>> hyprtk-bar-qt autostart" "$target" 2>/dev/null \
        && grep -q -- "-- <<< hyprtk-bar-qt autostart <<<" "$target" 2>/dev/null; then
        sed -i '/-- >>> hyprtk-bar-qt autostart/,/-- <<< hyprtk-bar-qt autostart <<</d' "$target"
    fi
    if grep -q "hyprtk-bar-qt" "$target" 2>/dev/null; then
        echo ":: hyprtk-bar-qt autostart already present in $target"
        return 0
    fi
    local wall_daemon=""
    command -v awww >/dev/null 2>&1 && wall_daemon="awww-daemon"
    if [ -z "$wall_daemon" ] && command -v swww >/dev/null 2>&1; then
        wall_daemon="swww-daemon"
    fi
    {
        echo ""
        echo "-- >>> hyprtk-bar-qt autostart (added by install.sh) >>>"
        echo 'hl.on("hyprland.start", function()'
        if [ -n "$wall_daemon" ]; then
            echo "    hl.exec_cmd(\"$wall_daemon &\")"
        fi
        echo '    hl.exec_cmd("~/.local/bin/hyprtk-bar-qt &")'
        echo 'end)'
        echo '-- <<< hyprtk-bar-qt autostart <<<'
    } >> "$target"
    echo ":: Added hyprtk-bar-qt autostart to $target"
}

if [ "$SYSTEM_INSTALL" -eq 0 ]; then
    configure_autostart
fi

# Restore the config if the live file is missing but a backup exists.
if [ "$SYSTEM_INSTALL" -eq 0 ] && [ ! -f "$CONFIG_FILE" ] && [ -f "$CONFIG_DIR/config.json.bak" ]; then
    cp -f "$CONFIG_DIR/config.json.bak" "$CONFIG_FILE" 2>/dev/null || true
    echo ":: Restored config from backup"
fi

# ── Make the launcher reachable ────────────────────────────────────────────
if ! on_path "$BIN_DIR"; then
    linked=0
    if [ "$(id -u)" -eq 0 ] || command -v sudo >/dev/null 2>&1; then
        if run_root ln -sf "$BIN_DIR/$APP_NAME" "/usr/local/bin/$APP_NAME" 2>/dev/null; then
            linked=1
            for script in "$BIN_DIR"/$APP_NAME-*; do
                [ -e "$script" ] || continue
                run_root ln -sf "$script" "/usr/local/bin/$(basename "$script")" 2>/dev/null || true
            done
            [ -x "$BIN_DIR/wal" ] && run_root ln -sf "$BIN_DIR/wal" "/usr/local/bin/wal" 2>/dev/null || true
            [ -x "$BIN_DIR/qs" ] && run_root ln -sf "$BIN_DIR/qs" "/usr/local/bin/qs" 2>/dev/null || true
            echo ":: $BIN_DIR is not on PATH — linked $APP_NAME into /usr/local/bin"
        fi
    fi
    [ "$linked" -eq 0 ] && echo ":: NOTE: add $BIN_DIR to PATH, or run $BIN_DIR/$APP_NAME"
fi

# ── Self-test ───────────────────────────────────────────────────────────────
# Runs after the launcher/qs links are in place so a PATH-based check is accurate.
if deps_ok; then
    echo ":: Environment check passed ($( { command -v qs || command -v quickshell; } 2>/dev/null ))."
else
    echo ":: WARN: Quickshell (qs) not found — the bar cannot start until it is installed." >&2
fi
if [ -x "$BIN_DIR/wal" ]; then
    if "$BIN_DIR/wal" -v >/dev/null 2>&1; then
        echo ":: Bundled wal ready ($("$BIN_DIR/wal" -v 2>&1))."
    else
        echo ":: WARN: bundled wal self-test failed — pywal theming unavailable." >&2
    fi
fi
if [ -x "$BIN_DIR/hyprtk-fm" ]; then
    if "$BIN_DIR/hyprtk-fm" version >/dev/null 2>&1; then
        echo ":: Bundled file manager ready ($("$BIN_DIR/hyprtk-fm" version 2>&1))."
    else
        echo ":: WARN: hyprtk-fm installed but failed its version check." >&2
    fi
fi

echo ":: Installed to $BIN_DIR/$APP_NAME"
echo ":: Shell:   $QS_DIR"
echo ":: Scripts: $INSTALL_DIR/scripts"
echo ":: Config:  ~/.config/hyprtk-bar-qt/config.json"
echo ":: Run './install.sh --uninstall' to remove"
