local api = vim.api
local uv = vim.uv
local colors = require("motion-banner.colors")
local render = require("motion-banner.render")

local M = {}
local namespace = api.nvim_create_namespace("motion-banner")
local frame_ms = 25
local defaults = {
  title = "NVIM",
  palette = {
    "#ff5470", "#ff963d", "#ffdb58", "#62e68d",
    "#53e0dc", "#59a5ff", "#9d83ff", "#ef77d5",
  },
  movement = "wave",
  startup = true,
}

local settings = defaults
local active

function M.close()
  local banner = active
  if not banner then
    return
  end
  active = nil

  vim.on_key(nil, namespace)
  api.nvim_del_augroup_by_id(banner.events)
  banner.timer:stop()
  banner.timer:close()
  if banner.mark and api.nvim_buf_is_valid(banner.buf) then
    api.nvim_buf_del_extmark(banner.buf, namespace, banner.mark)
  end
end

function M.setup(options)
  if options == nil then
    options = {}
  end
  if type(options) ~= "table" then
    error("motion-banner: setup expects a table", 2)
  end
  for key in pairs(options) do
    if defaults[key] == nil then
      error(("motion-banner: unknown option %q"):format(tostring(key)), 2)
    end
  end

  local config = vim.tbl_extend("force", defaults, options)
  if type(config.title) ~= "string" or not config.title:find("%S") or config.title:find("%c") then
    error("motion-banner: title must be a non-empty, single-line string without control characters", 2)
  end
  if not vim.islist(config.palette) or #config.palette == 0 then
    error("motion-banner: palette must be a non-empty list of #RRGGBB colors", 2)
  end
  for _, color in ipairs(config.palette) do
    if type(color) ~= "string" or not color:match("^#%x%x%x%x%x%x$") then
      error("motion-banner: palette colors must use #RRGGBB", 2)
    end
  end
  if not render.movements[config.movement] then
    error("motion-banner: movement must be wave, bounce, sway, or still", 2)
  end
  if type(config.startup) ~= "boolean" then
    error("motion-banner: startup must be a boolean", 2)
  end

  config.palette = vim.deepcopy(config.palette)
  M.close()
  settings = config
end

local function fit(banner)
  local width = api.nvim_win_get_width(banner.win)
  local height = api.nvim_win_get_height(banner.win)
  local cursor_row = vim.fn.winline()
  local above, below = cursor_row - 1, height - cursor_row
  banner.above = not banner.centered and above > below
  banner.layout = render.layout(banner.title, width, banner.above and above or below, banner.centered)
  return banner.layout
end

local function paint(banner)
  local elapsed = (uv.hrtime() - banner.started) / 1e9
  banner.mark = api.nvim_buf_set_extmark(banner.buf, namespace, banner.row, 0, {
    id = banner.mark,
    virt_lines = render.frame(banner.layout, banner.movement, elapsed),
    virt_lines_above = banner.above,
    virt_lines_leftcol = true,
    undo_restore = false,
    strict = false,
  })
end

local function watch(banner)
  local function dismiss()
    if banner.closing then
      return
    end
    banner.closing = true

    -- Input callbacks run before the key is handled and can run under textlock.
    vim.schedule(function()
      if active == banner then
        M.close()
      end
    end)
  end

  local group = banner.events
  vim.on_key(function(_, typed)
    if typed ~= "" then
      dismiss()
    end
  end, namespace)
  api.nvim_create_autocmd({ "BufLeave", "WinLeave", "InsertEnter", "CmdlineEnter", "TextChanged" }, {
    group = group,
    callback = dismiss,
  })
  api.nvim_create_autocmd("WinClosed", {
    group = group,
    pattern = tostring(banner.win),
    callback = dismiss,
  })
  api.nvim_create_autocmd("BufWipeout", {
    group = group,
    buffer = banner.buf,
    callback = dismiss,
  })
  api.nvim_create_autocmd("VimLeavePre", { group = group, callback = M.close })
  api.nvim_create_autocmd({ "VimResized", "WinResized" }, {
    group = group,
    callback = function()
      vim.schedule(function()
        if active ~= banner or banner.closing then
          return
        end
        if api.nvim_get_current_win() ~= banner.win or not fit(banner) then
          M.close()
          return
        end
        paint(banner)
      end)
    end,
  })
end

local function blank_buffer(buf)
  return api.nvim_buf_get_name(buf) == ""
    and vim.bo[buf].buftype == ""
    and vim.bo[buf].filetype == ""
    and not vim.bo[buf].modified
    and api.nvim_buf_line_count(buf) == 1
    and api.nvim_buf_get_lines(buf, 0, 1, false)[1] == ""
end

function M.show()
  M.close()

  local win = api.nvim_get_current_win()
  local buf = api.nvim_get_current_buf()
  local banner = {
    buf = buf,
    win = win,
    row = math.max(0, api.nvim_win_get_cursor(win)[1] - 1),
    title = render.prepare(settings.title),
    movement = settings.movement,
    centered = blank_buffer(buf),
  }
  if not fit(banner) then
    return
  end

  colors.define(settings.palette)
  banner.events = api.nvim_create_augroup("MotionBannerWindow", { clear = true })
  banner.timer = assert(uv.new_timer())
  banner.started = uv.hrtime()

  active = banner
  paint(banner)
  watch(banner)

  -- Rearm after the redraw so a busy editor never builds up a frame backlog.
  local next_frame
  next_frame = vim.schedule_wrap(function()
    if active ~= banner or banner.closing then
      return
    end
    if api.nvim_get_current_win() ~= win or api.nvim_get_current_buf() ~= buf then
      M.close()
      return
    end
    paint(banner)
    banner.timer:start(frame_ms, 0, next_frame)
  end)
  banner.timer:start(frame_ms, 0, next_frame)
  return win
end

local function empty_editor()
  if vim.fn.argc(-1) ~= 0 or vim.v.this_session ~= "" or api.nvim_get_mode().mode ~= "n" then
    return false
  end
  if #api.nvim_list_tabpages() ~= 1 or #api.nvim_tabpage_list_wins(0) ~= 1 then
    return false
  end
  return blank_buffer(api.nvim_get_current_buf())
end

function M._register()
  api.nvim_create_user_command("MotionBanner", function()
    M.show()
  end, { desc = "Show the animated Motion Banner" })

  local group = api.nvim_create_augroup("MotionBannerStartup", { clear = true })
  local stdin, checked, held_intro = false, false, false
  api.nvim_create_autocmd("StdinReadPre", {
    group = group,
    once = true,
    callback = function()
      stdin = true
    end,
  })

  local function eligible()
    return settings.startup and not stdin and not active and empty_editor()
  end

  api.nvim_create_autocmd({ "VimEnter", "UIEnter" }, {
    group = group,
    callback = function()
      if checked or vim.v.vim_did_enter == 0 or #api.nvim_list_uis() == 0 then
        return
      end

      -- The native intro draws directly on the first screen update.
      if eligible() and not vim.o.shortmess:find("I", 1, true) then
        vim.opt.shortmess:append("I")
        held_intro = true
      end
      vim.schedule(function()
        if checked then
          return
        end
        checked = true
        -- Other startup handlers may have opened a file or a dashboard.
        if eligible() and M.show() then
          vim.cmd.redraw({ bang = true })
        end
        if held_intro then
          vim.opt.shortmess:remove("I")
        end
      end)
    end,
  })
end

return M
