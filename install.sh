#!/usr/bin/env bash
# hyprphone installer — Hyprland phone shell (nandoroid adaptation) for Arch Linux ARM.
# Non-interactive friendly: safe defaults, timestamped backups, --dry-run, --uninstall.
set -euo pipefail
USER="${USER:-$(id -un)}"   # not set in every service or container

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
STATE_DIR="$HOME/.local/state/hyprphone"
BACKUP_DIR="$STATE_DIR/backups/$(date +%Y%m%d-%H%M%S)"
STATE_FILE="$STATE_DIR/install-state"

DRY_RUN=0
ASSUME_YES=0
UNINSTALL=0
PURGE=0
SHELL_ONLY=0
NO_PACKAGES=0
NO_AUTOLOGIN=0
FORCE_ARCH=0
MODE="minimal"
SCALE_OVERRIDE=""
KEYBOARD_PKG=""
KEYBOARD_SET=0
NO_BUILD=0

# ── CLI ──────────────────────────────────────────────────────────────────────
usage() {
    cat <<'EOF'
Usage: ./install.sh [options]

  -y, --yes            Do not ask for confirmation
  -n, --dry-run        Show what would change; touch nothing
      --scale N        Hyprland monitor scale (default: auto from panel mode)
      --keyboard PKG   Install one more on-screen keyboard package (default: none).
                       A new install takes Stevia where eidolon-stevia is installed, else
                       hyprphone-kbd, which is built in; hyprphone-keyboard use NAME changes it
      --minimal        Core shell + compositor only (default)
      --full           Also install utilities, extra fonts and Google Sans Flex
      --no-packages    Skip package installation (the Rust parts are still built if cargo exists)
      --no-build       Skip building the keyboard, gestures and rescue picker (tests)
      --shell-only     Deploy only the shell, matugen config and phone preset
      --no-autologin   Skip the system-wide getty tty1 autologin drop-in
      --force-arch     Continue on a non-Arch system (no package install)
      --uninstall      Remove installed files and config hooks
      --purge          With --uninstall: also delete ~/.config/nandoroid
  -h, --help           Show this help
EOF
}

while [ $# -gt 0 ]; do
    case "$1" in
        -y|--yes) ASSUME_YES=1 ;;
        -n|--dry-run) DRY_RUN=1 ;;
        --uninstall) UNINSTALL=1 ;;
        --purge) PURGE=1 ;;
        --shell-only) SHELL_ONLY=1 ;;
        --no-autologin) NO_AUTOLOGIN=1 ;;
        --no-packages) NO_PACKAGES=1 ;;
        --no-build) NO_BUILD=1 ;;
        --touch-built) TOUCH_BUILT=1 ;;   # for update.sh: only tells whether the Rust parts are up to date
        --force-arch) FORCE_ARCH=1 ;;
        --minimal) MODE="minimal" ;;
        --full) MODE="full" ;;
        --scale)
            shift
            [ $# -gt 0 ] || { echo "--scale needs a value" >&2; exit 2; }
            SCALE_OVERRIDE="$1"
            ;;
        --scale=*) SCALE_OVERRIDE="${1#*=}" ;;
        --keyboard)
            shift
            [ $# -gt 0 ] || { echo "--keyboard needs a value" >&2; exit 2; }
            KEYBOARD_PKG="$1"; KEYBOARD_SET=1
            ;;
        --keyboard=*) KEYBOARD_PKG="${1#*=}"; KEYBOARD_SET=1 ;;
        -h|--help) usage; exit 0 ;;
        *) echo "Unknown option: $1" >&2; usage >&2; exit 2 ;;
    esac
    shift
done

# What the installed ones were built from: without cargo they stay as long as it is the same
TOUCH_STAMP="$HOME/.local/state/hyprphone/touch-built"
touch_sum() { (cd "$REPO_DIR" && find touch config/systemd -path touch/target -prune -o -type f -print0 | LC_ALL=C sort -z | xargs -0 sha256sum | sha256sum | cut -c1-64); }
touch_built() {
    local b
    for b in touch-shell hyprphone-kbd hyprphone-rescue hyprphone-screen; do [ -x "$HOME/.local/bin/$b" ] || return 1; done
    [ "$(cat "$TOUCH_STAMP" 2>/dev/null)" = "$(touch_sum)" ]
}
if [ "${TOUCH_BUILT:-0}" = 1 ]; then touch_built; exit; fi

# ── UI helpers ───────────────────────────────────────────────────────────────
if [ -t 1 ]; then
    C_BLUE=$'\033[1;34m'; C_GREEN=$'\033[1;32m'; C_YELLOW=$'\033[1;33m'
    C_RED=$'\033[1;31m'; C_DIM=$'\033[2m'; C_RST=$'\033[0m'
else
    C_BLUE=""; C_GREEN=""; C_YELLOW=""; C_RED=""; C_DIM=""; C_RST=""
fi

info()  { echo "${C_BLUE}==>${C_RST} $*"; }
ok()    { echo "${C_GREEN}  +${C_RST} $*"; }
warn()  { echo "${C_YELLOW}  !${C_RST} $*"; }
die()   { echo "${C_RED}  x${C_RST} $*" >&2; exit 1; }

# Run a command (or print it in --dry-run mode).
run() {
    if [ "$DRY_RUN" = "1" ]; then
        echo "${C_DIM}  [dry-run] $*${C_RST}"
    else
        "$@"
    fi
}

