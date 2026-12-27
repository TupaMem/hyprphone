#!/bin/sh
# night-light.sh FROM TO STEPS [GAMMA]: the colours of the screen from FROM to TO kelvin in
# STEPS steps, a twentieth of a second each. 6500 is no change at all; there hyprsunset goes
# away again, unless it dims the picture (GAMMA below 100). Prints where it is, so that the
# next run can go on from there when this one is stopped half way.
set -u
from=$1 to=$2 steps=$3 gamma=${4:-100}

ask() { hyprctl hyprsunset "$@" >/dev/null 2>&1; }

if ! ask temperature; then
    [ "$to" -ge 6500 ] && { echo 6500; exit 0; }
    pkill -x hyprsunset 2>/dev/null
    setsid hyprsunset --temperature "$from" --gamma "$gamma" >/dev/null 2>&1 &
    tries=0
    until ask temperature; do
        tries=$((tries + 1))
        [ "$tries" -lt 40 ] || { echo "hyprsunset does not answer" >&2; exit 1; }
        sleep 0.05
    done
fi

step=1
while [ "$step" -lt "$steps" ]; do
    at=$((from + (to - from) * step / steps))
    ask temperature "$at"
    echo "$at"
    step=$((step + 1))
    sleep 0.05
done

if [ "$to" -ge 6500 ]; then
    ask identity
    [ "$gamma" -lt 100 ] || pkill -x hyprsunset 2>/dev/null
else
    ask temperature "$to" || exit 1
fi
echo "$to"
