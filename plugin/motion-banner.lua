if vim.g.loaded_motion_banner then
  return
end
vim.g.loaded_motion_banner = true

require("motion-banner")._register()
