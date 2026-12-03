-- Options are automatically loaded before lazy.nvim startup
-- Default options that are always set: https://github.com/LazyVim/LazyVim/blob/main/lua/lazyvim/config/options.lua
-- Add any additional options here

-- Inside Rex, the Rex app you're looking at may be on another machine, so the
-- system clipboard here (pbcopy) is the wrong one. OSC 52 asks the terminal to
-- set its own machine's clipboard. Pasting reads Neovim's unnamed register:
-- terminals rarely answer OSC 52 reads, and Neovim would hang waiting. Paste
-- from your machine's clipboard with the terminal's paste key instead.
if vim.env.TERM_PROGRAM == "rex" then
  local osc52 = require("vim.ui.clipboard.osc52")
  local function paste()
    return { vim.fn.split(vim.fn.getreg(""), "\n"), vim.fn.getregtype("") }
  end
  vim.opt.clipboard = "unnamedplus"
  vim.g.clipboard = {
    name = "OSC 52 (Rex)",
    copy = { ["+"] = osc52.copy("+"), ["*"] = osc52.copy("*") },
    paste = { ["+"] = paste, ["*"] = paste },
  }
end
