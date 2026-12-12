-- Config for ~/bin/nvimpager (NVIM_APPNAME=nvimpager).
-- Mirrors the real nvim config (~/.config/nvim) by reusing its options,
-- colorscheme file and vim.pack-installed plugins/parsers.

for _, p in ipairs({ "gzip", "matchit", "matchparen", "netrwPlugin", "tarPlugin", "tohtml", "tutor", "zipPlugin" }) do
  vim.g["loaded_" .. p] = 1
end

local cat_mode = vim.tbl_contains(vim.v.argv, "--headless")

-- Real nvim's data dir: pack/core/opt (plugins), parser/ and queries/ (treesitter)
local site = vim.fn.expand("~/.local/share/nvim/site")
vim.opt.packpath:prepend(site)
vim.opt.rtp:prepend(site)

-- Shared options, filetype rules and treesitter language registrations
pcall(dofile, vim.fn.expand("~/.config/nvim/lua/options.lua"))
vim.opt.undofile = false
vim.opt.shada = ""

-- Source the real colorscheme file; make its vim.pack.add load real nvim's
-- installed copy instead of prompting to clone a second one.
vim.pack.add = function(specs)
  for _, s in ipairs(specs) do
    pcall(vim.cmd.packadd, vim.fs.basename(s.src or s))
  end
end
pcall(dofile, vim.fn.expand("~/.config/nvim/plugin/00-colorscheme.lua"))

if cat_mode then
  -- lua/nvimpager/cat.lua parses treesitter itself; ftplugins and legacy
  -- syntax would only add startup time (syntax is set on demand as fallback).
  vim.cmd("filetype plugin indent off")
  vim.cmd("syntax manual")
  return
end

-- Real config's plugin files, same keymaps and setup as nvim. Its lua/ goes on
-- package.path, not rtp, which would source the whole plugin/ dir.
package.path = vim.fn.expand("~/.config/nvim/lua/?.lua;") .. package.path
for _, f in ipairs({ "render-markdown.nvim", "todo-comments.nvim", "hlchunk.nvim" }) do
  pcall(dofile, vim.fn.expand("~/.config/nvim/plugin/" .. f .. ".lua"))
end

vim.opt.laststatus = 3
vim.opt.statusline = "%#Comment# %f%=nvimpager · q quit · %l/%L "

vim.api.nvim_create_autocmd("FileType", {
  callback = function(args)
    local lang = vim.treesitter.language.get_lang(args.match) or args.match
    if vim.treesitter.language.add(lang) then
      vim.treesitter.start(args.buf, lang)
    end
  end,
})

-- Input with ANSI colours (e.g. `git log --color | nvimpager`): show it in a terminal buffer
vim.api.nvim_create_autocmd("VimEnter", {
  callback = function()
    local lines = vim.api.nvim_buf_get_lines(0, 0, -1, false)
    if vim.bo.filetype ~= "" or not table.concat(lines, "\n", 1, math.min(#lines, 100)):find("\27%[") then
      return
    end
    local buf = vim.api.nvim_create_buf(false, true)
    vim.api.nvim_win_set_buf(0, buf)
    vim.api.nvim_chan_send(vim.api.nvim_open_term(buf, {}), table.concat(lines, "\r\n"))
    vim.schedule(function()
      vim.cmd("normal! gg")
    end)
  end,
})

vim.keymap.set({ "n", "x" }, "q", "<cmd>quitall!<cr>")
vim.keymap.set("n", "<Space>", "<PageDown>")
vim.keymap.set("n", "<S-Space>", "<PageUp>")