SUDO=""
if [ "$(id -u)" -ne 0 ]; then
    if command -v sudo >/dev/null 2>&1; then SUDO="sudo"; fi
fi

# ── System checks ────────────────────────────────────────────────────────────
is_arch() {
    [ -f /etc/os-release ] || return 1
    # shellcheck disable=SC1091
    . /etc/os-release
    [ "${ID:-}" = "arch" ] || [ "${ID_LIKE:-}" = "arch" ] || command -v pacman >/dev/null 2>&1
}

detect_scale() {
    if [ -n "$SCALE_OVERRIDE" ]; then
        awk -v s="$SCALE_OVERRIDE" 'BEGIN {
            if (s !~ /^[0-9]+([.][0-9]+)?$/ || s < 1 || s > 3) exit 1
        }' || die "--scale must be a number between 1 and 3"
        printf '%s\n' "$SCALE_OVERRIDE"
        return
    fi
    local f line width=""
    for f in /sys/class/drm/card*-*/modes; do
        [ -r "$f" ] || continue
        line="$(head -n1 "$f" 2>/dev/null || true)"
        case "$line" in
            [0-9]*x[0-9]*) width="${line%%x*}"; break ;;
        esac
    done
    if [ -z "$width" ]; then
        echo "2.25"
        return
    fi
    awk -v w="$width" 'BEGIN {
        s = w / 480.0
        s = int(s * 4 + 0.5) / 4
        if (s < 1) s = 1
        if (s > 3) s = 3
        printf "%g\n", s
    }'
}

# ── Package installation ─────────────────────────────────────────────────────
FAILED_PKGS=()
SKIPPED_AUR=0

pkg_installed() {
    command -v pacman >/dev/null 2>&1 && pacman -Q "$1" >/dev/null 2>&1
}

install_one_pkg() {
    local pkg="$1"
    [ -n "$pkg" ] || return 0
    if [ "$DRY_RUN" != "1" ] && pkg_installed "$pkg"; then
        ok "$pkg already installed"
        return 0
    fi
    if [ "$DRY_RUN" = "1" ]; then
        echo "${C_DIM}  [dry-run] pacman -S --needed --noconfirm $pkg${C_RST}"
        return 0
    fi
    if command -v pacman >/dev/null 2>&1 && $SUDO pacman -S --needed --noconfirm "$pkg" >/dev/null 2>&1; then
        ok "installed $pkg"
        return 0
    fi
    local helper
    for helper in paru yay; do
        if command -v "$helper" >/dev/null 2>&1; then
            info "$pkg not in sync repos, trying $helper..."
            if "$helper" -S --needed --noconfirm "$pkg" >/dev/null 2>&1; then
                ok "installed $pkg ($helper)"
                return 0
            fi
        fi
    done
    warn "could not install $pkg (install manually: pacman/paru -S $pkg)"
    FAILED_PKGS+=("$pkg")
    return 1
}

install_pkgs() {
    local pkg
    for pkg in "$@"; do
        install_one_pkg "$pkg" || true
    done
}

# ── Configuration lists ──────────────────────────────────────────────────────
CORE_PKGS=(
    hyprland
    quickshell-git
    qt6-declarative qt6-svg qt6-wayland
    python jq
    wtype brightnessctl
    rust fontconfig git modemmanager
    gcc pkgconf
    squeekboard
    pipewire wireplumber networkmanager bluez bluez-utils
    libnotify polkit playerctl upower
    xdg-desktop-portal-hyprland xdg-desktop-portal-gtk
    wl-clipboard cliphist grim
    matugen-bin
    ttf-material-symbols-variable-git noto-fonts-emoji
)

FULL_PKGS=(
    ttf-jetbrains-mono-nerd noto-fonts-cjk
    slurp wf-recorder imagemagick ffmpeg
    cava hyprpicker hyprlock hyprsunset
    zenity translate-shell
    nwg-look qt5ct qt6ct adw-gtk-theme breeze breeze-icons
    kitty fish starship
)

# ── File deployment helpers ──────────────────────────────────────────────────
backup_existing() {
    local path="$1" rel dest
    [ -e "$path" ] || return 0
    rel="${path#"$HOME"/}"
    dest="$BACKUP_DIR/$rel"
    run mkdir -p "$(dirname "$dest")"
    run cp -a "$path" "$dest"
    ok "backed up ~/$rel -> ${dest#"$HOME"/}"
}

