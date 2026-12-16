![animation.gif](./img/animation.gif)

# motion-banner.nvim

Motion Banner replaces the built-in intro with a shimmering pixel-art title in the startup buffer. Press any key to dismiss the banner and continue editing. Run `:MotionBanner` to show it again.

## Installation

Requires Neovim 0.10 or later. Load the plugin during startup. For a local checkout, put this near the top of your `init.lua`.

```lua
vim.opt.runtimepath:prepend("/home/tlucanti/pet/motion-banner.nvim")
```

Or these lines to Lazy plugins list
```lua
  {
    'tlucanti/motion-banner.nvim',
    lazy = false,
    main = 'motion-banner',
    opts = {
      movement = "wave",
    },
  },
```

## Settings

The plugin works without setup. To customize it, add `setup()` after the plugin is on your runtime path. This example shows the defaults.

```lua
require("motion-banner").setup({
  title = "NVIM",
  palette = {
    "#ff5470", "#ff963d", "#ffdb58", "#62e68d",
    "#53e0dc", "#59a5ff", "#9d83ff", "#ef77d5",
  },
  movement = "wave",
  startup = true,
})
```

| Movement | Effect |
| --- | --- |
| `wave` | Pixel columns roll vertically across the title. |
| `bounce` | Pixel columns hop in quick succession. |
| `sway` | Half-cell rows slide sideways as a gentle ripple passes through the columns. |
| `still` | The title stays in place while its colors shimmer. |

The palette cycles through one or more `#RRGGBB` colors. Long titles and characters outside the pixel font use compact text with color shimmer. Set `startup = false` to open the banner only on demand. Lua callers can use `require("motion-banner").show()` and `require("motion-banner").close()`.
