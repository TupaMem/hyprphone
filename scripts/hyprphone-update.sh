#!/usr/bin/env bash
# hyprphone-update: fetches the updater's checkout if it is missing, then runs its
# update.sh (arguments as there). install.sh always installs this file, so a phone set
# up without git or without a network (Eidolon installs from an unpacked archive) can
# still update later.
set -uo pipefail

REPO_URL="${HYPRPHONE_REPO:-https://github.com/TupaMem/hyprphone}"
SRC="$HOME/.local/share/hyprphone/source"
STATE_JSON="$HOME/.config/nandoroid/install_state.json"

say() { printf '==> %s\n' "$*"; }
die() { printf 'xx  %s\n' "$*" >&2; exit 1; }

# The checkout the installer ran from, if it is still there
dir="$(sed -n 's/^ *"install_dir": *"\(.*\)",*$/\1/p' "$STATE_JSON" 2>/dev/null | head -n 1)"
[ -n "$dir" ] && [ -f "$dir/update.sh" ] || dir="$SRC"

if [ ! -f "$dir/update.sh" ]; then
    command -v git >/dev/null 2>&1 || die "git is not installed: sudo pacman -S git"
    # Cloned beside its place and moved when whole: a broken download never blocks the next try
    mkdir -p "$(dirname "$SRC")" || die "cannot make $(dirname "$SRC")"
    tmp="$(mktemp -d "$SRC.XXXXXX")" || die "cannot write to $(dirname "$SRC")"
    trap 'rm -rf -- "$tmp"' EXIT
    say "No checkout yet, cloning $REPO_URL"
    done=0
    for wait in 2 5 0; do
        if git clone -q --filter=blob:none "$REPO_URL" "$tmp/source"; then done=1; break; fi
        rm -rf -- "$tmp/source"
        sleep "$wait"
    done
    [ "$done" = 1 ] || die "could not clone $REPO_URL (see git's message above)"
    if [ -e "$SRC" ]; then mv -- "$SRC" "$SRC.broken-$(date +%s)" || die "cannot move the old $SRC away"; fi
    mv -- "$tmp/source" "$SRC" || die "cannot move the clone to $SRC"
    rm -rf -- "$tmp"
    trap - EXIT
    # the first run is a whole one: it also tells the shell's update page where the checkout is
    [ "${1:-}" = --clone-only ] || set -- all "${2:-canary}"
fi
[ "${1:-}" != --clone-only ] || exit 0
exec bash "$dir/update.sh" "$@"
