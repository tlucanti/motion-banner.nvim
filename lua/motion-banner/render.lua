local colors = require("motion-banner.colors")
local font = require("motion-banner.font")

local M = {}
local gap = 3
local lift = 3
local drift = 3
local blocks = { "▀", "▄", "█" }
local hint = "Press any key to dismiss"

local function round(value)
  return math.floor(value + 0.5)
end

M.movements = {
  wave = {
    column = function(x, time)
      return round(lift * math.sin(time * 3.8 - x * 0.23))
    end,
  },
  bounce = {
    column = function(x, time)
      local phase = (time / 1.45 - x * 0.045) % 1
      local jump = math.min(phase / 0.62, 1)
      return -round(lift * 4 * jump * (1 - jump))
    end,
  },
  sway = {
    column = function(x, time)
      return round(math.sin(time * 3.1 - x * 0.22))
    end,
    row = function(y, time)
      return round(drift * math.sin(time * 3.1 - y * 0.52))
    end,
  },
  still = {},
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

function M.layout(title, width, room, centered)
  if width < 1 or room < 1 then
    return nil
  end

  local layout = {}
  if title.glyphs and vim.fn.strdisplaywidth(blocks[3]) == 1 then
    for scale = 2, 1, -1 do
      local art_width = (#title.glyphs * (font.width + gap) - gap) * scale
      local art_height = math.ceil((font.height * scale + 2 * lift) / 2)
      if art_width + 2 * drift <= width and art_height <= room then
        layout.scale = scale
        layout.art_width = art_width
        layout.art_height = art_height
        layout.glyphs = title.glyphs
        break
      end
    end
  end

  if not layout.glyphs then
    local text_room = width >= 8 and width - 4 or width
    layout.chars, layout.art_width = compact_title(title.text, text_room)
    layout.art_height = 1
  end

  layout.hint = width >= #hint + 4 and room >= layout.art_height + 2
  local height = layout.art_height + (layout.hint and 2 or 0)
  layout.width = width
  layout.height = centered and room or height
  layout.inset = center(layout.height, height)
  layout.left = center(width, layout.art_width)
  return layout
end

local function append(line, text, color)
  local last = line[#line]
  if last and last[2] == color then
    last[1] = last[1] .. text
  else
    line[#line + 1] = { text, color }
  end
end

local function bitmap(layout, movement, elapsed, lines)
  local grid, offsets = {}, {}
  for y = 1, layout.art_height do
    grid[y] = {}
  end

  local scale = layout.scale
  if movement.column then
    for x = 0, layout.art_width - 1 do
      offsets[x] = movement.column(x / scale, elapsed)
    end
  end

  local shifts = {}
  if movement.row then
    for y = 0, 2 * layout.art_height - 1 do
      shifts[y] = movement.row((y - lift) / scale, elapsed)
    end
  end

  -- Shift bitmap columns first, then shear the resulting half-cell rows.
  for index, glyph in ipairs(layout.glyphs) do
    local left = (index - 1) * (font.width + gap) * scale
    for _, pixel in ipairs(glyph) do
      local x = left + pixel[1] * scale
      local y = lift + pixel[2] * scale
      for sx = x, x + scale - 1 do
        local top = y + (offsets[sx] or 0)
        for sy = top, top + scale - 1 do
          local row = grid[math.floor(sy / 2) + 1]
          local col = layout.left + sx + (shifts[sy] or 0)
          row[col] = (row[col] or 0) + sy % 2 + 1
        end
      end
    end
  end

  for y, row in ipairs(grid) do
    local line = {}
    local x_start = layout.left - drift
    local x_end = layout.left + layout.art_width + drift - 1
    append(line, string.rep(" ", x_start))
    for x = x_start, x_end do
      local mask = row[x]
      if mask then
        local color = colors.at((x - layout.left) / layout.art_width, y, elapsed)
        append(line, blocks[mask], color)
      else
        append(line, " ")
      end
    end
    lines[layout.inset + y] = line
  end
end

local function compact(layout, elapsed, lines)
  local line = { { string.rep(" ", layout.left) } }
  local cell = 0
  local width = math.max(layout.art_width, 1)
  for _, char in ipairs(layout.chars) do
    append(line, char.text, colors.at(cell / width, 1, elapsed))
    cell = cell + char.cells
  end
  lines[layout.inset + 1] = line
end

function M.frame(layout, mode, elapsed)
  local lines = {}
  for y = 1, layout.height do
    lines[y] = { { " " } }
  end

  if layout.glyphs then
    bitmap(layout, M.movements[mode], elapsed, lines)
  else
    compact(layout, elapsed, lines)
  end

  if layout.hint then
    local y = layout.inset + layout.art_height + 2
    lines[y] = { { string.rep(" ", center(layout.width, #hint)) }, { hint, "MotionBannerHint" } }
  end
  return lines
end

return M
