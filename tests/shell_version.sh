#!/bin/sh
# tests/shell_version.sh: what config/shell/scripts/shell-version.sh says of a checkout.
script="$(cd "$(dirname "$0")/.." && pwd)/config/shell/scripts/shell-version.sh"
T="$(mktemp -d)"; trap 'rm -rf "$T"' EXIT
export HOME="$T/home" GIT_CONFIG_GLOBAL="$T/gitconfig" GIT_CONFIG_NOSYSTEM=1
mkdir -p "$HOME/.config/nandoroid"
git config --global user.name t; git config --global user.email t@localhost; git config --global init.defaultBranch main; git config --global commit.gpgsign false
state() { printf '{"install_dir": "%s", "channel": "%s"}\n' "$1" "$2" > "$HOME/.config/nandoroid/install_state.json"; }
bad=0
is() { got="$(bash "$script" $3 | jq -c "$1")"; [ "$got" = "$2" ] || { echo "FAIL: shell-version $1: $got, not $2"; bad=1; }; }
is '[.dir, .channel]' '["","canary"]'
git init -q "$T/origin"; git -C "$T/origin" commit -q --allow-empty -m one; git -C "$T/origin" tag v1
git clone -q "$T/origin" "$T/here"; state "$T/here" canary
git -C "$T/origin" commit -q --allow-empty -m 'two "quoted" \ words'; git -C "$T/origin" commit -q --allow-empty -m three
is '[.behind, .version, .reached]' '[0,"v1",true]'
is '[.behind, (.changes | map(.subject))]' '[2,["three","two \"quoted\" \\ words"]]' fetch
state "$T/here" stable
is '[.behind, .channel, .changes[0].subject]' '[0,"stable","one"]'
git -C "$T/here" commit -q --allow-empty -m mine; mv "$T/origin" "$T/away"
is '[.behind, .ahead, .reached]' '[0,1,false]' fetch
[ "$bad" = 0 ] && echo "ok:   the shell's version"
exit $bad
