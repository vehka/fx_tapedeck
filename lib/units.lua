-- The fx_tapedeck units as fx v2 param descriptions. Param ids are the
-- control names in lib/FxTapedeck.sc and the defaults are the same.
--
-- Returns a function taking controlspec (and util, for the formatters), so
-- that scripts/make_scenes.lua can read the defaults outside norns.

return function(controlspec, util)
  local function round(x) return util and util.round(x) or math.floor(x + 0.5) end
  local function db(param)
    local v = param:get()
    return string.format("%s%.1f dB", v > 0 and "+" or "", v)
  end
  local function percent(param) return string.format("%d%%", round(param:get() * 100)) end
  local function hz(param)
    local v = param:get()
    return v >= 1000 and string.format("%.1f kHz", v / 1000) or string.format("%d Hz", round(v))
  end
  local function ms(param) return string.format("%d ms", round(param:get())) end
  local function seconds(param) return string.format("%.3f s", param:get()) end

  local function c(id, name, min, max, default, opts)
    opts = opts or {}
    return {
      id = id, name = name, default = default,
      spec = controlspec.new(min, max, opts.warp or 'lin', opts.step or 0, default, opts.units or "",
        opts.quantum),
      formatter = opts.fmt,
    }
  end
  local function amount(id, name, default, max)
    return c(id, name, 0, max or 1, default, { fmt = percent })
  end
  local function switch(id, name, default)
    return { id = id, name = name, type = "binary", behavior = "toggle", default = default }
  end

  return {
    {
      name = "tdinput",
      title = "td input",
      params = {
        c("gain", "preamp", -24, 24, 0, { fmt = db }),
        c("hpf", "hpf", 10, 2000, 20, { warp = 'exp', fmt = hz }),
        c("hpf_rq", "hpf rq", 0.05, 1, 0.71),
        c("lpf", "lpf", 200, 20000, 20000, { warp = 'exp', fmt = hz }),
        c("lpf_rq", "lpf rq", 0.05, 1, 0.71),
        switch("tascam", "tascam-esque", 0),
        switch("comp", "compressor", 0),
        c("comp_drive", "comp drive", -12, 36, 0, { fmt = db }),
        c("thresh", "comp thresh", -48, 0, -6, { fmt = db }),
        c("slope_below", "slope below", -24, 24, 0, { fmt = db }),
        c("slope_above", "slope above", -36, 0, -12, { fmt = db }),
        c("attack", "attack", 0.001, 0.5, 0.002, { warp = 'exp', fmt = seconds }),
        c("release", "release", 0.001, 1, 0.01, { warp = 'exp', fmt = seconds }),
        amount("sinoid", "sinoid wet", 0),
        amount("sinoid_drive", "sinoid drive", 1, 2),
        amount("compress", "mu-law wet", 0),
        amount("compress_drive", "mu-law drive", 1, 2),
        amount("expand", "expand wet", 0),
        amount("expand_drive", "expand drive", 1, 2),
      },
    },
    {
      name = "tdtape",
      title = "td tape",
      requires = { "AnalogTape", "AnalogVintageDistortion" },
      params = {
        amount("bias", "bias", 0.9, 2),
        amount("saturation", "saturation", 0.8, 2),
        amount("drive", "drive", 0.9, 2),
        amount("dist", "dist wet", 0),
        amount("dist_drive", "dist drive", 0.05),
        amount("dist_bias", "dist bias", 0.2),
        amount("dist_low", "dist low gain", 0.1),
        amount("dist_high", "dist high gain", 0.1),
        c("dist_shelf", "dist shelf", 100, 1000, 600, { step = 10, fmt = hz }),
      },
    },
    {
      name = "tdtapehq",
      title = "td tape hq",
      requires = { "AnalogTape", "AnalogVintageDistortion" },
      params = {
        amount("bias", "bias", 0.9, 2),
        amount("saturation", "saturation", 0.8, 2),
        amount("drive", "drive", 0.9, 2),
        amount("dist", "dist wet", 0),
        amount("dist_drive", "dist drive", 0.05),
        amount("dist_bias", "dist bias", 0.2),
        amount("dist_low", "dist low gain", 0.1),
        amount("dist_high", "dist high gain", 0.1),
        c("dist_shelf", "dist shelf", 100, 1000, 600, { step = 10, fmt = hz }),
      },
    },
    {
      name = "tdwow",
      title = "td wow",
      params = {
        amount("wow", "wow", 0.05),
        c("rpm", "wow speed", 1, 90, 33, { step = 1, units = "rpm" }),
        amount("flutter", "flutter", 0.03),
        c("flutter_freq", "flutter rate", 0.1, 30, 6, { units = "Hz" }),
        c("flutter_var", "flutter drift", 0.1, 10, 2, { units = "Hz" }),
      },
    },
    {
      name = "tdwear",
      title = "td wear",
      requires = { "AnalogChew", "AnalogLoss", "AnalogDegrade" },
      params = {
        amount("chew", "chew wet", 1),
        amount("chew_depth", "chew depth", 0.15),
        amount("chew_freq", "chew freq", 0.5),
        amount("chew_var", "chew variance", 0.5),
        amount("loss", "loss wet", 1),
        amount("loss_gap", "loss gap", 0.5),
        amount("loss_thick", "loss thick", 0.5),
        amount("loss_space", "loss space", 0.5),
        amount("loss_speed", "loss speed", 1),
        amount("degrade", "degrade wet", 1),
        amount("deg_depth", "degrade depth", 0.2),
        amount("deg_amount", "degrade amount", 0.5),
        amount("deg_var", "degrade variance", 0.1),
        amount("deg_env", "degrade envelope", 0.5),
      },
    },
    {
      name = "tdout",
      title = "td out",
      params = {
        c("mono_freq", "bass mono below", 20, 2000, 200, { warp = 'exp', fmt = hz }),
        c("gain", "output", -24, 12, 0, { fmt = db }),
      },
    },
    {
      name = "tdverb",
      title = "td verb",
      requires = { "Fverb" },
      params = {
        c("predelay", "predelay", 0, 300, 60, { step = 1, fmt = ms }),
        c("decay", "decay", 0, 100, 80, { units = "%" }),
        c("wander", "decay wander", 0, 30, 10, { units = "%" }),
        c("damping", "damping", 500, 20000, 5500, { warp = 'exp', fmt = hz }),
        c("lowcut", "low cut", 20, 1000, 100, { warp = 'exp', fmt = hz }),
        c("highcut", "high cut", 1000, 20000, 10000, { warp = 'exp', fmt = hz }),
      },
    },
  }
end
