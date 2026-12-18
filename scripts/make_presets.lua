-- Writes the rack scenes (scenes/*.fxs) and factory presets
-- (presets/<unit>/<name>.fxp) from the defaults in lib/units.lua plus the
-- changes listed here. Every file lists all params of the units it names,
-- so loading one gives the same result whatever was set before.
--
--   lua5.3 scripts/make_presets.lua      (from the repository root)

local controlspec = { new = function() return {} end }
local units = dofile("lib/units.lua")(controlspec, nil)
local by_name = {}
for _, u in ipairs(units) do by_name[u.name] = u end

-- factory presets: unit -> preset name -> changes from the defaults
local PRESETS = {
  tdinput = {
    tascam = { tascam = 1, hpf = 30, lpf = 16000 },
    squash = { comp = 1, comp_drive = 6, thresh = -18, slope_above = -12, attack = 0.005, release = 0.08 },
    warm = { tascam = 1, compress = 0.3, lpf = 14000 },
    fold = { sinoid = 0.4, sinoid_drive = 0.6 },
  },
  tdtape = {
    clean = { bias = 0.9, saturation = 0.5, drive = 0.5 },
    hot = { bias = 0.8, saturation = 1.2, drive = 1.4 },
    crushed = { saturation = 1.0, drive = 1.2, dist = 0.4, dist_drive = 0.3, dist_bias = 0.3 },
  },
  tdwow = {
    subtle = {},
    warped = { wow = 0.4, rpm = 20, flutter = 0.1 },
    seasick = { wow = 1, rpm = 8, flutter = 0.2, flutter_freq = 4 },
  },
  tdwear = {
    fresh = { chew = 0.3, chew_depth = 0.1, loss = 0.3, degrade = 0.3, deg_depth = 0.1 },
    worn = {},
    ruined = { chew_depth = 0.6, chew_var = 0.8, loss_gap = 0.8, loss_thick = 0.8,
      deg_depth = 0.6, deg_amount = 0.8, deg_var = 0.4 },
  },
  tdverb = {
    room = { predelay = 20, decay = 50, wander = 5, damping = 8000 },
    hall = {},
    cavern = { predelay = 150, decay = 95, wander = 3, damping = 3000, lowcut = 200 },
  },
}

PRESETS.tdtapehq = PRESETS.tdtape

-- scenes: the rack in signal order, the send settings, and the changes.
-- tdwear is left out of the default scene for CPU: on a Pi 3B+ shield with a
-- script engine running, tdtape costs about 17 % of scsynth and tdwear 12 %.
-- The preamp starts at -6 dB for headroom: the tascam EQ adds up to about
-- 4 dB in the lows ahead of the tape, and the norns engine fader comes after
-- the rack, so it can't take drive out of the tape.
local INSERTS = {
  { "tdinput", { tascam = 1, hpf = 30, lpf = 16000, gain = -6 } },
  { "tdtape", {} },
  { "tdwow", {} },
}
-- td out last catches peaks with its tanh. Its bass-to-mono is set to the
-- bottom of its range so it leaves the bass alone.
local WITH_OUT = {}
for i, e in ipairs(INSERTS) do WITH_OUT[i] = e end
WITH_OUT[4] = { "tdout", { mono_freq = 20 } }
-- worn has no slot left for td out, so it relies on the preamp
local WORN = {}
for i, e in ipairs(INSERTS) do WORN[i] = e end
WORN[4] = { "tdwear", PRESETS.tdwear.fresh }

local TAPEDECK = {
  insert = WITH_OUT,
  a = { { "tdverb", PRESETS.tdverb.room } },
  params = {
    -- the reverb hears the tape, wow and all: tapped and returned after the
    -- inserts, so the wow delay does not put the reverb ahead of the dry
    fx_send_a_level = 0.15, fx_send_a_tap = 2, fx_send_a_return = 1, fx_send_a_dest = 2,
    fx_send_a_to_b = 0,
    fx_send_b_level = 0, fx_send_b_to_a = 0,
  },
}

local SCENES = {
  ["tapedeck"] = TAPEDECK,
  -- the same, with the audio inputs brought into the rack
  ["tapedeck live"] = { insert = WITH_OUT, a = TAPEDECK.a,
    params = { fx_input_level = 1, fx_input_mode = 1 } },
  -- with the tape wear as the fourth insert
  ["tapedeck worn"] = { insert = WORN, a = TAPEDECK.a, params = {} },
}
-- every scene sets the send params of the tapedeck scene
for _, s in pairs(SCENES) do
  for k, v in pairs(TAPEDECK.params) do
    if s.params[k] == nil then s.params[k] = v end
  end
end

local SLOT = { a = 2, b = 3, insert = 4 }

local function fmt(v)
  if math.type(v) == "integer" then return tostring(v) end
  local s = string.format("%.6g", v)
  return s
end

local function unit_lines(out, name, changes, mix)
  local u = assert(by_name[name], "no unit " .. name)
  for k in pairs(changes) do
    local known = false
    for _, p in ipairs(u.params) do if p.id == k then known = true end end
    assert(known, name .. " has no param " .. k)
  end
  if mix then table.insert(out, string.format('"fx_%s_mix": %s', name, fmt(mix))) end
  for _, p in ipairs(u.params) do
    local v = changes[p.id]
    if v == nil then v = p.default end
    table.insert(out, string.format('"fx_%s_%s": %s', name, p.id, fmt(v)))
  end
end

local function write(path, header, lines)
  local f = assert(io.open(path, "w"))
  f:write(header .. "\n" .. table.concat(lines, "\n") .. "\n")
  f:close()
  print("wrote " .. path)
end

for unit, list in pairs(PRESETS) do
  os.execute("mkdir -p presets/" .. unit)
  for preset, changes in pairs(list) do
    local lines = {}
    unit_lines(lines, unit, changes, 1)
    write("presets/" .. unit .. "/" .. preset .. ".fxp", "-- fx preset: " .. unit, lines)
  end
end

os.execute("mkdir -p scenes")
for scene, s in pairs(SCENES) do
  local lines = {}
  for _, chain in ipairs({ "insert", "a", "b" }) do
    for i, entry in ipairs(s[chain] or {}) do
      local name = entry[1]
      table.insert(lines, string.format('"fx_%s_slot": %d', name, SLOT[chain]))
      table.insert(lines, string.format('"fx_pos_%s": %d', name, i))
      table.insert(lines, string.format('"fx_%s_bypass": 0', name))
      unit_lines(lines, name, entry[2], 1)
    end
  end
  local sorted = {}
  for k in pairs(s.params) do table.insert(sorted, k) end
  table.sort(sorted)
  for _, k in ipairs(sorted) do table.insert(lines, string.format('"%s": %s', k, fmt(s.params[k]))) end
  write("scenes/" .. scene .. ".fxs", "-- fx scene: fx_tapedeck, " .. scene, lines)
end
