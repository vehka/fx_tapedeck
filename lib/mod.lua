-- fx_tapedeck: tapedeck's stages as effects for the fx v2 rack.
--
-- Registers the units' params with fx, installs the rack scenes this mod
-- ships, and offers to install PortedPlugins (through norns-deps) when the
-- UGens the tape effects need are missing.

local mods = require 'core/mods'

local mod_name = mods.this_name or "fx_tapedeck"
local here = _path.code .. mod_name .. "/"

local ok, fx = pcall(require, 'fx/lib/fx')
if not ok or type(fx) ~= "table" or type(fx.register) ~= "function" then
  print("fx_tapedeck: needs the fx mod, v2; nothing registered")
  return {}
end
local core = require 'fx/lib/core'

local units = dofile(here .. "lib/units.lua")(controlspec, util)

for _, u in ipairs(units) do
  fx.register{
    name = u.name,
    title = u.title,
    plugin_dir = here:gsub("/$", ""),
    params = u.params,
  }
end

----------------------------------------------------------------------------
-- rack scenes: fx reads scenes only from dust/data/fx/scenes, so copy ours
-- there. A file of the same name is replaced only while it is still ours:
-- saving a scene from fx rewrites the first line, and then it is the user's.

local MARK = "-- fx scene: fx_tapedeck"

local function first_line(path)
  local f = io.open(path, "r")
  if not f then return nil end
  local line = f:read("*l")
  f:close()
  return line
end

local function copy_scenes()
  local from = here .. "scenes/"
  local to = _path.data .. "fx/scenes/"
  if not util.file_exists(from) then return end
  util.make_dir(to)
  for _, file in ipairs(util.scandir(from)) do
    local existing = first_line(to .. file)
    if file:match("%.fxs$") and (existing == nil or existing:sub(1, #MARK) == MARK) then
      local src = io.open(from .. file, "r")
      local text = src and src:read("*a")
      if src then src:close() end
      local dst = text and io.open(to .. file, "w")
      if dst then
        dst:write(text)
        dst:close()
      end
    end
  end
end

copy_scenes()

----------------------------------------------------------------------------
-- units whose UGens are missing are not registered in SuperCollider (see
-- FxTapedeck.sc); drop them on the Lua side too, so they are not offered.
-- sclang writes the list of its units when it starts.

local function prune_missing()
  local chunk = loadfile(_path.data .. "fx/units.lua", "t", {})
  local loaded, list = pcall(chunk or error)
  if not loaded or type(list) ~= "table" then return end
  local present = {}
  for _, d in ipairs(list) do
    if type(d) == "table" and d.name then present[d.name] = true end
  end
  for _, u in ipairs(units) do
    if not present[u.name] and core.units[u.name] then
      print("fx_tapedeck: " .. u.name .. " is not in SuperCollider (UGens missing?), left out")
      core.unregister(u.name)
    end
  end
end

----------------------------------------------------------------------------
-- PortedPlugins, through norns-deps (lib/deps.lua)

local UGENS = { "AnalogTape", "AnalogVintageDistortion", "AnalogChew", "AnalogLoss",
  "AnalogDegrade", "Fverb" }

-- what sclang and scsynth need of each: its class file and its plugin.
-- PortedPlugins names its plugins <name>_scsynth.so, which a bare name in
-- check_ugens (<name>.so) would not find.
local UGEN_FILES = {}
for _, name in ipairs(UGENS) do
  table.insert(UGEN_FILES, name .. ".sc")
  table.insert(UGEN_FILES, name .. "_scsynth")
end

local deps_loaded, deps = pcall(dofile, here .. "lib/deps.lua")
local d
if deps_loaded then
  d = deps.new{ name = mod_name, dir = _path.data .. mod_name .. "/deps" }
  d:add{
    id = "portedplugins",
    label = "PortedPlugins UGens",
    size = "0.5 MB",
    why = "tape, distortion, wear and reverb of fx_tapedeck",
    check_ugens = UGEN_FILES,
    install = {
      { when = { arch = "armv7l" }, steps = {
        { ugens = "https://github.com/schollz/portedplugins/releases/download/v0.4.5/"
            .. "PortedPlugins-RaspberryPi.zip",
          into = "PortedPlugins-tapedeck",
          sha256 = "6d0250dc8124afc883d43426d21c2a2e8b574207db4c6348e5cb614ace55fb19" },
      } },
    },
    manual = "build PortedPlugins for this machine: github.com/madskjeldgaard/portedplugins",
  }
else
  print("fx_tapedeck: lib/deps.lua did not load: " .. tostring(deps))
end

-- Offered at script start while the UGens are missing. Cancelling (K2)
-- leaves it until the next restart; install() opens it again by hand.
local declined = false
local satisfied = false

local function install()
  if not d then return false end
  d:ensure({ "portedplugins" }, { on_done = function(done)
    if not done then declined = true end
  end })
  return true
end

local function offer_install()
  if declined or satisfied or not d then return end
  if d:ok("portedplugins") and not d:restart_pending() then
    satisfied = true
    return
  end
  -- a script change cancels this clock before it fires; the next script
  -- start offers it again
  clock.run(function()
    clock.sleep(0.5)
    if not declined then install() end
  end)
end

----------------------------------------------------------------------------

local function uninstalled()
  return not util.file_exists(here .. "lib/mod.lua")
end

mods.hook.register("script_pre_init", mod_name, function()
  if uninstalled() then return end
  prune_missing()
end)

mods.hook.register("script_post_init", mod_name, function()
  if uninstalled() then return end
  offer_install()
end)

return { units = units, deps = d, install = install }