install_google_sans() {
    if [ "$DRY_RUN" != "1" ] && fc-list 2>/dev/null | grep -qi "Google Sans Flex"; then
        ok "Google Sans Flex already installed"
        return 0
    fi
    local src="$BACKUP_DIR/google-sans-flex-src"
    local target="$HOME/.local/share/fonts/hyprphone-google-sans-flex"
    if [ "$DRY_RUN" = "1" ]; then
        echo "${C_DIM}  [dry-run] git clone --depth 1 https://github.com/end-4/google-sans-flex.git && copy fonts to $target && fc-cache${C_RST}"
        return 0
    fi
    if git clone --depth 1 https://github.com/end-4/google-sans-flex.git "$src" >/dev/null 2>&1; then
        mkdir -p "$target"
        cp -r "$src"/* "$target"/
        rm -rf "$src"
        fc-cache -f >/dev/null 2>&1 || true
        ok "Google Sans Flex installed to $target"
    else
        warn "could not download Google Sans Flex (shell falls back to system font)"
    fi
}

# touch-shell gives apps their touches through a virtual touchscreen (/dev/uinput). The rule
# lets the input group open it; the module line loads it at boot where it is not built in.
UINPUT_RULE=/etc/udev/rules.d/60-hyprphone-uinput.rules
setup_uinput() {
    local as_root=""
    [ "$(id -u)" = 0 ] || as_root="${SUDO:+sudo -n}"
    if [ "$(id -u)" != 0 ] && [ -z "$as_root" ]; then
        warn "no root access: $UINPUT_RULE not written; gestures work, but apps see their touches too"
        return 0
    fi
    if [ "$DRY_RUN" = "1" ]; then
        echo "${C_DIM}  [dry-run] write $UINPUT_RULE and /etc/modules-load.d/hyprphone.conf${C_RST}"
        return 0
    fi
    if printf '%s\n' 'KERNEL=="uinput", GROUP="input", MODE="0660", OPTIONS+="static_node=uinput"' | $as_root tee "$UINPUT_RULE" >/dev/null 2>&1 \
        && echo uinput | $as_root tee /etc/modules-load.d/hyprphone.conf >/dev/null 2>&1; then
        $as_root modprobe uinput 2>/dev/null || true
        $as_root udevadm control --reload 2>/dev/null || true
        $as_root udevadm trigger --name-match=uinput 2>/dev/null || true
        ok "/dev/uinput is open to the input group ($UINPUT_RULE)"
    else
        warn "could not write $UINPUT_RULE; gestures work, but apps see their touches too"
    fi
}

# ── Uninstall ────────────────────────────────────────────────────────────────
do_uninstall() {
    [ -f "$STATE_FILE" ] && . "$STATE_FILE" || true

    info "Removing hyprphone files..."
    for path in \
        "$HOME/.config/quickshell/nandoroid" \
        "$HOME/.config/hypr/nandoroid" \
        "$HOME/.local/bin/hyprphone-power" \
        "$HOME/.local/bin/hyprphone-kbd-report" \
        "$HOME/.local/bin/hyprphone-osk" \
        "$HOME/.config/systemd/user/hyprphone-osk@.service" \
        "$HOME/.local/share/squeekboard/keyboards/terminal/ru.yaml" \
        "$HOME/.local/share/applications/hyprphone-keyboard.desktop" \
        "$HOME/.config/hyprphone/keyboard" \
        "$HOME/.local/bin/hyprphone-keyboard" \
        "$HOME/.local/bin/touch-shell" \
        "$HOME/.local/bin/hyprphone-ime" \
        "$HOME/.local/bin/hyprphone-kbd" \
        "$HOME/.local/bin/hyprphone-rescue" \
        "$HOME/.local/bin/hyprphone-screen" \
        "$HOME/.local/bin/hyprphone-plugin" \
        "$HOME/.local/bin/hyprphone-tools" \
        "$HOME/.local/state/hyprphone/touch-built" \
        "$HOME/.local/share/hyprphone/plugin" \
        "$HOME/.cache/hyprphone" \
        "$HOME/.config/systemd/user/hyprphone-kbd.service" \
        "$HOME/.config/systemd/user/hyprphone-touch.service" \
        "$HOME/.config/systemd/user/hyprphone-screen.service" \
        "$HOME/.config/systemd/user/hyprphone-levels.service" \
        "$HOME/.config/hyprphone/levels.conf" \
        "$HOME/.config/pipewire/pipewire-pulse.conf.d/60-hyprphone-roles.conf" \
        "$HOME/.config/pipewire/client.conf.d/60-hyprphone-roles.conf" \
        "$HOME/.local/bin/hyprphone-update" \
        "$HOME/.local/share/hyprphone/source" \
        "$HOME/.local/share/fonts/hyprphone-google-sans-flex"; do
        if [ -e "$path" ]; then
            run rm -rf "$path"
            ok "removed ${path#"$HOME"/}"
        fi
    done

    # a link, dangling by now
    run rm -f "$HOME/.config/systemd/user/pipewire.service.wants/hyprphone-levels.service"

    # Remove require block we injected into an existing hyprland.lua
    if [ -f "$HOME/.config/hypr/hyprland.lua" ]; then
        if grep -q '^-- >>> hyprphone >>>$' "$HOME/.config/hypr/hyprland.lua" 2>/dev/null; then
            if [ "$DRY_RUN" = "1" ]; then
                echo "${C_DIM}  [dry-run] strip hyprphone block from ~/.config/hypr/hyprland.lua${C_RST}"
            else
                sed -i '/^-- >>> hyprphone >>>$/,/^-- <<< hyprphone <<<$/d' "$HOME/.config/hypr/hyprland.lua"
                ok "removed hyprphone block from hyprland.lua"
            fi
        elif grep -q '^--  Hyprphone: main Hyprland configuration' "$HOME/.config/hypr/hyprland.lua" 2>/dev/null; then
            run rm -f "$HOME/.config/hypr/hyprland.lua"
            ok "removed hyprphone hyprland.lua"
        fi
    fi

    if [ -f "$HOME/.bash_profile" ] && grep -q '^# >>> hyprphone >>>$' "$HOME/.bash_profile" 2>/dev/null; then
        if [ "$DRY_RUN" = "1" ]; then
            echo "${C_DIM}  [dry-run] strip hyprphone block from ~/.bash_profile${C_RST}"
        else
            sed -i '/^# >>> hyprphone >>>$/,/^# <<< hyprphone <<<$/d' "$HOME/.bash_profile"
            ok "removed tty1 autostart block from ~/.bash_profile"
        fi
    fi

    local autologin="/etc/systemd/system/getty@tty1.service.d/autologin.conf"
    if [ "$NO_AUTOLOGIN" != "1" ] && [ -f "$autologin" ] && grep -q 'hyprphone' "$autologin" 2>/dev/null; then
        run $SUDO rm -f "$autologin"
        run $SUDO systemctl daemon-reload || true
        ok "removed tty1 autologin drop-in"
    fi

    if [ -f "$UINPUT_RULE" ]; then
        run $SUDO rm -f "$UINPUT_RULE" /etc/modules-load.d/hyprphone.conf
        ok "removed $UINPUT_RULE"
    fi

    if [ "$PURGE" = "1" ] && [ -e "$HOME/.config/nandoroid" ]; then
        run rm -rf "$HOME/.config/nandoroid"
        ok "removed ~/.config/nandoroid"
    fi

    if [ "$DRY_RUN" != "1" ]; then
        rm -f "$STATE_FILE"
    fi
    info "Uninstall complete. Backups remain in ${BACKUP_DIR%/*} (and earlier timestamped dirs)."
}

if [ "$UNINSTALL" = "1" ]; then
    do_uninstall
    exit 0
fi

# ── Main ─────────────────────────────────────────────────────────────────────
[ -d "$REPO_DIR/config/shell" ] || die "config/shell missing; run install.sh from the hyprphone repo"
[ -d "$REPO_DIR/config/hypr" ] || die "config/hypr missing; run install.sh from the hyprphone repo"

if ! is_arch; then
    if [ "$FORCE_ARCH" = "1" ]; then
        warn "non-Arch system detected; continuing because --force-arch was given (package install will fail)"
        NO_PACKAGES=1
    else
        die "this installer targets Arch Linux (ARM). Re-run with --force-arch to deploy files anyway"
    fi
fi

if [ "$DRY_RUN" = "1" ]; then
    info "DRY-RUN: no files or packages will be changed"
fi

SCALE="$(detect_scale)"
info "Hyprland monitor scale: ${C_GREEN}$SCALE${C_RST}"

if [ "$ASSUME_YES" != "1" ] && [ -t 0 ] && [ "$DRY_RUN" != "1" ]; then
    read -rp "Install hyprphone into $HOME (shell + phone configs, with backups)? [Y/n] " ans
    case "${ans:-y}" in
        [Yy]*) ;;
        *) echo "Aborted."; exit 0 ;;
    esac
fi

if [ "$DRY_RUN" != "1" ]; then
    mkdir -p "$STATE_DIR" "$HOME/.local/bin" "$HOME/.config/hypr" "$HOME/.config/nandoroid"
else
    echo "${C_DIM}  [dry-run] mkdir -p $STATE_DIR $HOME/.local/bin $HOME/.config/hypr $HOME/.config/nandoroid${C_RST}"
fi

# 1. Packages ────────────────────────────────────────────────────────────────
if [ "$SHELL_ONLY" = "1" ] || [ "$NO_PACKAGES" = "1" ]; then
    info "Skipping package installation"
else
    info "Installing packages ($MODE mode)"
    install_pkgs "${CORE_PKGS[@]}"
    # battery level and charging state in the status bar come from UPower
    # (D-Bus starts it on demand too; enabling it has it ready at boot)
    if [ "$DRY_RUN" = "1" ]; then
        echo "${C_DIM}  [dry-run] systemctl enable --now upower.service${C_RST}"
    elif command -v systemctl >/dev/null 2>&1 && $SUDO systemctl enable --now upower.service >/dev/null 2>&1; then
        ok "upower.service enabled"
    else
        warn "could not enable upower.service; the battery icon may stay empty"
    fi

    # hyprphone-kbd is built below; another keyboard's package only on request
    if [ "$KEYBOARD_SET" = "1" ] && [ "$KEYBOARD_PKG" != "none" ] && [ -n "$KEYBOARD_PKG" ]; then
        install_one_pkg "$KEYBOARD_PKG" || true
    fi

    if [ "$MODE" = "full" ]; then
        install_pkgs "${FULL_PKGS[@]}"
        install_google_sans
    fi
fi

# 2. Shell ────────────────────────────────────────────────────────────────────
info "Deploying nandoroid shell (phone-adapted)"
SHELL_DST="$HOME/.config/quickshell/nandoroid"
backup_existing "$SHELL_DST"
run rm -rf "$SHELL_DST"
run mkdir -p "$HOME/.config/quickshell"
run cp -a "$REPO_DIR/config/shell" "$SHELL_DST"
run chmod +x "$SHELL_DST/scripts"/*.sh 2>/dev/null || true
ok "shell -> ~/.config/quickshell/nandoroid"

# 3. Matugen config ──────────────────────────────────────────────────────────
info "Deploying matugen theme templates"
if [ -d "$REPO_DIR/config/matugen" ]; then
    MATUGEN_DST="$HOME/.config/matugen"
    backup_existing "$MATUGEN_DST"
    run mkdir -p "$MATUGEN_DST"
    run cp -a "$REPO_DIR/config/matugen/." "$MATUGEN_DST/"
    ok "matugen -> ~/.config/matugen"
fi

# 4. Phone preset for shell config (never overwrite user's) ──────────────────
NANDO_CFG="$HOME/.config/nandoroid/config.json"
if [ -e "$NANDO_CFG" ]; then
    ok "keeping existing ~/.config/nandoroid/config.json"
else
    run cp "$REPO_DIR/config/nandoroid/config.json" "$NANDO_CFG"
    ok "phone preset -> ~/.config/nandoroid/config.json"
fi

# 5. Keyboard toggle script ──────────────────────────────────────────────────
info "Installing hyprphone-keyboard helper"
run install -Dm755 "$REPO_DIR/scripts/hyprphone-keyboard.sh" "$HOME/.local/bin/hyprphone-keyboard"
ok "hyprphone-keyboard -> ~/.local/bin/hyprphone-keyboard"
# Phosh's keyboards, the other choices (hyprphone-keyboard use squeekboard|stevia): their
# runner, its service and the Russian terminal layout squeekboard lacks
run install -Dm755 "$REPO_DIR/scripts/hyprphone-osk.sh" "$HOME/.local/bin/hyprphone-osk"
run install -Dm644 "$REPO_DIR/config/systemd/hyprphone-osk@.service" "$HOME/.config/systemd/user/hyprphone-osk@.service"
run install -Dm644 "$REPO_DIR/config/squeekboard/keyboards/terminal/ru.yaml" "$HOME/.local/share/squeekboard/keyboards/terminal/ru.yaml"
ok "squeekboard/Stevia runner, service and Russian terminal layout"
# The way to the other keyboard without typing: an app, in the drawer and in the rescue picker
if [ "$DRY_RUN" = "1" ]; then
    echo "${C_DIM}  [dry-run] write ~/.local/share/applications/hyprphone-keyboard.desktop${C_RST}"
else
    mkdir -p "$HOME/.local/share/applications"
    sed "s|@HOME@|$HOME|" "$REPO_DIR/config/applications/hyprphone-keyboard.desktop" > "$HOME/.local/share/applications/hyprphone-keyboard.desktop"
fi
# Stevia is for new installs only: one from before, where nothing was chosen, keeps
# hyprphone-kbd. The state file is written at the end of every install.
KBD_CHOICE="$HOME/.config/hyprphone/keyboard"
if [ ! -e "$STATE_FILE" ] && [ ! -e "$KBD_CHOICE" ] && [ "$SHELL_ONLY" != "1" ] && [ "$DRY_RUN" != "1" ]; then
    mkdir -p "$(dirname "$KBD_CHOICE")"
    sh "$REPO_DIR/scripts/hyprphone-keyboard.sh" default > "$KBD_CHOICE"
fi
ok "on-screen keyboard: $(cat "$KBD_CHOICE" 2>/dev/null || echo hyprphone-kbd) (hyprphone-keyboard use NAME changes it)"
run install -Dm755 "$REPO_DIR/scripts/hyprphone-power.sh" "$HOME/.local/bin/hyprphone-power"
ok "hyprphone-power -> ~/.local/bin/hyprphone-power (power menu)"
run install -Dm755 "$REPO_DIR/scripts/hyprphone-kbd-report.sh" "$HOME/.local/bin/hyprphone-kbd-report"
ok "hyprphone-kbd-report -> ~/.local/bin/hyprphone-kbd-report (keyboard debug log)"

# Electron and Chromium apps run on Xwayland and talk to no input method unless told
# otherwise, so the on-screen keyboard never opened for them. These flags files are
# read by Arch's electron and chromium launchers; lines are added, never replaced.
add_flags() {
    local f="$1" flag
    shift
    for flag in "$@"; do
        if [ "$DRY_RUN" = "1" ]; then
            echo "${C_DIM}  [dry-run] add $flag to ${f#"$HOME"/}${C_RST}"
        elif ! grep -qxF -- "$flag" "$f" 2>/dev/null; then
            mkdir -p "$(dirname "$f")"
            printf '%s\n' "$flag" >> "$f"
        fi
    done
}
for flags in electron-flags.conf chromium-flags.conf; do
    add_flags "$HOME/.config/$flags" --ozone-platform-hint=auto --enable-wayland-ime --wayland-text-input-version=3
done
ok "Electron/Chromium apps: Wayland input method on (~/.config/electron-flags.conf, chromium-flags.conf)"

# 5b. Rust parts: touch daemon, on-screen keyboard, rescue app picker ─────────
info "Building touch-shell, hyprphone-kbd, hyprphone-rescue and hyprphone-screen"
[ "$SHELL_ONLY" = "1" ] || run install -Dm755 "$REPO_DIR/scripts/hyprphone-tools.sh" "$HOME/.local/bin/hyprphone-tools"
# --no-packages only skips pacman: these are built whenever cargo is there, because
# without them the phone has no on-screen keyboard, gestures or rescue picker
# (Eidolon's desktop setup runs this installer with --no-packages).
if [ "$SHELL_ONLY" = "1" ] || [ "$NO_BUILD" = "1" ]; then
    warn "touch-shell, hyprphone-kbd, hyprphone-rescue, hyprphone-screen not built (--shell-only or --no-build)"
elif ! command -v cargo >/dev/null 2>&1 && touch_built; then
    ok "unchanged since they were built"
elif command -v cargo >/dev/null 2>&1 || [ "$DRY_RUN" = "1" ]; then
    run cargo build --release --manifest-path "$REPO_DIR/touch/Cargo.toml"
    run install -Dm755 "$REPO_DIR/touch/target/release/touch-shell" "$HOME/.local/bin/touch-shell"
    run install -Dm755 "$REPO_DIR/touch/target/release/hyprphone-kbd" "$HOME/.local/bin/hyprphone-kbd"
    run install -Dm755 "$REPO_DIR/touch/target/release/hyprphone-rescue" "$HOME/.local/bin/hyprphone-rescue"
    run install -Dm755 "$REPO_DIR/touch/target/release/hyprphone-screen" "$HOME/.local/bin/hyprphone-screen"
    # hyprphone-kbd replaces the older hyprphone-ime helper
    [ -e "$HOME/.local/bin/hyprphone-ime" ] && run rm -f "$HOME/.local/bin/hyprphone-ime"
    run install -Dm644 "$REPO_DIR/config/systemd/hyprphone-kbd.service" "$HOME/.config/systemd/user/hyprphone-kbd.service"
    run install -Dm644 "$REPO_DIR/config/systemd/hyprphone-touch.service" "$HOME/.config/systemd/user/hyprphone-touch.service"
    run install -Dm644 "$REPO_DIR/config/systemd/hyprphone-screen.service" "$HOME/.config/systemd/user/hyprphone-screen.service"
    run systemctl --user daemon-reload || true
    # touch-shell reads the touchscreen through evdev (/dev/input/event*, group input)
    if id -nG "$USER" 2>/dev/null | tr ' ' '\n' | grep -qx input; then
        ok "$USER is in the input group (touch gestures can read the touchscreen)"
    elif [ "$(id -u)" = 0 ] && run usermod -aG input "$USER"; then
        ok "added $USER to the input group for touch gestures; takes effect after a reboot or new login"
    elif [ -n "$SUDO" ] && run sudo -n usermod -aG input "$USER" 2>/dev/null; then
        ok "added $USER to the input group for touch gestures; takes effect after a reboot or new login"
    else
        warn "could not add $USER to the input group: run 'sudo usermod -aG input $USER' and reboot, or touch gestures stay off"
    fi
    setup_uinput
    if [ "$DRY_RUN" != "1" ]; then mkdir -p "$(dirname "$TOUCH_STAMP")" && touch_sum > "$TOUCH_STAMP"; fi
    ok "touch-shell, hyprphone-kbd, hyprphone-rescue, hyprphone-screen -> ~/.local/bin (user services hyprphone-*.service)"
else
    warn "cargo not found, so the on-screen keyboard (hyprphone-kbd), touch gestures (touch-shell), the rescue picker and screen off (hyprphone-screen) were NOT installed"
    warn "install rust (sudo pacman -S rust) and run ./install.sh again"
    FAILED_PKGS+=("rust (for hyprphone-kbd, touch-shell, hyprphone-rescue, hyprphone-screen)")
fi

# Separate levels for media, notifications and alarms (config/pipewire/). The unit starts
# with PipeWire and only where Eidolon's sink for the phone's speaker is.
if [ "$SHELL_ONLY" != "1" ]; then
    info "Setting up the sound levels"
    run install -Dm644 "$REPO_DIR/config/pipewire/hyprphone-levels.conf" "$HOME/.config/hyprphone/levels.conf"
    for d in pipewire-pulse.conf.d client.conf.d; do
        run install -Dm644 "$REPO_DIR/config/pipewire/hyprphone-roles.conf" "$HOME/.config/pipewire/$d/60-hyprphone-roles.conf"
    done
    units="$HOME/.config/systemd/user"
    run install -Dm644 "$REPO_DIR/config/systemd/hyprphone-levels.service" "$units/hyprphone-levels.service"
    # what `systemctl --user enable` does, also where the user's systemd is not running yet
    run mkdir -p "$units/pipewire.service.wants"
    run ln -sfn ../hyprphone-levels.service "$units/pipewire.service.wants/hyprphone-levels.service"
    ok "hyprphone-levels.service: media, notifications and alarms each have a level (from the next start)"
fi

# The Hyprland plugin: it is tied to one Hyprland build, so the helper builds it here and
# again at a session's start after an update.
if [ "$SHELL_ONLY" != "1" ]; then
    run install -Dm755 "$REPO_DIR/scripts/hyprphone-plugin.sh" "$HOME/.local/bin/hyprphone-plugin"
fi
run install -Dm644 "$REPO_DIR/plugin/hpnav.cpp" "$HOME/.local/share/hyprphone/plugin/hpnav.cpp"
if [ "$NO_BUILD" = "1" ] || [ "$SHELL_ONLY" = "1" ]; then
    :
elif [ "$DRY_RUN" = "1" ]; then
    echo "${C_DIM}  [dry-run] hyprphone-plugin build${C_RST}"
elif "$HOME/.local/bin/hyprphone-plugin" build; then
    ok "Hyprland plugin built (the app window follows the finger)"
else
    warn "Hyprland plugin not built (g++, pkgconf and Hyprland headers needed); Recents moves pictures instead"
fi

# 5c. Updater (Settings > About > Updates, or hyprphone-update) ─────────
# It needs a git checkout of TupaMem/hyprphone. A checkout this installer runs from
# is used as is; otherwise (Eidolon installs from an unpacked archive) a clone is
# kept in ~/.local/share/hyprphone/source.
HYPRPHONE_REPO_URL="${HYPRPHONE_REPO:-https://github.com/TupaMem/hyprphone}"
UPDATE_SRC="$HOME/.local/share/hyprphone/source"
UPDATE_DIR=""
info "Setting up the updater"
if [ "$SHELL_ONLY" != "1" ]; then
    # always there, also without git or a network: it clones by itself when first run
    run install -Dm755 "$REPO_DIR/scripts/hyprphone-update.sh" "$HOME/.local/bin/hyprphone-update"
fi
if [ "$SHELL_ONLY" = "1" ]; then
    : # an update itself runs with --shell-only; it keeps what was set up before
else
    origin="$(git -C "$REPO_DIR" remote get-url origin 2>/dev/null || true)"
    case "$origin" in
        *TupaMem/hyprphone*) UPDATE_DIR="$REPO_DIR" ;;
        *)
            if [ -f "$UPDATE_SRC/update.sh" ]; then
                UPDATE_DIR="$UPDATE_SRC"
                ok "updater checkout already in ${UPDATE_SRC#"$HOME"/}"
            elif run env HYPRPHONE_REPO="$HYPRPHONE_REPO_URL" bash "$REPO_DIR/scripts/hyprphone-update.sh" --clone-only; then
                UPDATE_DIR="$UPDATE_SRC"
                ok "cloned $HYPRPHONE_REPO_URL -> ${UPDATE_SRC#"$HOME"/}"
            else
                warn "no updater checkout yet (the reason is above); run hyprphone-update online and it fetches one"
                FAILED_PKGS+=("updater checkout (run hyprphone-update)")
            fi
            ;;
    esac
fi
if [ -n "$UPDATE_DIR" ]; then
    # the shell's update page and version label read this file
    STATE_JSON="$HOME/.config/nandoroid/install_state.json"
    channel="canary"
    if [ -f "$STATE_JSON" ] && command -v python3 >/dev/null 2>&1; then
        channel="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1])).get("channel","canary"))' "$STATE_JSON" 2>/dev/null || echo canary)"
    fi
    if [ "$DRY_RUN" = "1" ]; then
        echo "${C_DIM}  [dry-run] write $STATE_JSON (install_dir $UPDATE_DIR)${C_RST}"
    else
        mkdir -p "$(dirname "$STATE_JSON")"
        printf '{\n    "inject": false,\n    "install_dir": "%s",\n    "channel": "%s"\n}\n' "$UPDATE_DIR" "$channel" > "$STATE_JSON"
    fi
    ok "updates from $HYPRPHONE_REPO_URL ($channel): Settings > About > Updates, or hyprphone-update"
fi

# 6. Hyprland config ─────────────────────────────────────────────────────────
INSTALLED_MAIN_HYPR=0
ADDED_BASH_PROFILE=0
ADDED_AUTOLOGIN=0
KEYBOARD_PKG_EFFECTIVE="none"

if [ "$SHELL_ONLY" = "1" ]; then
    info "Shell-only mode: skipping Hyprland config and session autostart"
else
    info "Deploying Hyprland phone config"
    HYPR_DST="$HOME/.config/hypr/nandoroid"
    # Preserve user's local overrides across upgrades
    USER_PERSIST=""
    if [ -f "$HYPR_DST/user_persistence.lua" ]; then
        USER_PERSIST="$(cat "$HYPR_DST/user_persistence.lua")"
    fi
    backup_existing "$HYPR_DST"
    run rm -rf "$HYPR_DST"
    run mkdir -p "$HYPR_DST"
    run cp -a "$REPO_DIR/config/hypr/nandoroid/." "$HYPR_DST/"
    if [ -n "$USER_PERSIST" ] && [ "$DRY_RUN" != "1" ]; then
        printf '%s\n' "$USER_PERSIST" > "$HYPR_DST/user_persistence.lua"
    fi
    # Write detected monitor scale into the installed phone.lua
    if [ "$DRY_RUN" = "1" ]; then
        echo "${C_DIM}  [dry-run] set monitor scale = \"$SCALE\" in ~/.config/hypr/nandoroid/phone.lua${C_RST}"
    else
        sed -i "s/scale = \"[0-9.]*\"/scale = \"$SCALE\"/" "$HYPR_DST/phone.lua"
    fi
    ok "hyprland phone module -> ~/.config/hypr/nandoroid"

    HYPR_MAIN="$HOME/.config/hypr/hyprland.lua"
    HYPR_CONF="$HOME/.config/hypr/hyprland.conf"
    if [ -f "$HYPR_MAIN" ]; then
        if grep -q 'require("nandoroid/phone")' "$HYPR_MAIN" 2>/dev/null; then
            ok "hyprland.lua already loads the nandoroid module"
        else
            backup_existing "$HYPR_MAIN"
            if [ "$DRY_RUN" = "1" ]; then
                echo "${C_DIM}  [dry-run] append hyprphone require block to ~/.config/hypr/hyprland.lua${C_RST}"
            else
                cat >> "$HYPR_MAIN" <<'EOF'

-- >>> hyprphone >>>
require("nandoroid/phone")
require("nandoroid/nandoroid")
require("nandoroid/gestures")
require("nandoroid/user_persistence")
-- <<< hyprphone <<<
EOF
            fi
            ok "injected hyprphone module into existing hyprland.lua"
        fi
    elif [ -f "$HYPR_CONF" ]; then
        warn "found ~/.config/hypr/hyprland.conf (not Lua); hyprphone's Hyprland module is Lua-only."
        warn "hyprphone gestures/autostart were installed to ~/.config/hypr/nandoroid/ but were NOT activated."
        warn "Add the same settings to your .conf, or migrate to hyprland.lua and require the module."
    else
        run cp "$REPO_DIR/config/hypr/hyprland.lua" "$HYPR_MAIN"
        INSTALLED_MAIN_HYPR=1
        ok "fresh Hyprland config -> ~/.config/hypr/hyprland.lua"
    fi

    # tty1 autostart via login shell profile
    info "Configuring tty1 session autostart"
    BASH_PROFILE="$HOME/.bash_profile"
    if [ -f "$BASH_PROFILE" ] && grep -q '^# >>> hyprphone >>>$' "$BASH_PROFILE" 2>/dev/null; then
        ok "tty1 autostart already present in ~/.bash_profile"
    else
        backup_existing "$BASH_PROFILE"
        if [ "$DRY_RUN" = "1" ]; then
            echo "${C_DIM}  [dry-run] append tty1 Hyprland autostart block to ~/.bash_profile${C_RST}"
        else
            [ -f "$BASH_PROFILE" ] || touch "$BASH_PROFILE"
            cat >> "$BASH_PROFILE" <<'EOF'

# >>> hyprphone >>>
if [ -z "${WAYLAND_DISPLAY:-}" ] && [ "$(tty 2>/dev/null || true)" = "/dev/tty1" ] && [ -z "${DISPLAY:-}" ] && ! pgrep -x Hyprland >/dev/null 2>&1; then
    if command -v Hyprland >/dev/null 2>&1; then
        exec Hyprland
    elif command -v start-hyprland >/dev/null 2>&1; then
        exec start-hyprland
    fi
fi
# <<< hyprphone <<<
EOF
        fi
        ADDED_BASH_PROFILE=1
        ok "tty1 autostart block -> ~/.bash_profile"
    fi

    # getty autologin on tty1 (needed for the profile block above to run)
    AUTOLOGIN_DIR="/etc/systemd/system/getty@tty1.service.d"
    AUTOLOGIN_FILE="$AUTOLOGIN_DIR/autologin.conf"
    if [ "$NO_AUTOLOGIN" = "1" ]; then
        ok "skipping getty tty1 autologin (--no-autologin); tty1 profile hook still installed"
    elif [ -f "$AUTOLOGIN_FILE" ] && grep -q "hyprphone: autologin" "$AUTOLOGIN_FILE" 2>/dev/null; then
        ok "getty tty1 autologin already configured"
    elif [ "$DRY_RUN" = "1" ]; then
        echo "${C_DIM}  [dry-run] write $AUTOLOGIN_FILE (--autologin ${USER:-$LOGNAME}) and systemctl daemon-reload${C_RST}"
    else
        if $SUDO mkdir -p "$AUTOLOGIN_DIR" 2>/dev/null \
            && printf '# hyprphone: autologin\n[Service]\nExecStart=\nExecStart=-/sbin/agetty -o "-p -f --" --autologin %s --noclear %%I $TERM\n' "${USER:-$(id -un)}" \
                | $SUDO tee "$AUTOLOGIN_FILE" >/dev/null 2>&1; then
            $SUDO systemctl daemon-reload >/dev/null 2>&1 || true
            ADDED_AUTOLOGIN=1
            ok "getty tty1 autologin enabled for ${USER:-$(id -un)}"
        else
            warn "could not enable tty1 autologin (no sudo?); log in on tty1 manually or enable autologin yourself"
        fi
    fi
fi

# 7. State ───────────────────────────────────────────────────────────────────
if [ "$DRY_RUN" = "1" ]; then
    echo "${C_DIM}  [dry-run] write $STATE_FILE${C_RST}"
else
    cat > "$STATE_FILE" <<EOF
SCALE=$SCALE
MODE=$MODE
INSTALLED_MAIN_HYPR=$INSTALLED_MAIN_HYPR
ADDED_BASH_PROFILE=$ADDED_BASH_PROFILE
ADDED_AUTOLOGIN=$ADDED_AUTOLOGIN
EOF
fi

# 8. Summary ─────────────────────────────────────────────────────────────────
echo
info "hyprphone installed"
echo "  shell:     ~/.config/quickshell/nandoroid (start: quickshell -c nandoroid)"
if [ "$SHELL_ONLY" != "1" ]; then
    echo "  hyprland:  ~/.config/hypr/nandoroid (+ hyprland.lua)"
    echo "  monitor:   scale $SCALE (edit scale in ~/.config/hypr/nandoroid/phone.lua if needed)"
    echo "  gestures:  edge left/right = Back, up from the bottom = home, up and hold = recents, along the bottom = next app, down from the top = notifications (touch-shell)"
    echo "  power key: short press = screen off/on, 2.5 s hold = power menu (hyprphone-screen)"
    echo "  rescue:    hold both bottom corners for a second (or SUPER+Escape) for the app picker that works without the shell"
fi
if [ "${#FAILED_PKGS[@]}" -gt 0 ]; then
    warn "packages need manual install: ${FAILED_PKGS[*]}"
fi
if [ "$DRY_RUN" != "1" ]; then
    echo "  backups:   $BACKUP_DIR"
    echo "  logs/state: $STATE_FILE"
fi
echo
echo "Next: reboot, or from an existing Hyprland session run: quickshell -c nandoroid"
