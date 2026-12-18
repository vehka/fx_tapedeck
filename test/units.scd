// Builds every fx_tapedeck unit in a real FxRack, runs a tone through each
// and checks the output: finite, not silent, bounded. Measures the latency
// of tdwow with an impulse, and the server's average CPU per unit (desktop
// figures: compare them with each other, not with a norns).
//
//   test/run_sc.sh [path/to/fx]
(
var failures = List.new;
var check = { |label, cond| if(cond.not) { failures.add(label) };
	("  " ++ if(cond) { "ok   " } { "FAIL " } ++ label).postln };

"SC_JACK_DEFAULT_INPUTS".setenv("");
"SC_JACK_DEFAULT_OUTPUTS".setenv("");
Server.program = "exec pw-jack scsynth";
Server.default.options.sampleRate = 48000;

fork { try {
	var s = Server.default, buf, src, rec, data, stats;
	var expected = [\tdinput, \tdtape, \tdtapehq, \tdwow, \tdwear, \tdout, \tdverb];
	var settings = (
		tdinput: [\gain, 6, \tascam, 1, \comp, 1, \sinoid, 0.5, \compress, 0.5, \expand, 0.5],
		tdtape: [\dist, 0.3],
		tdtapehq: [\dist, 0.3],
		tdwow: [\wow, 0.5, \flutter, 0.5],
		tdwear: [],
		tdout: [\gain, -3],
		tdverb: []
	);
	var measure = { |seconds, with|
		var b = Buffer.alloc(s, (48000 * seconds).asInteger, 2), r, d, cpu = List.new;
		s.sync;
		s.bind {
			r = Synth(\tdRec, [\in, 0, \buf, b], s.defaultGroup, \addToTail);
			with.value;
		};
		(seconds * 4).asInteger.do { 0.25.wait; cpu.add(s.avgCPU) };
		0.2.wait;
		b.loadToFloatArray(action: { |a| d = a });
		s.sync;
		while { d.isNil } { 0.05.wait };
		b.free;
		[d, cpu.drop(2).mean];
	};
	var peakOf = { |d| var m = 0, bad = false;
		d.do { |v| if(v.isNaN or: { v.abs == inf }) { bad = true } { m = max(m, v.abs) } };
		[m, bad] };

	check.("every unit registered (PortedPlugins present)",
		expected.every { |n| FxTapedeck.registered.includes(n) });

	s.bootSync;
	FxRack.ensure;
	while { FxRack.ready.not } { 0.1.wait };
	SynthDef(\tdSrc, { |out, gate = 1, amp = 0.2|
		var env = EnvGen.kr(Env.asr(0.02, 1, 0.02), gate, doneAction: 2);
		Out.ar(out, SinOsc.ar([220, 330], 0, amp) * env);
	}).send(s);
	// one sample of 1, 0.1 s after the synth starts
	SynthDef(\tdClick, { |out|
		Out.ar(out, DelayN.ar(Impulse.ar(0), 0.1, 0.1) ! 2);
		Line.kr(0, 1, 0.3, doneAction: 2);
	}).send(s);
	SynthDef(\tdRec, { |in, buf|
		RecordBuf.ar(In.ar(in, 2), buf, loop: 0, doneAction: 2) }).send(s);
	s.sync;

	src = Synth(\tdSrc, [\out, 0], s.defaultGroup, \addToHead);
	stats = measure.(1);
	("  dry: avg CPU %".format(stats[1].round(0.01))).postln;

	expected.select { |n| FxTapedeck.registered.includes(n) }.do { |name|
		var unit = FxUnit.all[name], pk;
		settings[name].pairsDo { |k, v| unit.set(k, v) };
		FxRack.place(\insert, 1, name);
		1.5.wait;
		stats = measure.(1.5);
		pk = peakOf.(stats[0]);
		check.("% output finite".format(name), pk[1].not);
		check.("% output not silent (peak %)".format(name, pk[0].round(0.001)), pk[0] > 0.01);
		check.("% output bounded".format(name), pk[0] < 8);
		("       avg CPU %".format(stats[1].round(0.01))).postln;
		FxRack.place(\insert, 1, nil);
		0.5.wait;
	};

	// latency of tdwow at its defaults, from where a click lands
	src.set(\gate, 0);
	FxUnit.all[\tdwow].set(\wow, 0.05);
	FxUnit.all[\tdwow].set(\flutter, 0.03);
	FxRack.place(\insert, 1, \tdwow);
	1.5.wait;
	data = measure.(0.6, { Synth(\tdClick, [\out, 0], s.defaultGroup, \addToHead) })[0];
	{
		var at = 0, m = 0, lat;
		data.do { |v, i| if(v.abs > m) { m = v.abs; at = i } };
		lat = ((at div: 2) / 48000) - 0.1;
		("  tdwow click latency % ms".format((lat * 1000).round(0.1))).postln;
		check.("tdwow latency under 20 ms at defaults", lat < 0.02);
	}.value;
	FxRack.place(\insert, 1, nil);

	// a send: tdverb returns only its tail
	src = Synth(\tdSrc, [\out, 0], s.defaultGroup, \addToHead);
	FxRack.place(\a, 1, \tdverb);
	FxRack.sends[\a].set(\level, 0.5);
	1.wait;
	{
		var pk = peakOf.(measure.(1)[0]);
		check.("tdverb on a send: finite, audible", pk[1].not and: { pk[0] > 0.01 });
	}.value;
	FxRack.clear;
	src.set(\gate, 0);
	0.5.wait;

	if(failures.isEmpty) { "ALL OK".postln; 0.exit } {
		("FAILED: " ++ failures.join(", ")).postln; 1.exit };
} { |err| err.reportError; 1.exit } };
)
