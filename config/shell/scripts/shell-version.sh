#!/usr/bin/env bash
# The shell's own version and what its repository has newer, as JSON for services/VersionService.qml.
#   shell-version.sh          from what is on the phone
#   shell-version.sh fetch    asks the repository first ("reached" says whether it answered)
# The checkout and the channel are what install.sh wrote into install_state.json.
set -uo pipefail
state="$HOME/.config/nandoroid/install_state.json"
dir="$(jq -r '.install_dir // ""' "$state" 2>/dev/null)"
channel="$(jq -r '.channel // "canary"' "$state" 2>/dev/null)"
[ -n "$dir" ] && git -C "$dir" rev-parse HEAD >/dev/null 2>&1 || { jq -n --arg c "${channel:-canary}" '{dir: "", channel: $c}'; exit 0; }
cd "$dir" || exit 1
reached=true
[ "${1:-}" != fetch ] || timeout 60 git fetch -q --tags origin main 2>/dev/null || reached=false
# as update.sh: Release is the newest tag of main, and main while there is none
target=origin/main
[ "$channel" != stable ] || target="$(git describe --tags --abbrev=0 origin/main 2>/dev/null || echo origin/main)"
count() { git rev-list --count "$1" 2>/dev/null || echo 0; }
log() { git log "$@" --pretty=format:'%h%x1f%cs%x1f%s' 2>/dev/null; }
behind="$(count "HEAD..$target")"
if [ "$behind" -gt 0 ]; then changes="$(log -n 40 "HEAD..$target")"; else changes="$(log -n 10 HEAD)"; fi
jq -n --arg dir "$dir" --arg channel "$channel" --arg version "$(git describe --tags --always)" --arg date "$(git log -1 --format=%cs)" \
    --argjson behind "$behind" --argjson ahead "$(count "$target..HEAD")" --argjson reached "$reached" --arg changes "$changes" \
    '{dir: $dir, channel: $channel, version: $version, date: $date, behind: $behind, ahead: $ahead, reached: $reached,
      changes: [$changes | split("\n")[] | select(. != "") | split("\u001f") | {sha: .[0], date: .[1], subject: (.[2:] | join("\u001f"))}]}'
