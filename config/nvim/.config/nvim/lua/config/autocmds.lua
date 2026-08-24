-- Autocmds are automatically loaded on the VeryLazy event
-- Default autocmds that are always set: https://github.com/LazyVim/LazyVim/blob/main/lua/lazyvim/config/autocmds.lua
--
-- Add any additional autocmds here
-- with `vim.api.nvim_create_autocmd`
--
-- Or remove existing autocmds by their group name (which is prefixed with `lazyvim_` for the defaults)
-- e.g. vim.api.nvim_del_augroup_by_name("lazyvim_wrap_spell")

-- Turn off paste mode when leaving insert
vim.api.nvim_create_autocmd("InsertLeave", {
  pattern = "*",
  command = "set nopaste",
})

-- Fix conceallevel fro json files
vim.api.nvim_create_autocmd("FileType", {
  pattern = { "json", "jsonc" },
  callback = function()
    vim.wo.spell = false
    vim.cmd("setlocal conceallevel=0")
  end,
})

-- Disable autoformat and diagnostics for .env files
local group = vim.api.nvim_create_augroup("__env", { clear = true })
vim.api.nvim_create_autocmd("BufEnter", {
  pattern = ".env*",
  group = group,
  callback = function(args)
    vim.b.autoformat = false
    vim.diagnostic.enable(false, { bufnr = args.buf })
  end,
})

-- Disable diagnostics in markdown files
vim.api.nvim_create_autocmd("FileType", {
  pattern = "markdown",
  callback = function(args)
    vim.diagnostic.enable(false, { bufnr = args.buf })
  end,
})

-- Keep normal mode on an ASCII layout. `langmap` in options.lua handles the
-- built-in commands, but not <leader> mappings or the command line, so the
-- input source itself follows the mode: switched to U.S. on the way out of
-- insert, switched back to whatever you were typing in on the way in.
--
-- Latin layouts are left alone. Polish Pro types every vim command as it is,
-- so flipping it would only cost a menu-bar flicker and two subprocesses.
--
-- Needs `macism` on PATH (a brew in darwin/configuration.nix); without it
-- langmap alone is still in force, so this degrades rather than breaks.
local macism = vim.fn.exepath("macism")
if macism ~= "" then
  local ascii = "com.apple.keylayout.US"
  local latin = {
    [ascii] = true,
    ["com.apple.keylayout.PolishPro"] = true,
  }
  local restore = nil

  -- Both calls are async: reading the current source spawns a process, and
  -- InsertLeave is on the hot path of every edit.
  local function to_ascii()
    if vim.startswith(vim.fn.mode(), "i") then
      return
    end
    vim.system({ macism }, { text = true }, function(out)
      local current = vim.trim(out.stdout or "")
      if current == "" or latin[current] then
        return
      end
      restore = current
      vim.system({ macism, ascii })
    end)
  end

  local input_source = vim.api.nvim_create_augroup("__input_source", { clear = true })

  -- FocusGained too: typing Russian in another app and coming back should
  -- not leave normal mode Cyrillic.
  vim.api.nvim_create_autocmd({ "InsertLeave", "FocusGained" }, {
    group = input_source,
    callback = to_ascii,
  })

  vim.api.nvim_create_autocmd("InsertEnter", {
    group = input_source,
    callback = function()
      if restore then
        vim.system({ macism, restore })
      end
    end,
  })

  -- This file runs on VeryLazy, which is already past VimEnter, so the
  -- startup pass is a plain call rather than an autocmd.
  to_ascii()
end
