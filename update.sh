#!/usr/bin/env bash
# hyprphone updater: pulls TupaMem/hyprphone and re-runs the installer.
# Called by the shell's Settings > About > Updates page (through hyprphone-update, `all` and the channel)
# and usable by hand:
#
#   ~/.local/share/hyprphone/source/update.sh            # update everything
#   ~/.local/share/hyprphone/source/update.sh shell      # only the Quickshell shell
#
#   type     all (default): shell, Hyprland config, keyboard, gestures, rescue picker
#            shell: only the shell files (fast, nothing is rebuilt)
#   channel  canary or main (default): newest commit on main ("Latest" in the shell);
#            stable: newest tag ("Release"; falls back to main while there are no tags)
#
# Packages are never installed here (they belong to the system: on Eidolon that page updates
# them first, with eidolon-update); what is compiled is built anew when its sources changed,
# with compilers that Eidolon lends for it (scripts/hyprphone-tools.sh) or that are there.
# Local changes in the checkout stop the update.
set -uo pipefail

TYPE="${1:-all}"
CHANNEL="${2:-canary}"
REPO_URL="${HYPRPHONE_REPO:-https://github.com/TupaMem/hyprphone}"
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
STATE="$HOME/.local/state/hyprphone/install-state"

say() { printf '==> %s\n' "$*"; }
die() { printf 'xx  %s\n' "$*" >&2; exit 1; }

case "$TYPE" in all|shell) ;; *) die "type must be all or shell, not $TYPE" ;; esac
command -v git >/dev/null 2>&1 || die "git is not installed"
cd "$DIR" || die "cannot enter $DIR"
git rev-parse --git-dir >/dev/null 2>&1 || die "$DIR is not a git checkout"

# Only a checkout of our repository is updated (install.sh keeps its own clone when
# it was run from somewhere else, such as Eidolon's unpacked archive)
cur="$(git remote get-url origin 2>/dev/null || true)"
case "$cur" in
    *TupaMem/hyprphone*|"$REPO_URL"|"$REPO_URL.git") ;;
    *) die "origin of $DIR is ${cur:-unset}, not $REPO_URL; update that checkout yourself" ;;
esac

if [ -n "$(git status --porcelain --untracked-files=no 2>/dev/null)" ]; then
    die "the checkout in $DIR has local changes; commit or stash them, then update again"
fi

say "Fetching $REPO_URL"
git fetch --tags origin main || die "could not fetch $REPO_URL (no network?)"

target="origin/main"
if [ "$CHANNEL" = "stable" ]; then
    tag="$(git describe --tags --abbrev=0 origin/main 2>/dev/null || true)"
    if [ -n "$tag" ]; then target="$tag"; else say "no release tag yet, using main"; fi
fi
old="$(git rev-parse --short HEAD)"
new="$(git rev-parse --short "$target")"
if [ "$old" = "$new" ]; then
    say "Already up to date ($new)"
else
    say "Updating $old -> $new"
    if git symbolic-ref -q HEAD >/dev/null && [ "$target" = "origin/main" ]; then
        git checkout -q main 2>/dev/null || git checkout -q -B main origin/main
        git merge --ff-only origin/main || die "main has diverged from origin/main; reset it by hand"
    else
        git checkout -q --detach "$target" || die "cannot check out $target"
    fi
fi

# Keep the monitor scale the phone was installed with
scale=""
[ -f "$STATE" ] && scale="$(sed -n 's/^SCALE=//p' "$STATE" | head -n1)"
args=(--yes --no-packages --no-autologin --force-arch)
[ -n "$scale" ] && args+=(--scale "$scale")
[ "$TYPE" = shell ] && args+=(--shell-only)

had_roles="$(ls "$HOME/.config/pipewire/pipewire-pulse.conf.d/60-hyprphone-roles.conf" 2>/dev/null)"
say "Installing ($TYPE)"
if [ "$TYPE" = all ] && ! command -v cargo >/dev/null 2>&1 && ! bash "$DIR/install.sh" --touch-built; then
    bash "$DIR/scripts/hyprphone-tools.sh" bash "$DIR/install.sh" "${args[@]}" || die "install.sh failed"
    command -v cargo >/dev/null 2>&1 || rm -rf -- "$DIR/touch/target"   # as big as the compilers
else
    bash "$DIR/install.sh" "${args[@]}" || die "install.sh failed"
fi

if [ "$TYPE" = all ]; then
    systemctl --user daemon-reload >/dev/null 2>&1 || true
    for svc in hyprphone-kbd hyprphone-osk@squeekboard hyprphone-osk@stevia hyprphone-touch; do
        systemctl --user try-restart "$svc.service" >/dev/null 2>&1 || true
    done
    # the sound levels; pipewire-pulse reads which sounds are notifications when it starts
    [ -n "$had_roles" ] || systemctl --user try-restart pipewire-pulse.service >/dev/null 2>&1 || true
    systemctl --user restart --no-block hyprphone-levels.service >/dev/null 2>&1 || true
    # new in Dec 2026: an install from before has it only after this update, so start it here
    systemctl --user is-active -q hyprphone-touch.service && systemctl --user restart hyprphone-screen.service >/dev/null 2>&1 || true
fi

# Restart the shell last and detached: this script usually runs from inside it
if pgrep -x quickshell >/dev/null 2>&1 && [ -n "${WAYLAND_DISPLAY:-}" ]; then
    say "Restarting the shell"
    setsid -f sh -c 'sleep 1; pkill -x quickshell; sleep 0.5; exec quickshell -c nandoroid' >/dev/null 2>&1 < /dev/null
fi
say "Done: hyprphone $(git describe --tags --always 2>/dev/null)"
