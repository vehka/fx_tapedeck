# fx_tapedeck

The stages of [tapedeck](https://github.com/schollz/tapedeck) as effects for
the [fx](../fx) v2 rack, so any norns script can go through them: preamp and
filters, tape saturation and distortion, wow and flutter, tape wear,
tapedeck's output stage and its reverb.

Needs the fx mod, v2. The tape, wear and reverb effects need PortedPlugins
UGens. The mod offers to install them when they are missing.

## Install

1. Install fx v2 and this mod in `dust/code/fx_tapedeck`, enable both under
   SYSTEM > MODS and restart.
2. Start any script. If PortedPlugins is missing, an install screen opens:
   K3 installs it (about 0.5 MB, the armv7l build tapedeck used), then K3
   restarts. K2 dismisses it until the next restart. It is installed with
   [norns-deps](../norns-deps): files that are already there (another
   PortedPlugins) are skipped, and the install is recorded so it can be
   removed again (`lib/uninstall.lua`, run by modhousekeeper).
3. Load the rack: PARAMS > fx presets > rack scenes > `tapedeck`, or from
   the rack page (SYSTEM > MODS > fx).

Without PortedPlugins only `td input`, `td wow` and `td out` are offered.
On a 64-bit userland there is no download: build PortedPlugins for the
machine instead.

## Effects

| effect | what | CPU on a Pi 3B+* |
|---|---|---|
| td input | preamp gain, hpf/lpf, tascam-esque EQ, compressor, sinoid / mu-law / expand shapers | ~6 % |
| td tape | AnalogTape, then AnalogVintageDistortion, neither oversampled | ~17 % |
| td tape hq | the same at tapedeck's oversampling (2 and 1) | ~42 % |
| td wow | wow and flutter, a few ms of latency | ~2 % |
| td wear | AnalogChew → AnalogLoss → AnalogDegrade, each with its own wet | ~12 % |
| td out | bass to mono below a frequency, tanh limiter, output gain | ~1 % |
| td verb | Fverb with a wandering decay; wet only, for a send | ~2 % |

\* share of scsynth on a Pi 3B+ shield running aurotate, measured with the
unit alone and in the scene. A bypassed effect is paused and costs nothing.

The "wet" of each tapedeck stage is the fx dry/wet. Where a stage combined
several processes (wear, input), each keeps a wet of its own.

## Scenes

The mod copies these into `dust/data/fx/scenes/`. A scene saved over one of
them under the same name is yours and is not replaced.

- **tapedeck**: inserts `td input` (tascam on, preamp -6 dB) → `td tape` →
  `td wow` → `td out` (bass left stereo), and `td verb` (room) on send a at
  0.15, tapped and returned post insert. About 58 % JACK CPU with aurotate
  playing on a Pi 3B+ shield (before `td out`, ~1 % more), with no xruns in
  a three-minute test. Lighter scripts have more room.
- **tapedeck worn**: `td wear` instead of `td out` as the fourth insert. It
  runs with aurotate on a Pi 3B+ once the system reverb is off. With no
  `td out` there is no limiter, so keep the preamp down.

The engine level in the norns mixer comes after the rack: it sets the
listening level but can't take drive out of the tape. For less saturation
or clipping, turn down `td input` > preamp (the scenes start it at -6 dB),
then `td tape` drive. `td out` holds its output at full scale while its
gain is 0 dB or lower.
- **tapedeck live**: tapedeck with the audio inputs brought into the rack
  (fx input level 1). Turn the monitor level down so you only hear the
  processed input, as tapedeck itself did.

Each effect has factory presets (fx presets > effect presets): tascam,
squash, warm, fold / clean, hot, crushed / subtle, warped, seasick / fresh,
worn, ruined / room, hall, cavern. They are starting points, written from
the parameter ranges and not yet tuned by ear.

## Differences from tapedeck

- No preamp stage reading the inputs: the rack processes the main bus, so
  any script's engine. Bring the inputs in with fx input (or the "live"
  scene).
- **wow / flutter** in tapedeck wrote to a 180 s buffer and read it 200 ms
  later at a modulated rate. Here it is a delay line modulated by the same
  wow and flutter, with the base delay just above the largest excursion:
  about 4 ms at the defaults, more as wow gets deep and slow (up to about a
  second at wow 100 % and 1 rpm). This is what makes it usable in the rack.
  A send tapped before the inserts and returned after them would otherwise
  come back ahead of the delayed dry signal; with a few ms that hardly
  matters, and the scenes tap after the inserts anyway.
- **tape distortion**: tapedeck divided its wet by 5. Here `dist wet` is the
  plain wet, so tapedeck's 100 % is 20 %.
- The shaper tables are formulas, and the same curves.
- Oversampling is fixed: tapedeck chose it from BogoMIPS, which on every
  Raspberry Pi gave 2 (tape) and 1 (distortion). That is `td tape hq`.
- Filters are in Hz rather than MIDI notes, and the compressor and the
  tascam EQ are switches inside `td input` rather than stages.

## Files

```
lib/FxTapedeck.sc        the effects (SuperCollider)
lib/units.lua            their params for fx
lib/mod.lua              registration, scenes, PortedPlugins install
lib/deps.lua, lib/deps/  norns-deps (see lib/deps/VERSION)
lib/uninstall.lua        for modhousekeeper
presets/, scenes/        written by scripts/make_presets.lua
```

`FxTapedeck.sc` names no fx or PortedPlugins class directly, since a class
that is not installed would stop sclang compiling, and with it all audio.
Each effect is registered only when its classes exist.

## Tests

```
lua5.3 test/run.lua [norns/lua] [fx]   # Lua: registration, params, scenes, presets
test/run_sc.sh [fx]                    # SC: every unit in a real FxRack, needs JACK
lua5.3 scripts/make_presets.lua        # regenerate scenes and presets
```

`TD_EXTRA_SC=<dir> test/run_sc.sh` adds a class directory, for when the
PortedPlugins plugins are installed but some of their classes are not.

## Credits

tapedeck by Zack Scholl (MIT). The UGens are Mads Kjeldgaard's
[portedplugins](https://github.com/madskjeldgaard/portedplugins), ported
from Jatin Chowdhury's ChowDSP and
[AnalogTapeModel](https://github.com/jatinchowdhury18/AnalogTapeModel); the
reverb is jpcima's [fverb](https://github.com/jpcima/fverb) after Jon
Dattorro. Wow and flutter after Stefaan Himpe.
