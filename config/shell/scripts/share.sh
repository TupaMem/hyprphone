#!/bin/sh
# share.sh: who on this system takes a picture.
#   share.sh targets         one a line: app<TAB>DESKTOP-ID, device<TAB>ID<TAB>NAME, or edit<TAB>PROGRAM
#   share.sh device ID FILE  hand FILE to a KDE Connect device; exit 1 when it did not take it
# Apps are the ones whose .desktop file opens a PNG. What they do with it, view or send, is
# not written there.
set -u
export LC_ALL=C

apps() {
    seen=" "
    IFS=:
    for dir in "${XDG_DATA_HOME:-$HOME/.local/share}" ${XDG_DATA_DIRS:-/usr/local/share:/usr/share}; do
        unset IFS
        [ -d "$dir/applications" ] || continue
        # the ID of a file in a folder has the folder's name in front
        for file in "$dir"/applications/*.desktop "$dir"/applications/*/*.desktop; do
            [ -f "$file" ] || continue
            id="${file#"$dir"/applications/}"
            id="$(printf %s "${id%.desktop}" | tr / -)"
            # the user's own file stands in front of the system's
            case "$seen" in *" $id "*) continue ;; esac
            seen="$seen$id "
            awk -F= '
                /^\[/ { main = $0 ~ /^\[Desktop Entry\]/ }
                !main { next }
                $1 ~ /^MimeType *$/ { split($2, types, ";"); for (i in types) if (types[i] ~ /^ *image\/(png|\*) *$/) takes = 1 }
                $1 ~ /^Exec *$/ && /%[fFuU]/ { file = 1 }
                $1 ~ /^(NoDisplay|Hidden) *$/ && $2 ~ /true/ { hidden = 1 }
                $1 ~ /^Terminal *$/ && $2 ~ /true/ { hidden = 1 }
                END { exit !(takes && file && !hidden) }' "$file" && printf 'app\t%s\n' "$id"
        done
    done
    unset IFS
}

case "${1:-}" in
    targets)
        for editor in swappy satty; do command -v "$editor" >/dev/null 2>&1 && printf 'edit\t%s\n' "$editor"; done
        apps
        # paired and in reach; the daemon that is not running yet is started by this
        command -v kdeconnect-cli >/dev/null 2>&1 && timeout 5 kdeconnect-cli --list-available --id-name-only 2>/dev/null |
            while read -r id name; do [ -n "$id" ] && printf 'device\t%s\t%s\n' "$id" "$name"; done
        exit 0
        ;;
    device) exec kdeconnect-cli --device "$2" --share "$3" ;;
    *) echo "usage: share.sh targets | device ID FILE" >&2; exit 2 ;;
esac
