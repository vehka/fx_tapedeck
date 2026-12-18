# Working on fx_tapedeck

Handoff notes. Keep "Where things stand" and "Next" current; user-facing
behaviour belongs in README.md.

## Where things stand (2026-11-21)

First version. Lua test (25 checks) and SC test pass locally. On a Pi 4
shield (10.0.0.138, norns 3.0.2-autotest, armv7l, fx v2 a few commits behind
fx main) with aurotate:

- sclang compiles with PortedPlugins partly missing; the units that need it
  are skipped and pruned on the Lua side.
- The norns-deps install screen opened over aurotate, installed only the
  missing PortedPlugins files (Chew, Loss, Degrade, Fverb, XPlayBuf) into
  `Extensions/PortedPlugins-tapedeck`, and all units registered after the
  restart. K3 "restart" on its final screen did not restart the first time
  (see Next); the user restarted by hand.
- The `tapedeck` scene puts the units in order, node tree checked.
- CPU (scsynth avg, tone into the engine group): empty rack 22 %, tapedeck
  scene 62 % with ~5 xruns/min, worn scene 74 % with ~19 xruns/min. Per unit
  in README. Not listened to: presets are untuned.

## Next

- Listen. Tune the factory presets and scene values by ear.
- xruns at 62 %: find out whether they come from AnalogTape's own spikes
  (peak vs avg) or the total. Options: tape oversampling 0 (+11 % instead of
  +19 %), dropping tdinput's EQ when tascam is off (it always runs).
- norns-deps: the K3 restart on the done screen did nothing once; check
  whether `jack_files_missing()` sent it to the reboot state.
- norns-deps: `check_ugens` with a bare name looks for `<name>.so`; most
  cmake-built plugins are `<name>_scsynth.so`. Worth matching both there.
- aurotate: `lib/annot.lua:68` errors in cleanup when init was cut short
  (`Tape` nil); seen when a script load raced sclang's start.
- 64-bit userland: no PortedPlugins download (armv7l only).

## Things that will bite you

- Never name an fx or PortedPlugins class literally in a `.sc` file: a
  missing class stops sclang compiling (no audio at all). Look them up with
  `asClass`, as `FxTapedeck.sc` does.
- Control names in `FxTapedeck.sc` are param ids in `lib/units.lua`;
  defaults must match. `tdtape` and `tdtapehq` share one param list.
- Scenes and presets are generated: edit `scripts/make_presets.lua`, not the
  files.
- Scene files start with `-- fx scene: fx_tapedeck`; the mod replaces a
  scene in `dust/data/fx/scenes/` only while that line is there.
- Load a script on the device only after sclang is up (`startup_status.ok`
  in `journalctl -u norns-main`); loading earlier gets the script cleared.
- `test/run.lua` uses fx's own harness stubs, copied; it needs fx at `../fx`
  or as the second argument.

## On the device

```
rsync -a --delete --exclude .git ./ we@<ip>:dust/code/fx_tapedeck/
../fx/test/repl.py --host <ip> '_norns.reset()'
../fx/test/repl.py --host <ip> --wait 15 'norns.script.load("code/aurotate/aurotate.lua")'
../fx/test/repl.py --host <ip> 'print(require("fx/lib/presets").load_scene("tapedeck"))'
```

`repl.py` needs `websocket-client` in a venv. Leave the rack empty and the
send levels at 0 when done. A backup of the shield's mod list from before
this mod is at `~/system.mods.bak-fx_tapedeck` on the device.
