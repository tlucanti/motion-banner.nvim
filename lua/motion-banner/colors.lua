local M = {}

local samples = 72
local shades = { -0.15, -0.08, 0, 0.21, 0.46 }
local cube = { 0, 95, 135, 175, 215, 255 }
local groups = {}

local function mix(a, b, weight)
  return math.floor(a + (b - a) * weight + 0.5)
end

local function cube_level(value)
  for i = 1, #cube - 1 do
    if value < (cube[i] + cube[i + 1]) / 2 then
      return i - 1
    end
  end
  return 5
end

local function cterm(r, g, b)
  return 16 + 36 * cube_level(r) + 6 * cube_level(g) + cube_level(b)
end

function M.define(namespace, palette)
  local set = vim.api.nvim_set_hl
  set(namespace, "NormalFloat", { bg = "#101522", ctermbg = 233 })
  set(namespace, "FloatBorder", { fg = "#425675", bg = "#101522", ctermfg = 60, ctermbg = 233 })
  set(namespace, "MotionBannerHint", { fg = "#8b9bb4", ctermfg = 247 })

  local stops = {}
  for i, hex in ipairs(palette) do
    stops[i] = { tonumber(hex:sub(2, 3), 16), tonumber(hex:sub(4, 5), 16), tonumber(hex:sub(6, 7), 16) }
  end

  for sample = 0, samples - 1 do
    local position = sample / samples * #stops
    local index = math.floor(position)
    local a, b = stops[index + 1], stops[(index + 1) % #stops + 1]
    local blend = position - index
    local r, g, blue = mix(a[1], b[1], blend), mix(a[2], b[2], blend), mix(a[3], b[3], blend)
    groups[sample + 1] = {}

    for level, shade in ipairs(shades) do
      local target = shade < 0 and 0 or 255
      local weight = math.abs(shade)
      local sr, sg, sb = mix(r, target, weight), mix(g, target, weight), mix(blue, target, weight)
      local name = ("MotionBannerColor%02d_%d"):format(sample, level)
      set(namespace, name, { fg = ("#%02x%02x%02x"):format(sr, sg, sb), ctermfg = cterm(sr, sg, sb) })
      groups[sample + 1][level] = name
    end
  end
end

function M.at(x, y, elapsed)
  local phase = (x - 0.045 * y - 0.32 * elapsed) % 1
  local distance = math.abs((x + 0.055 * y - 0.68 * elapsed + 0.72) % 1 - 0.5)
  local shine = math.max(0, 1 - distance * 6)
  local level = math.min(#shades, 1 + math.floor(shine * #shades))
  return groups[1 + math.floor(phase * samples) % samples][level]
end

return M
