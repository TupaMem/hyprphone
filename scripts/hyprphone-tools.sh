#!/usr/bin/env bash
# hyprphone-tools COMMAND...: runs COMMAND with the compilers there (cargo, g++, pkg-config).
# Eidolon's root is in RAM and does not keep them (0.9 GB): eidolon-update brings them for
# this one build and removes them after it. Elsewhere COMMAND just runs.
set -uo pipefail
have() { command -v cargo && command -v g++ && command -v pkg-config; } >/dev/null 2>&1
if have || ! command -v eidolon-update >/dev/null 2>&1; then exec "$@"; fi

# One build at a time: the end of one takes the compilers from the other.
exec 9>"${XDG_RUNTIME_DIR:-/tmp}/hyprphone-tools.lock"
flock 9
echo "==> Installing the compilers for this build"
if ! eidolon-update tools 9>&-; then
    echo "xx  could not install the compilers: update the system first (eidolon-update install)" >&2
    eidolon-update tools-off 9>&-
    exit 1
fi
# cargo's downloads go with them
CARGO_HOME="$(mktemp -d /var/tmp/hyprphone-cargo.XXXXXX)" || exit 1
export CARGO_HOME
trap 'rm -rf -- "$CARGO_HOME"; eidolon-update tools-off 9>&-' EXIT
"$@" 9>&-
