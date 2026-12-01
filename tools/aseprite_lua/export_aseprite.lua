-- export_aseprite.lua
-- Exports a .aseprite file into:
--   1. Sprite sheet PNG (without the 'sockets' layer)
--   2. Sockets-only sprite sheet PNG (if 'sockets' layer exists)
--   3. Metadata text file with frame size, count, columns, and animation tags
-- Usage:
--   aseprite.exe --batch file.aseprite --script export_aseprite.lua \
--     --script-param out_png=... --script-param out_sockets_png=... --script-param out_meta=...

local sprite = app.activeSprite
if not sprite then
  error("No active sprite passed to export_aseprite.lua")
end

local out_png = app.params["out_png"]
local out_sockets_png = app.params["out_sockets_png"]
local out_meta = app.params["out_meta"]

if not out_png or out_png == "" then
  error("Missing --script-param out_png=...")
end
if not out_meta or out_meta == "" then
  error("Missing --script-param out_meta=...")
end

local total_frames = #sprite.frames
local cols = math.min(total_frames, 17)
if cols < 1 then cols = 1 end

-- Remember original layer visibility
local orig_vis = {}
local sockets_layer = nil
for i, lyr in ipairs(sprite.layers) do
  orig_vis[i] = lyr.isVisible
  if lyr.name == "sockets" then
    sockets_layer = lyr
    lyr.isVisible = false
  else
    lyr.isVisible = true
  end
end

app.command.ExportSpriteSheet{
  ui = false,
  askOverwrite = false,
  type = SpriteSheetType.ROWS,
  columns = cols,
  rows = math.ceil(total_frames / cols),
  width = 0,
  height = 0,
  bestFit = false,
  textureFilename = out_png,
  dataFilename = "",
  borderPadding = 0,
  shapePadding = 0,
  innerPadding = 0,
  trimSprite = false,
  trim = false,
  trimByGrid = false,
  extrude = false,
  ignoreEmpty = false,
  mergeDuplicates = false,
  splitLayers = false,
  splitTags = false,
  listLayers = false,
  listTags = false,
  listSlices = false
}

local has_sockets = false
if sockets_layer and out_sockets_png and out_sockets_png ~= "" then
  has_sockets = true
  for _, lyr in ipairs(sprite.layers) do
    lyr.isVisible = (lyr == sockets_layer)
  end
  app.command.ExportSpriteSheet{
    ui = false,
    askOverwrite = false,
    type = SpriteSheetType.ROWS,
    columns = cols,
    rows = math.ceil(total_frames / cols),
    width = 0,
    height = 0,
    bestFit = false,
    textureFilename = out_sockets_png,
    dataFilename = "",
    borderPadding = 0,
    shapePadding = 0,
    innerPadding = 0,
    trimSprite = false,
    trim = false,
    trimByGrid = false,
    extrude = false,
    ignoreEmpty = false,
    mergeDuplicates = false,
    splitLayers = false,
    splitTags = false,
    listLayers = false,
    listTags = false,
    listSlices = false
  }
end

-- Write metadata
local mf = assert(io.open(out_meta, "w"))
mf:write(string.format("FRAME_W=%d\n", sprite.width))
mf:write(string.format("FRAME_H=%d\n", sprite.height))
mf:write(string.format("FRAMES=%d\n", total_frames))
mf:write(string.format("COLS=%d\n", cols))
mf:write(string.format("HAS_SOCKETS=%s\n", has_sockets and "1" or "0"))
for i = 1, total_frames do
  mf:write(string.format("DUR=%d|%d\n", i - 1, math.floor(sprite.frames[i].duration * 1000 + 0.5)))
end
for _, tag in ipairs(sprite.tags) do
  mf:write(string.format("TAG=%s|%d|%d\n", tag.name, tag.fromFrame.frameNumber - 1, tag.toFrame.frameNumber - 1))
end
mf:close()

-- Restore original visibility without saving modified flag
for i, lyr in ipairs(sprite.layers) do
  lyr.isVisible = orig_vis[i]
end
sprite:close()
