-- Print buffers to stdout with ANSI colours, like `nvim` would show them.
-- Based on the cat mode of nvimpager, https://github.com/lucc/nvimpager
-- Copyright (c) 2017 Lucas Hoffmann, BSD-2-clause licence.
--
-- Unlike upstream (and lucc/nvimpager#98) this reads treesitter highlight
-- captures once per buffer, incl. injections (e.g. fenced code in markdown),
-- and only falls back to per-char synID() when there is no parser.

local api = vim.api
local M = {}

local cache = {}

local function rgb(n)
  return ("%d;%d;%d"):format(math.floor(n / 65536) % 256, math.floor(n / 256) % 256, n % 256)
end

--- Escape sequence for a highlight group; "@a.b.lang" falls back to "@a.b", "@a".
local function hl2ansi(name)
  if cache[name] then
    return cache[name]
  end
  local hl, n = {}, name
  while n and not next(hl) do
    hl = api.nvim_get_hl(0, { name = n, link = false })
    n = n:match("^(.+)%.[^.]+$")
  end
  local codes = { "0" }
  if hl.bold then table.insert(codes, "1") end
  if hl.italic then table.insert(codes, "3") end
  if hl.underline or hl.undercurl then table.insert(codes, "4") end
  if hl.reverse then table.insert(codes, "7") end
  if hl.fg then
    table.insert(codes, "38;2;" .. rgb(hl.fg))
  elseif hl.ctermfg then
    table.insert(codes, "38;5;" .. hl.ctermfg)
  end
  if hl.bg and name ~= "Normal" then
    table.insert(codes, "48;2;" .. rgb(hl.bg))
  end
  cache[name] = "\27[" .. table.concat(codes, ";") .. "m"
  return cache[name]
end

--- Treesitter highlight group per byte: grid[row][col] = { group, priority }.
--- shortcut: highest-priority capture wins per byte (nvim blends attributes of
--- overlapping captures), and conceal is ignored; fine for previews.
local function ts_grid(buf, lines)
  local ok, parser = pcall(vim.treesitter.get_parser, buf)
  if not ok or not parser then
    return nil
  end
  parser:parse(true)
  local grid = {}
  -- for_each_tree visits parents before injected children, so `>=` lets
  -- injections and later captures win ties, like nvim's highlighter.
  parser:for_each_tree(function(tree, ltree)
    local lang = ltree:lang()
    local query = vim.treesitter.query.get(lang, "highlights")
    if not query then
      return
    end
    for id, node, meta in query:iter_captures(tree:root(), buf, 0, -1) do
      local cap = query.captures[id]
      if cap ~= "spell" and cap ~= "nospell" and cap ~= "conceal" and cap:sub(1, 1) ~= "_" then
        local group = "@" .. cap .. "." .. lang
        local prio = tonumber(meta.priority or (meta[id] and meta[id].priority)) or 100
        local sr, sc, _, er, ec = unpack(vim.treesitter.get_range(node, buf, meta[id]))
        for row = sr, math.min(er, #lines - 1) do
          local r = grid[row] or {}
          grid[row] = r
          local last = row == er and ec or #lines[row + 1]
          for col = row == sr and sc or 0, last - 1 do
            if not r[col] or prio >= r[col][2] then
              r[col] = { group, prio }
            end
          end
        end
      end
    end
  end)
  return grid
end

local function has_escapes(buf, lines)
  local ft = vim.bo[buf].filetype
  return (ft == "" or ft == "text") and table.concat(lines, "\n", 1, math.min(#lines, 100)):find("\27%[") ~= nil
end

local function render(buf)
  local lines = api.nvim_buf_get_lines(buf, 0, -1, false)
  if #lines == 1 and lines[1] == "" then
    return
  end
  if has_escapes(buf, lines) then
    io.write(table.concat(lines, "\n"), "\n")
    return
  end
  local grid = ts_grid(buf, lines)
  if not grid then
    -- No parser: use legacy syntax (init.lua sets `syntax manual` in cat mode)
    vim.bo[buf].syntax = vim.bo[buf].filetype
  end
  local out = {}
  for row, line in ipairs(lines) do
    local g, last = grid and grid[row - 1], nil
    for col = 1, #line do
      local group
      if grid then
        group = g and g[col - 1] and g[col - 1][1] or "Normal"
      else
        group = vim.fn.synIDattr(vim.fn.synID(row, col, 1), "name")
        group = group ~= "" and group or "Normal"
      end
      local esc = hl2ansi(group)
      if esc ~= last then
        table.insert(out, esc)
        last = esc
      end
      table.insert(out, line:sub(col, col))
    end
    table.insert(out, "\27[0m\n")
  end
  io.write(table.concat(out))
end

--- Render every argument file (a file given twice prints twice, like cat), then quit.
function M.run()
  for i = 1, math.max(vim.fn.argc(), 1) do
    if i > 1 then
      vim.cmd("silent next")
    end
    render(api.nvim_get_current_buf())
  end
  vim.cmd("quitall!")
end

return M
