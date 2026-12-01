-- build_aseprite.lua
-- Creates a layered .aseprite file from a line-based manifest produced by aseprite_pipeline.py.
-- Usage: aseprite.exe --batch --script build_aseprite.lua --script-param manifest=path/to/manifest.txt

local manifest_path = app.params["manifest"]
if not manifest_path or manifest_path == "" then
  error("Missing --script-param manifest=...")
end

local function trim(s)
  return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

local function split_pipe(line)
  local parts = {}
  local idx = 1
  for part in (line .. "|"):gmatch("([^|]*)|") do
    parts[idx] = part
    idx = idx + 1
  end
  return parts
end

local width = 32
local height = 32
local output_ase = ""
local layer_names = {}
local frames = {} -- list of { duration_ms = number, cels = { [layer] = path } }
local tags = {}   -- list of { name = str, from = int, to = int }

local f = assert(io.open(manifest_path, "r"))
for raw_line in f:lines() do
  local line = trim(raw_line)
  if line ~= "" and line:sub(1, 1) ~= "#" then
    local p = split_pipe(line)
    local kind = p[1]
    if kind == "SIZE" then
      width = tonumber(p[2])
      height = tonumber(p[3])
    elseif kind == "OUT" then
      output_ase = p[2]
    elseif kind == "LAYERS" then
      for i = 2, #p do
        if p[i] ~= "" then
          table.insert(layer_names, p[i])
        end
      end
    elseif kind == "FRAME" then
      local idx = tonumber(p[2])
      local dur = tonumber(p[3])
      frames[idx] = { duration_ms = dur, cels = {} }
    elseif kind == "CEL" then
      local fidx = tonumber(p[2])
      local lname = p[3]
      local path = p[4]
      if frames[fidx] then
        frames[fidx].cels[lname] = path
      end
    elseif kind == "TAG" then
      table.insert(tags, {
        name = p[2],
        from = tonumber(p[3]),
        to = tonumber(p[4])
      })
    end
  end
end
f:close()

if output_ase == "" or #frames == 0 or #layer_names == 0 then
  error("Invalid manifest: " .. manifest_path)
end

local sprite = Sprite(width, height, ColorMode.RGB)

-- Rename default layer to first layer, add remaining layers in bottom-to-top order
local layers_by_name = {}
sprite.layers[1].name = layer_names[1]
layers_by_name[layer_names[1]] = sprite.layers[1]
for i = 2, #layer_names do
  local lyr = sprite:newLayer()
  lyr.name = layer_names[i]
  layers_by_name[layer_names[i]] = lyr
end

-- Create additional frames (frame 1 already exists)
for i = 2, #frames do
  sprite:newEmptyFrame(i)
end

for i = 1, #frames do
  local fr = sprite.frames[i]
  fr.duration = (frames[i].duration_ms or 120) / 1000.0
  for lname, img_path in pairs(frames[i].cels) do
    local lyr = layers_by_name[lname]
    if lyr and img_path ~= "" then
      local img = Image{ fromFile = img_path }
      if img then
        sprite:newCel(lyr, fr, img, Point(0, 0))
      else
        error("Failed to load cel image: " .. img_path)
      end
    end
  end
end

for _, t in ipairs(tags) do
  local tag = sprite:newTag(t.from, t.to)
  tag.name = t.name
end

sprite:saveAs(output_ase)
sprite:close()
