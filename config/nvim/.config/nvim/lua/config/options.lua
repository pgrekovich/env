-- Options are automatically loaded before lazy.nvim startup
-- Default options that are always set: https://github.com/LazyVim/LazyVim/blob/main/lua/lazyvim/config/options.lua
-- Add any additional options here

-- Russian layout, fallback layer. autocmds.lua parks normal mode on the
-- U.S. layout outright; this sits underneath, for when `macism` is missing
-- or a key lands before the switch does. `langmap` translates Cyrillic input
-- back in normal, visual and operator-pending mode.
--
-- Positions follow the macOS "Russian" layout (the one enabled here), not
-- "Russian - PC": е sits on `t`, ё on the backslash key, х/ъ on `[`/`]`.
--
-- Only Cyrillic characters are listed. The Russian layout also puts `]` where
-- the backtick is, but mapping an ASCII key would rewrite that key on the
-- U.S. layout too - langmap applies whatever layout is actually in use.
--
-- Not covered: the command line (`:` gets you there, the `w` after it still
-- needs Latin), <leader> mappings (nvim matches mappings before langmap
-- runs), the argument of f/t/r (left alone on purpose - `fб` should find `б`
-- in Russian text), and $ ^ * & @, which the Russian layout cannot type.
vim.o.langmap = table.concat({
  [[ЙЦУКЕНГШЩЗХЪЁФЫВАПРОЛДЖЭЯЧСМИТЬБЮ№;QWERTYUIOP{}\|ASDFGHJKL:\"ZXCVBNM<>#]],
  [[йцукенгшщзхъёфывапролджэячсмитьбю;qwertyuiop[]\\asdfghjkl\;'zxcvbnm\,.]],
}, ",")

-- Neovide only; a terminal nvim ignores these.
-- The cursor animates by default: it slides to the new position and drags a
-- tail behind it. Both off, plus the insert/cmdline variants that are timed
-- separately, and the particle effects.
if vim.g.neovide then
  vim.g.neovide_cursor_animation_length = 0
  vim.g.neovide_cursor_short_animation_length = 0
  vim.g.neovide_cursor_trail_size = 0
  vim.g.neovide_cursor_animate_in_insert_mode = false
  vim.g.neovide_cursor_animate_command_line = false
  vim.g.neovide_cursor_vfx_mode = ""

  -- Match Ghostty. Without this Neovide falls back to its own default size,
  -- which reads noticeably smaller side by side. The family is spelled the way
  -- CoreText registers it - `ghostty +list-fonts` resolves Ghostty's shorter
  -- "JetBrainsMonoNL Nerd Font" to exactly this.
  vim.o.guifont = "JetBrainsMonoNL Nerd Font Mono:h16"
end
