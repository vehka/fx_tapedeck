-- Loads fx and fx_tapedeck against the real norns paramset, with OSC and
-- matron stubbed (the stubs are fx's own test harness), and checks
-- registration, the shipped scenes and presets, and pruning.
--
--   lua5.3 test/run.lua [path to norns/lua] [path to fx]
--
-- Must be run from the repository root.

local norns_lua = arg[1] or os.getenv("NORNS_LUA") or (os.getenv("HOME") .. "/git/norns/lua")
local fx_dir = arg[2] or "../fx"
local tmp = os.tmpname()
os.remove(tmp)
os.execute("mkdir -p " .. tmp .. "/code " .. tmp .. "/data/script")
local pwd = io.popen("pwd"):read("*l")
local fx_abs = io.popen("cd '" .. fx_dir .. "' && pwd"):read("*l")
os.execute("ln -s '" .. fx_abs .. "' " .. tmp .. "/code/fx")
os.execute("ln -s '" .. pwd .. "' " .. tmp .. "/code/fx_tapedeck")
package.path = norns_lua .. "/?.lua;" .. norns_lua .. "/lib/?.lua;" .. tmp .. "/code/?.lua;" .. package.path

-- just enough of matron for paramset and the core
_path = { data = tmp .. "/data/", code = tmp .. "/code/" }
norns = {
  state = { data = tmp .. "/data/script/", shortname = "script", pset_last = 1 },
  pmap = { data = {} },
}
norns.state.mix = { cut_input_eng = -6 }
_norns = {
  execute = function(cmd)
    local p = io.popen(cmd .. " 2>/dev/null")
    local out = p:read("*a")
    p:close()
    return out
  end,
}
_menu = {
  rebuilds = 0,
  rebuild_params = function() _menu.rebuilds = _menu.rebuilds + 1 end,
  binarystates = { on = {}, triggered = {} },
}
util = require 'util'
tab = require 'tabutil'
controlspec = require 'core/controlspec'
paramset = require 'core/paramset'
params = paramset.new()

local sent = {}
osc = { send = function(to, path, args) table.insert(sent, { path = path, args = args or {} }) end }

-- the routing functions of norns 3.x; routes records what was asked for
local routes = {}
local crone_eng_cut = {} -- the levels that reached crone
local crone_cut = {}     -- the same for crone's softcut fader
audio = {
  ports = { "SuperCollider:in_1", "SuperCollider:in_2", "SuperCollider:in_3", "SuperCollider:in_4" },
  input_ports = function() return audio.ports end,
  output_ports = function() return { "SuperCollider:out_1", "SuperCollider:out_2", "SuperCollider:out_3", "SuperCollider:out_4" } end,
  level_eng_cut = function(value) table.insert(crone_eng_cut, value) end,
  level_cut = function(value) table.insert(crone_cut, value) end,
  port_connect = function(from, to) table.insert(routes, "+ " .. from .. " " .. to) return true end,
  port_disconnect = function(from, to) table.insert(routes, "- " .. from .. " " .. to) return true end,
}

-- a clock whose coroutines the test steps by hand
local tempo, clocks = 120, {}
clock = {
  get_tempo = function() return tempo end,
  run = function(f)
    local co = coroutine.create(f)
    table.insert(clocks, co)
    coroutine.resume(co)
    return #clocks
  end,
  sleep = function() coroutine.yield() end,
}

local hooks = {}
local page, redraws, exits = nil, 0, 0
package.preload['core/mods'] = function()
  return {
    this_name = "fx",
    hook = { register = function(which, name, fn) hooks[which] = hooks[which] or {}; hooks[which][name] = fn end },
    menu = {
      register = function(_, m) page = m end,
      redraw = function() redraws = redraws + 1 end,
      exit = function() exits = exits + 1 end,
    },
  }
end
-- drawing calls do nothing
screen = setmetatable({}, { __index = function() return function() end end })

-- textentry answers with whatever the test queued
local typed
package.preload['textentry'] = function()
  return { enter = function(callback) callback(typed) end }
end

local quiet_print = print
print = function() end -- paramset is chatty

----------------------------------------------------------------------------

local failures, count = 0, 0
local function check(label, cond)
  count = count + 1
  if not cond then failures = failures + 1 end
  quiet_print((cond and "  ok   " or "  FAIL ") .. label)
end

local function messages(path)
  local out = {}
  for _, m in ipairs(sent) do
    if m.path == path then table.insert(out, table.concat(m.args, " ")) end
  end
  return out
end

local function has(path, text)
  for _, m in ipairs(messages(path)) do
    if m == text then return true end
  end
  return false
end

local function run_hook(which)
  local names = {}
  for name in pairs(hooks[which] or {}) do table.insert(names, name) end
  table.sort(names)
  for _, name in ipairs(names) do hooks[which][name]() end
end

-- one script run: script_init stands in for the script's init()
local function start_script(script_init)
  sent = {}
  run_hook("script_pre_init")
  if script_init then script_init() end
  run_hook("script_post_init")
end

local function trigger(id) params:lookup_param(id):bang() end

-- what the params menu does: E3 steps call delta, K3 calls params:set
local function row(id) return params:lookup_param(id) end
local function turn(id, steps)
  for _ = 1, math.abs(steps) do row(id):delta(steps > 0 and 1 or -1) end
end
local function press(id) params:set(id) end
local function pick(id, text)
  assert(row(id):choose(text), "no option " .. text)
  press(id)
end

local function stop_script()
  sent = {}
  run_hook("script_post_cleanup")
  params:clear()
end


----------------------------------------------------------------------------

quiet_print("fx_tapedeck lua test")

local core = require 'fx/lib/mod'
local presets = require 'fx/lib/presets'
local mods = require 'core/mods'
mods.this_name = "fx_tapedeck"
local td = dofile("lib/mod.lua")
mods.this_name = "fx"

local names = { "tdinput", "tdtape", "tdtapehq", "tdwow", "tdwear", "tdout", "tdverb" }
for _, n in ipairs(names) do check(n .. " registered", core.units[n] ~= nil) end
check("plugin dir points at the mod", core.units.tdtape.plugin_dir == tmp .. "/code/fx_tapedeck")
check("deps loaded", td.deps ~= nil)

check("scenes copied", util.file_exists(tmp .. "/data/fx/scenes/tapedeck.fxs")
  and util.file_exists(tmp .. "/data/fx/scenes/tapedeck live.fxs"))

run_hook("system_post_startup")
start_script(function() params:add_number("x", "x", 0, 1, 0) end)

-- every param of every unit exists and reached SC with its default
local all_params = true
for _, u in ipairs(td.units) do
  for _, p in ipairs(u.params) do
    if not params.lookup["fx_" .. u.name .. "_" .. p.id] then all_params = false end
  end
end
check("every unit param is in the params menu", all_params)
check("defaults reach SC", has("/fx/set", "tdwow wow 0.05") and has("/fx/set", "tdtape bias 0.9"))
check("formatter works", params:string("fx_tdinput_hpf") == "20 Hz"
  and params:string("fx_tdtape_dist") == "0%")

-- the scene: four inserts in order, the reverb on send a, post tap and return
local function select_scene(name)
  for i, s in ipairs(presets.scenes()) do
    if s == name then params:set("fx_scene_name", i) return true end
  end
  return false
end
check("tapedeck scene listed", select_scene("tapedeck"))
sent = {}
trigger("fx_scene_load")
check("scene inserts in order", core.rack.insert[1] == "tdinput" and core.rack.insert[2] == "tdtape"
  and core.rack.insert[3] == "tdwow" and core.rack.insert[4] == "tdout")
check("scene puts tdverb on send a", core.rack.a[1] == "tdverb")
check("send a tapped and returned post insert",
  params:get("fx_send_a_tap") == 2 and params:get("fx_send_a_dest") == 2
  and math.abs(params:get("fx_send_a_level") - 0.15) < 1e-6)
check("scene values applied", params:get("fx_tdinput_tascam") == 1 and params:get("fx_tdverb_decay") == 50
  and params:get("fx_tdinput_gain") == -6 and params:get("fx_tdout_mono_freq") == 20)
check("live scene leaves input alone in the plain one", params:get("fx_input_level") == 0)

check("worn scene listed", select_scene("tapedeck worn"))
trigger("fx_scene_load")
check("worn scene adds tdwear as insert 4", core.rack.insert[4] == "tdwear" and core.rack.a[1] == "tdverb"
  and params:get("fx_tdinput_gain") == -6)

-- a factory preset
local function preset_index(unit, name)
  for i, p in ipairs(presets.list(core.units[unit])) do if p == name then return i end end
end
check("factory presets listed", preset_index("tdtape", "crushed") ~= nil)
check("preset loads", presets.load(core.units.tdtape, "crushed") and params:get("fx_tdtape_dist") == 0.4)

-- a scene the user saved over is left alone at the next load of the mod
do
  local f = io.open(tmp .. "/data/fx/scenes/tapedeck.fxs", "w")
  f:write('-- fx scene\n"fx_send_a_level": 0.5\n')
  f:close()
  mods.this_name = "fx_tapedeck"
  dofile("lib/mod.lua")
  mods.this_name = "fx"
  local f2 = io.open(tmp .. "/data/fx/scenes/tapedeck.fxs", "r")
  check("user's scene not overwritten", f2:read("*l") == "-- fx scene")
  f2:close()
end

-- units SC did not register (missing UGens) are dropped at script start
stop_script()
do
  local f = io.open(tmp .. "/data/fx/units.lua", "w")
  f:write('return { { name = "tdinput" }, { name = "tdwow" }, { name = "tdout" } }\n')
  f:close()
end
start_script()
check("units missing in SC are pruned", core.units.tdtape == nil and core.units.tdverb == nil
  and core.units.tdinput ~= nil)
stop_script()

os.execute("rm -rf " .. tmp)
quiet_print(failures == 0 and ("PASS (" .. count .. " checks)") or ("FAILED: " .. failures .. " of " .. count))
os.exit(failures == 0 and 0 or 1)
