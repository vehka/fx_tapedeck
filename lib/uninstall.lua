-- Called by modhousekeeper before it deletes the mod: removes what this mod
-- installed through norns-deps (PortedPlugins, if it put them there) and the
-- rack scenes it copied, unless the user has saved over them.
return function(on_done)
  local here = _path.code .. "fx_tapedeck/"
  local scenes = _path.data .. "fx/scenes/"
  for _, name in ipairs({ "tapedeck", "tapedeck live", "tapedeck worn" }) do
    local path = scenes .. name .. ".fxs"
    local f = io.open(path, "r")
    local line = f and f:read("*l")
    if f then f:close() end
    if line and line:sub(1, 24) == "-- fx scene: fx_tapedeck" then os.remove(path) end
  end
  local deps = dofile(here .. "lib/deps.lua")
  local d = deps.new{ name = "fx_tapedeck", dir = _path.data .. "fx_tapedeck/deps" }
  d:remove(nil, { on_done = function(ok) on_done(ok) end })
end
