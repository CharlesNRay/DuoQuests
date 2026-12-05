# Headless tests and balance simulation

Roblox code is plain Luau, so the pure `src/shared` modules and the test suites run outside Studio with the standalone
`luau` binary (https://github.com/luau-lang/luau/releases). `sync.py` copies `src` into `.build/hl6` and rewrites the
Roblox `require(script.Parent...)` calls into file requires.

- `./runall.sh`  all test suites (every suite must end "0 failed"). `LUAU=/path/to/luau ./runall.sh` if luau is not on PATH.
- `./abl.sh tag goal mode Class|Path [partner] [partnerPath]`  balance simulation (see the header of the script).
  The auto-player wears full combos (a finisher with its builders) since 2026-11-19, otherwise the highest-level skills.
  partner = `solo` (default, nobody), `companion` (the starter ghost a lone player really gets) or a class name (a second
  auto-played hero). The game is played in pairs, so judge balance with `companion` or a class partner, not `solo`.
  `SEEDS=3` for three runs per path: single runs vary a lot (the same Berserker build reached stage 60 and 89).
  Read `RESULT` and `BOSS` lines:
  `BOSS 20:90m/139m/60x/7s` = reached stage 19 at 90 min, beat boss 20 at 139 min after 60 losses.
- `runners/extra.luau` registers newer test suites; add new ones there AND keep Studio's runner list in mind.
- Test files use `warn or print`; `warn` is nil in this harness, so debug with `print`.
- `.build/` is generated; do not commit it.

- `runners/fuzz.luau` (2026-12-05): calls the shared logic behind the server handlers in random order with valid and junk
  arguments on a played profile; reports errors, NaN/negative currencies and unsavable data. Run after `py -3 sync.py`:
  `cp runners/fuzz.luau .build/hl6/ && cd .build/hl6 && luau fuzz.luau -a 20000 1` (steps, seed). Must say 0 errors, 0 problems.

- `petview/check.py [pets|enemies|all]` (2026-12-05): builds every pet and monster model headless (townview shim) and
  lists parts that do not touch the body (floating eyes, tails, legs), then draws each from 4 sides into
  `petview/out/` (`PICS=all` for every model, `ONLY=Wolf,Drake` for some). Must say "0 with loose parts". A Ball part is
  always a sphere of its smallest size: use `oval()` (Models / Creatures) for long or flat bodies. Parts meant to float
  (halos, orbiting flames) carry the attribute `Loose = true`.
