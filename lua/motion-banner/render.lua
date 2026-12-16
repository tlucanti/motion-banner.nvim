local colors = require("motion-banner.colors")
local font = require("motion-banner.font")

local M = {}
local gap = 3
local lift = 3
local blocks = { "▀", "▄", "█" }
local hint = "Press any key to dismiss"
local ascii_border = { "+", "-", "+", "|", "+", "-", "+", "|" }

local function round(value)
  return math.floor(value + 0.5)
end

M.movements = {
  wave = function(index, elapsed)
    return 0, round(lift * math.sin(elapsed * 3.8 - (index - 1) * 0.95))
  end,
  bounce = function(index, elapsed)
    local phase = (elapsed / 1.45 - (index - 1) * 0.14) % 1
    local jump = math.min(phase / 0.62, 1)
    return 0, -round(lift * 4 * jump * (1 - jump))
  end,
  sway = function(index, elapsed, scale)
    local angle = elapsed * 3.1 - (index - 1) * 1.05
    return round(scale * math.sin(angle)), round(1.5 * math.cos(angle))
  end,
  still = function()
    return 0, 0
  end,
}

local function center(outer, inner)
  return math.floor((outer - inner) / 2)
end

local function compact_title(title, max_width)
  local display_width = vim.fn.strdisplaywidth
  local clip = display_width(title) > max_width
  local ellipsis = display_width("…") <= max_width and "…" or "~"
  local limit = clip and max_width - display_width(ellipsis) or max_width
  local chars, width = {}, 0

  for _, char in ipairs(vim.fn.split(title, [[\zs]])) do
    local cells = display_width(char)
    if width + cells > limit then
      break
    end
    chars[#chars + 1] = { text = char, cells = cells }
    width = width + cells
  end

  if clip then
    local cells = display_width(ellipsis)
    chars[#chars + 1] = { text = ellipsis, cells = cells }
    width = width + cells
  end
  return chars, width
end

function M.prepare(title)
  return { text = title, glyphs = font.lookup(title) }
end

function M.layout(title)
  local columns = vim.o.columns
  local rows = vim.o.lines - math.max(vim.o.cmdheight, 1)
  local max_width, max_height = columns - 4, rows - 2
  if max_width < 1 or max_height < 1 then
    return nil
  end

  local single_cell = vim.fn.strdisplaywidth(blocks[3]) == 1
  local layout = {}
  if title.glyphs and single_cell then
    for scale = 2, 1, -1 do
      local art_width = (#title.glyphs * (font.width + gap) - gap) * scale
      local art_height = math.ceil((font.height * scale + 2 * lift) / 2)
      if art_width + 2 * scale <= max_width and art_height <= max_height then
        local width = math.min(max_width, math.max(38, art_width + 12))
        local pad = max_height >= art_height + 2 and 1 or 0
        layout.hint = width >= #hint + 4 and max_height >= art_height + 4
        layout.width = width
        layout.height = art_height + 2 * pad + (layout.hint and 2 or 0)
        layout.scale = scale
        layout.art_width = art_width
        layout.top = pad * 2 + lift
        layout.glyphs = title.glyphs
        break
      end
    end
  end

  if not layout.glyphs then
    local room = max_width >= 8 and max_width - 4 or max_width
    local chars, width = compact_title(title.text, room)
    layout.width = math.min(max_width, math.max(34, width + 8))
    layout.height = math.min(max_height, 7)
    layout.hint = layout.width >= #hint + 4 and layout.height >= 6
    layout.scale = 1
    layout.art_width = width
    layout.chars = chars
  end

  layout.left = center(layout.width, layout.art_width)
  layout.window = {
    relative = "editor",
    row = center(rows, layout.height + 2),
    col = center(columns, layout.width + 2),
    width = layout.width,
    height = layout.height,
    border = single_cell and "rounded" or ascii_border,
    focusable = false,
  }
  return layout
end

local function bitmap(layout, movement, elapsed, lines, marks)
  local grid = {}
  for y = 1, layout.height do
    grid[y] = {}
  end

  local scale = layout.scale
  for index, glyph in ipairs(layout.glyphs) do
    local dx, dy = movement(index, elapsed, scale)
    local left = layout.left + (index - 1) * (font.width + gap) * scale + dx
    local top = layout.top + dy
    for _, pixel in ipairs(glyph) do
      local x = left + pixel[1] * scale
      local y = top + pixel[2] * scale
      -- Pack two vertical pixels into each terminal cell.
      for sy = y, y + scale - 1 do
        local row = grid[math.floor(sy / 2) + 1]
        local half = sy % 2 + 1
        for sx = x, x + scale - 1 do
          row[sx] = (row[sx] or 0) + half
        end
      end
    end
  end

  for y, row in ipairs(grid) do
    local parts, byte = {}, 0
    for x = 0, layout.width - 1 do
      local mask = row[x]
      local char = blocks[mask] or " "
      if mask then
        local color = colors.at((x - layout.left) / layout.art_width, y, elapsed)
        marks[#marks + 1] = { y - 1, byte, byte + #char, color }
      end
      parts[#parts + 1] = char
      byte = byte + #char
    end
    lines[y] = (table.concat(parts):gsub(" +$", ""))
  end
end

local function compact(layout, movement, elapsed, lines, marks)
  local dx, dy = movement(1, elapsed, layout.scale)
  local room = layout.height - (layout.hint and 2 or 0)
  local y = math.max(1, math.min(room, 1 + center(room, 1) + round(dy / 2)))
  local left = math.max(0, math.min(layout.width - layout.art_width, layout.left + dx))
  local parts = { string.rep(" ", left) }
  local byte, cell = left, 0
  local width = math.max(layout.art_width, 1)
  for _, char in ipairs(layout.chars) do
    local color = colors.at(cell / width, y, elapsed)
    marks[#marks + 1] = { y - 1, byte, byte + #char.text, color }
    parts[#parts + 1] = char.text
    byte = byte + #char.text
    cell = cell + char.cells
  end
  lines[y] = table.concat(parts)
end

function M.frame(layout, mode, elapsed)
  local lines, marks = {}, {}
  for y = 1, layout.height do
    lines[y] = ""
  end

  local draw = layout.glyphs and bitmap or compact
  draw(layout, M.movements[mode], elapsed, lines, marks)
  if layout.hint then
    local y = layout.height - 1
    local col = center(layout.width, #hint)
    lines[y] = string.rep(" ", col) .. hint
    marks[#marks + 1] = { y - 1, col, col + #hint, "MotionBannerHint" }
  end
  return lines, marks
end

return M
