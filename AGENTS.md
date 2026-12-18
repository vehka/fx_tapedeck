# Working on fx_tapedeck

Handoff notes. Keep "Where things stand" and "Next" current; user-facing
behaviour belongs in README.md.

## Where things stand (2026-11-21)

First version. Lua test passes (25 checks). The SC test needs PortedPlugins
classes on the host. On a Pi 3B+ shield (10.0.0.138, update 260616, armv7l,
fx v2 a few commits behind fx main) with aurotate:

- sclang compiles with PortedPlugins partly missing; the units that need it
  are skipped and pruned on the Lua side.
- The norns-deps install screen opened over aurotate, installed only the
  missing PortedPlugins files (Chew, Loss, Degrade, Fverb, XPlayBuf) into
  `Extensions/PortedPlugins-tapedeck`, and all units registered after the
  restart. K3 "restart" on its final screen did not restart the first time
  (see Next); the user restarted by hand.
- The `tapedeck` scene puts the units in order, node tree checked.
- xruns fixed for the `tapedeck` scene by running `tdtape` without
  oversampling. JACK CPU with aurotate playing, 30 s windows: oversampling 1
  averaged 66 % with 7-10 xruns per window; oversampling 0 averaged 58 % with
  0 xruns in six windows. Removing tdinput's shapers saved 2 points and did
  not stop the xruns. Moving scsynth's audio thread off core 0 did not either.
- The shield sits at the 60 °C soft limit under this load, so the ARM runs at
  1.2 GHz rather than 1.4. All figures above are at 1.2 GHz.
- User listened: works, worn included, once the system reverb is off. The
  rack output clipped at times; the scenes now start `td input` preamp at
  -6 dB and end tapedeck and live with `td out` (mono_freq 20). Not yet
  deployed or heard on the shield, which was offline on 2026-11-28.
- Presets are still untuned.

## Next

- Listen. Check that `tdtape` without oversampling doesn't alias audibly,
  then tune the factory presets and scene values by ear.
- Shield cooling: better cooling would restore 1.4 GHz and add headroom.
- norns-deps: the K3 restart on the done screen did nothing once; check
  whether `jack_files_missing()` sent it to the reboot state.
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
- Restarting norns-main and norns-sclang with JACK left running can hang
  jackd (`timeout 5 jack_lsp` returns 124). Restart norns-jack with them.
- SSH traffic to the shield adds xruns under load (it is on wifi). Run
  measurements unattended on the device and fetch the results afterwards.
- Never `dofile('/dev/stdin')` over the REPL: it blocks matron's main thread
  until the services are restarted.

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
