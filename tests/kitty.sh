#!/bin/sh
# scripts/terminal/kitty.sh in a throwaway HOME: kitty.conf gets its include once, keeps the
# rest and its link, and gets back to what it was.
set -eu
DIR="$(cd "$(dirname "$0")/.." && pwd)/config/shell/scripts/terminal"
HOME="$(mktemp -d)"; export HOME
trap 'rm -rf "$HOME"' EXIT
unset KITTY_CONFIG_DIRECTORY
mkdir -p "$HOME/bin" "$HOME/dots" "$HOME/.config/kitty"
printf '#!/bin/sh\n' > "$HOME/bin/kitty"; chmod 755 "$HOME/bin/kitty"
PATH="$HOME/bin:$PATH"
CONF="$HOME/.config/kitty/kitty.conf"
kit() { sh "$DIR/kitty.sh" "$@"; }

printf 'font_size 14\n\n# mine, no newline at the end' > "$HOME/dots/kitty.conf"
cp "$HOME/dots/kitty.conf" "$HOME/before"
ln -s "$HOME/dots/kitty.conf" "$CONF"
kit first
[ "$(kit status)" = on ] && [ -L "$CONF" ]
[ "$(head -n 1 "$CONF")" = '# >>> hyprphone >>>' ]
kit on
[ "$(grep -c '^include ' "$CONF")" = 1 ]
kit off
cmp "$HOME/before" "$CONF"
# taken out by hand, it stays out
kit first
[ "$(kit status)" = off ]
# no kitty.conf yet
rm "$CONF"; kit on; kit off; [ ! -s "$CONF" ]
python3 - "$DIR" <<'P'
import ast, sys
for name in "kitty_touch.py", "kitty_allow.py":
    ast.parse(open(f"{sys.argv[1]}/{name}").read(), name)
P
echo "ok:   kitty.sh"
