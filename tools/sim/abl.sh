#!/bin/bash
# Balance simulation: an auto-player for one class or path, fights played out headless.
# usage: abl.sh <tag> <goalLevel> <mode> <ClassOrPath> [partner] [partnerPath]      results in .build/res_<tag>.txt
#   modes:   full | nogear | noskill | nopet | nogold | notalent | lazy (lazy = upgrades nothing; only levels grow)
#            | casual (30 min online a day, the rest paid as away fights + away loot; H = calendar hours)
#   partner: solo (default) | companion (the starter ghost a lone player gets) | <Class> (a second auto-played hero, always "full")
#   env:     SEEDS=n runs n seeds per path (default 1; single runs are noisy, use 3+ to compare builds)
#            SEEDOFF=n starts at seed n+1 (run more seeds of one path as parallel jobs: SEEDOFF=0, 2, 4 with SEEDS=2)
#            ONLINEH=h mode casual: hours online a day (default 0.5; 24 = never leaves, e.g. an anti-AFK tool)
#            DAYS=n mode casual: stop after n calendar days (a season is 28)
#            TIDEWEEK=h mode "tides": game hours of fighting per tide week (default 35, ~4-5 weeks to L100)
#            TIDEATTUNE=best|none|any mode "tides": how the bot attunes skills (best = the safe counter to each zone)
#            BOT=smart (default: tries each upgrade on a copy, buys the best per gold, saves up) | simple (the old fixed split)
#            SHARE="40,80,120" prints SHARE lines: each part of the build (gear, runes, skills, pets...) taken off a copy at those levels
#            NOSYNC=1 skips copying src (sync once yourself first when starting many jobs at the same time)
#            PATCH="File.luau:sed-expr" edits this run's copy only, e.g. PATCH='Activities.luau:s/GoldPerFloor = 40/GoldPerFloor = 18/'
#            (several: separate with ";;")
# Run several at once; each takes ~3-5 minutes per seed for goal 40 (a partner roughly doubles it).
H="$(cd "$(dirname "$0")" && pwd)"; LUAU="${LUAU:-luau}"
tag=$1; goal=$2; mode=$3; c=$4; partner=${5:-solo}; partnerPath=$6; seeds=${SEEDS:-1}
# Python for sync.py: $PYTHON, else the first that really runs (on Windows python3/python can be Store stubs)
if [ -z "$PYTHON" ]; then
  for cand in python3 python "py -3"; do
    if $cand -c "" >/dev/null 2>&1; then PYTHON="$cand"; break; fi
  done
fi
PYTHON="${PYTHON:-python3}"
[ "$NOSYNC" = "1" ] || $PYTHON "$H/sync.py" >/dev/null
rm -rf "$H/.build/hl_$tag"; cp -r "$H/.build/hl6" "$H/.build/hl_$tag"; cp "$H/runners/balance90.luau" "$H/.build/hl_$tag/"
if [ -n "$PATCH" ]; then
  IFS=';;' read -ra parts <<< "$PATCH"
  for part in "${parts[@]}"; do
    [ -z "$part" ] && continue
    f="${part%%:*}"; e="${part#*:}"
    grep -q . "$H/.build/hl_$tag/$f" || { echo "PATCH: no file $f"; exit 1; }
    sed -i "$e" "$H/.build/hl_$tag/$f"
  done
fi
pp="nil"; [ -n "$partnerPath" ] && pp="\"$partnerPath\""
sh="nil"; [ -n "$SHARE" ] && sh="{$SHARE}"
cd "$H/.build/hl_$tag"; echo "return { $goal, $seeds, \"$c\", \"$mode\", \"$partner\", $pp, SeedOffset = ${SEEDOFF:-0}, TideWeekHours = ${TIDEWEEK:-35}, TideAttune = \"${TIDEATTUNE:-best}\", OnlineHours = ${ONLINEH:-0.5}, Days = ${DAYS:-nil}, Bot = \"${BOT:-smart}\", Share = $sh }" > cfg.luau
$LUAU balance90.luau > "$H/.build/res_$tag.txt" 2>&1
echo FINISHED >> "$H/.build/res_$tag.txt"
