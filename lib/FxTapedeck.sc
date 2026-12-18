// fx_tapedeck: the stages of tapedeck (github.com/schollz/tapedeck) as
// effects for the fx v2 rack.
//
//   tdinput  preamp gain, filters / tascam EQ, compressor, waveshapers
//   tdtape   AnalogTape, then AnalogVintageDistortion (tdtapehq: oversampled
//            as in tapedeck, much heavier)
//   tdwow    wow and flutter
//   tdwear   AnalogChew -> AnalogLoss -> AnalogDegrade
//   tdout    bass to mono, tanh limiter, output gain
//   tdverb   Fverb, for a send
//
// Nothing here names an fx or PortedPlugins class directly: a class that is
// not installed would stop sclang compiling, and with it all audio. Each
// unit is registered only when the classes it needs exist.
//
// The param descriptions (names, ranges, formatters) are in lib/mod.lua;
// keep the control names and defaults here in step with them.
FxTapedeck {
	classvar <registered;

	*initClass {
		var fxUnit = \FxUnit.asClass;
		registered = List.new;
		if(fxUnit.isNil) {
			"fx_tapedeck: the fx mod (v2) is not installed; no effects registered".warn;
			^this;
		};
		Class.initClassTree(fxUnit);
		this.registerAll(fxUnit);
	}

	// the classes, or nil when one is missing
	*need { |names|
		var classes = names.collect(_.asClass);
		if(classes.includes(nil)) {
			("fx_tapedeck: missing " ++ names.select { |n| n.asClass.isNil }.join(", ")
				++ " (PortedPlugins); some effects are left out").warn;
			^nil;
		};
		^classes;
	}

	*add { |fxUnit, name, func, opts|
		fxUnit.register(name, func, opts);
		registered.add(name);
	}

	*registerAll { |fxUnit|
		var tape, wear, verb;

		// tapedeck's preamp, filters, compression and color stages
		this.add(fxUnit, \tdinput, { |in, gain = 0,
			hpf = 20, hpf_rq = 0.71, lpf = 20000, lpf_rq = 0.71, tascam = 0,
			comp = 0, comp_drive = 0, thresh = -6, slope_below = 0, slope_above = -12,
			attack = 0.002, release = 0.01,
			sinoid = 0, sinoid_drive = 1, compress = 0, compress_drive = 1,
			expand = 0, expand_drive = 1|
			var mu = 510;   // tapedeck's 255 * 2
			var snd = in * gain.dbamp;
			var eq, squash, x;

			snd = RHPF.ar(snd, hpf.clip(10, 20000), hpf_rq.clip(0.01, 1));
			snd = RLPF.ar(snd, lpf.clip(10, 20000), lpf_rq.clip(0.01, 1));

			// http://www.endino.com/graphs/MS-16TASCAM.GIF. tapedeck computes a
			// 30 Hz high-pass here and then discards it; so does this.
			eq = BPeakEQ.ar(snd, 60, 3, 4);
			eq = BPeakEQ.ar(eq, 150, 1.5, 4);
			eq = BPeakEQ.ar(eq, 210, db: 3);
			eq = BPeakEQ.ar(eq, 250, db: -1.5);
			eq = BPeakEQ.ar(eq, 300, db: 3);
			eq = BPeakEQ.ar(eq, 400, db: -3);
			eq = BPeakEQ.ar(eq, 7000, db: 1);
			eq = BLowPass.ar(eq, 10000);
			snd = SelectX.ar(tascam.clip(0, 1), [snd, eq]);

			squash = snd * comp_drive.dbamp;
			squash = Compander.ar(squash, squash,
				thresh: thresh.dbamp,
				slopeBelow: slope_below.dbamp,
				slopeAbove: slope_above.dbamp,
				clampTime: attack,
				relaxTime: release);
			snd = SelectX.ar(comp.clip(0, 1), [snd, squash]);

			// tapedeck's Shaper tables as formulas. Shaper clips its input to
			// the table, hence the clip.
			x = (snd * sinoid_drive).clip(-1, 1);
			snd = SelectX.ar(sinoid.clip(0, 1), [snd, 0.5 * sin(2pi * x)]);
			x = (snd * compress_drive).clip(-1, 1);
			snd = SelectX.ar(compress.clip(0, 1),
				[snd, x.sign * log(1 + (mu * x.abs)) / log(1 + mu)]);
			x = (snd * expand_drive).clip(-1, 1);
			snd = SelectX.ar(expand.clip(0, 1),
				[snd, x.sign / mu * (((1 + mu) ** x.abs) - 1)]);
			snd;
		}, (title: "td input", tail: 0.05));

		// Tape saturation with the tape distortion behind it. In tapedeck the
		// distortion's wet was divided by 5; here dist is the plain wet, so
		// tapedeck's 100 % is 0.2.
		//
		// Oversampling is fixed when the synth starts, so it is two units.
		// tapedeck ran AnalogTape at 2 and the distortion at 1 on every
		// Raspberry Pi; on a Pi 4 that alone is about 40 % of scsynth, which
		// a script's engine also needs. tdtape uses 1 and 0 (about 25 %);
		// tdtapehq keeps tapedeck's settings.
		tape = this.need([\AnalogTape, \AnalogVintageDistortion]);
		if(tape.notNil) {
			[[\tdtape, "td tape", 1, 0], [\tdtapehq, "td tape hq", 2, 1]].do { |v|
				var tapeOs = v[2], distOs = v[3];
				this.add(fxUnit, v[0], { |in, bias = 0.9, saturation = 0.8, drive = 0.9,
					dist = 0, dist_drive = 0.05, dist_bias = 0.2, dist_low = 0.1, dist_high = 0.1,
					dist_shelf = 600|
					var snd = tape[0].ar(in, bias, saturation, drive, tapeOs, 0);
					SelectX.ar(dist.clip(0, 1), [snd,
						tape[1].ar(snd, dist_drive, dist_bias, dist_low, dist_high, dist_shelf, distOs)]);
				}, (title: v[1], tail: 0.1));
			};
		};

		// Wow and flutter. tapedeck wrote to a 180 s buffer and read it back
		// 0.2 s later at rate 1 + wow + flutter. A read rate of 1 + a sin(wt)
		// is a delay of a/w cos(wt) around a fixed base, so this is a delay line
		// modulated by that, with the base just above the largest excursion:
		// a few milliseconds of latency at the defaults instead of 200.
		this.add(fxUnit, \tdwow, { |in, wow = 0.05, rpm = 33, flutter = 0.03,
			flutter_freq = 6, flutter_var = 2|
			var maxDelay = 1.2;
			var wowAmp = wow.clip(0, 1) * 0.1;          // rate deviation, as tapedeck
			var flutterAmp = flutter.clip(0, 1) * 0.02;
			var wowHz = (rpm / 60).max(0.01);
			var flutterHz = (flutter_freq + LFNoise2.kr(flutter_var)).max(0.1);
			var wowDepth = wowAmp / (2pi * wowHz);
			var flutterDepth = flutterAmp / (2pi * flutterHz);
			// the base delay, from the slowest the flutter can get
			var base = (wowDepth + (flutterAmp / (2pi * (flutter_freq - 1).max(0.1))) + 0.001);
			var delay = Lag.kr(base.min(maxDelay * 0.5), 0.5)
				+ (wowDepth * SinOsc.ar(wowHz, 0.5pi))
				+ (flutterDepth * SinOsc.ar(flutterHz, 0.5pi));
			DelayC.ar(in, maxDelay, delay.clip(0, maxDelay));
		}, (title: "td wow", tail: 1.2));

		wear = this.need([\AnalogChew, \AnalogLoss, \AnalogDegrade]);
		if(wear.notNil) {
			this.add(fxUnit, \tdwear, { |in,
				chew = 1, chew_depth = 0.15, chew_freq = 0.5, chew_var = 0.5,
				loss = 1, loss_gap = 0.5, loss_thick = 0.5, loss_space = 0.5, loss_speed = 1,
				degrade = 1, deg_depth = 0.2, deg_amount = 0.5, deg_var = 0.1, deg_env = 0.5|
				var snd = SelectX.ar(chew.clip(0, 1),
					[in, wear[0].ar(in, chew_depth, chew_freq, chew_var)]);
				snd = SelectX.ar(loss.clip(0, 1),
					[snd, wear[1].ar(snd, loss_gap, loss_thick, loss_space, loss_speed)]);
				SelectX.ar(degrade.clip(0, 1),
					[snd, wear[2].ar(snd, deg_depth, deg_amount, deg_var, deg_env)]);
			}, (title: "td wear", tail: 0.1));
		};

		// tapedeck's final stage
		this.add(fxUnit, \tdout, { |in, mono_freq = 200, gain = 0|
			var f = mono_freq.clip(20, 2000);
			var snd = BHiPass.ar(in, f) + Pan2.ar(BLowPass.ar(in[0] + in[1], f));
			snd.tanh * gain.dbamp;
		}, (title: "td out", tail: 0.05));

		// tapedeck's reverb, whose decay wandered between 70 and 90. Wet only:
		// meant for a send.
		verb = this.need([\Fverb]);
		if(verb.notNil) {
			this.add(fxUnit, \tdverb, { |in, predelay = 60, decay = 80, wander = 10,
				damping = 5500, lowcut = 100, highcut = 10000|
				var d = (decay + (LFNoise2.kr(1/4) * wander)).clip(0, 100);
				verb[0].ar(in[0], in[1], predelay.clip(0, 300), 100,
					highcut, lowcut, 75, 62.5, 70, d, damping);
			}, (title: "td verb", tail: 12));
		};
	}
}
