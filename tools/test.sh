#!/bin/sh
# Build, then play scripted runs in the headless emulator. Screenshots go to build/test/.
set -e
cd "$(dirname "$0")"
python3 build.py "$@"
mkdir -p ../build/states ../build/test
[ -f ../build/states/before_rauru.json ] || node run.mjs ../rom/z2.nes tests/make_states.txt ../build/test >/dev/null
for t in newgame_exit rauru_walk hop rauru_talk rauru_door scroll_talk wise_man hud hud_xp menu enemy battles drop palace palace4 great east towns daughter; do
  echo "== $t"
  node run.mjs ../build/z2td.nes tests/$t.txt ../build/test/$t | grep -v '^f[0-9]' || true
done
