-- Cite from CryptoBib without putting it in the completion path.
--
-- A paper lists only abbrev3 and a small refs.bib in \bibliography, so VimTeX completes citations
-- from refs.bib alone.  M.pick() searches all of CryptoBib (https://github.com/cryptobib/export,
-- cloned at g:cryptobib_dir, default ~/work/cryptobib) with fzf-lua.  <CR> inserts the selected
-- keys (<Tab> marks several): inside \cite{...} they join the key list, elsewhere they are wrapped
-- in \cite{}.  Each entry that refs.bib (in the VimTeX project root, or b:cryptobib_target) does not
-- hold yet is copied there verbatim; CryptoBib's entries need the @string macros of its abbrev3.bib.
-- The search index (scripts/cryptobib_index.py) is rebuilt in the background whenever crypto.bib
-- changes, e.g. after `git -C ~/work/cryptobib pull`.
--
-- In a Quarto page the keys go in as pandoc citations: [@a; @b], or joined to the [@…] group the
-- cursor is in.  The entries go to the page's bibliography (lua/quarto_refs.lua finds it from
-- _quarto.yml or the front matter), with their macros expanded from abbrev3.bib: pandoc reads each
-- .bib on its own, so an entry must not need another file's @string.  The first one copied there
-- starts a `% ---- CryptoBib` section that names the source.

local M = {}

local function quarto()
  return vim.bo.filetype == 'quarto'
end

local function bib_path()
  return vim.fs.normalize(vim.g.cryptobib_dir or '~/work/cryptobib') .. '/crypto.bib'
end

local function index_path()
  return vim.fn.stdpath 'cache' .. '/cryptobib/index.tsv'
end

local function mtime(path)
  local stat = vim.uv.fs_stat(path)
  return stat and stat.mtime.sec
end

-- Runs `callback` once the index is at least as new as crypto.bib, rebuilding it first if not.
local function with_index(callback)
  local bib, index = bib_path(), index_path()
  local bib_time = mtime(bib)
  if not bib_time then
    vim.notify('CryptoBib: no ' .. bib .. ' (set g:cryptobib_dir)', vim.log.levels.ERROR)
    return
  end
  if (mtime(index) or -1) >= bib_time then
    return callback()
  end
  vim.fn.mkdir(vim.fs.dirname(index), 'p')
  vim.notify 'CryptoBib: indexing crypto.bib'
  local script = vim.fn.stdpath 'config' .. '/scripts/cryptobib_index.py'
  vim.system({ 'python3', '-I', script, bib, index }, { text = true }, function(result)
    vim.schedule(function()
      if result.code ~= 0 then
        vim.notify('CryptoBib: indexing failed\n' .. (result.stderr or ''), vim.log.levels.ERROR)
      else
        callback()
      end
    end)
  end)
end

local function read_entry(start, length)
  local file = assert(io.open(bib_path(), 'rb'))
  file:seek('set', start - 1)
  local entry = file:read(length)
  file:close()
  return entry
end

-- The refs.bib that receives copied entries.
function M.refs_path()
  if vim.b.cryptobib_target then
    return vim.fs.normalize(vim.b.cryptobib_target)
  end
  if quarto() then
    local bib = require('quarto_refs').bibliographies(vim.api.nvim_buf_get_name(0))[1]
    if bib then
      return bib
    end
  end
  local root = vim.b.vimtex and vim.b.vimtex.root or vim.fn.expand '%:p:h'
  return root .. '/refs.bib'
end

local macro_cache -- { path, mtime, macros }

-- The @string macros of CryptoBib's abbrev3.bib (or g:cryptobib_abbrev), by lowercase name, with
-- their `#` concatenations resolved.
function M.macros()
  local path = vim.fs.normalize(vim.g.cryptobib_dir or '~/work/cryptobib') .. '/' .. (vim.g.cryptobib_abbrev or 'abbrev3') .. '.bib'
  local time = mtime(path)
  if macro_cache and macro_cache.path == path and macro_cache.mtime == time then
    return macro_cache.macros
  end
  local file = io.open(path, 'rb')
  if not file then
    return {}
  end
  local text = file:read 'a'
  file:close()
  local bib_value = require('quarto_refs').bib_value
  local raw = {}
  for name, value_pos in text:gmatch '@[Ss][Tt][Rr][Ii][Nn][Gg]%s*{%s*([^%s=]+)%s*=()' do
    raw[name:lower()] = bib_value(text, value_pos)
  end
  local macros = {}
  local function resolve(name, depth)
    if macros[name] or not raw[name] or depth > 20 then
      return macros[name]
    end
    local out = {}
    for _, part in ipairs(raw[name]) do
      out[#out + 1] = part.kind == 'macro' and (resolve(part.text:lower(), depth + 1) or '') or part.text
    end
    macros[name] = table.concat(out)
    return macros[name]
  end
  for name in pairs(raw) do
    resolve(name, 0)
  end
  macro_cache = { path = path, mtime = time, macros = macros }
  return macros
end

-- `entry` (one CryptoBib entry, as text) with every field value that uses a macro replaced by its
-- text in braces; a field that expands to nothing is dropped.  BibTeX's month names stay.
function M.expand_macros(entry, macros)
  local bib_value = require('quarto_refs').bib_value
  local months = { jan = 1, feb = 1, mar = 1, apr = 1, may = 1, jun = 1, jul = 1, aug = 1, sep = 1, oct = 1, nov = 1, dec = 1 }
  local edits = {}
  local pos = entry:match '^@%a+%s*{[^,]*,()'
  while pos do
    local line_start, value_pos = entry:match('^%s*()[%w_%-:%.]+%s*=%s*()', pos)
    if not line_start then
      break
    end
    local parts, after = bib_value(entry, value_pos)
    local uses_macro = false
    local out = {}
    for _, part in ipairs(parts) do
      if part.kind == 'macro' and not (months[part.text:lower()] and #parts == 1) then
        uses_macro = true
        out[#out + 1] = macros[part.text:lower()] or part.text
      else
        out[#out + 1] = part.text
      end
    end
    if uses_macro then
      local text = vim.trim(table.concat(out))
      if text == '' then
        -- the whole line, from its indentation through the comma after the value
        local bol = entry:sub(1, line_start - 1):match '.*\n()' or line_start
        local eol = entry:match('^%s*,?[ \t]*\n?()', after)
        edits[#edits + 1] = { bol, eol - 1, '' }
      else
        edits[#edits + 1] = { value_pos, after - 1, '{' .. text .. '}' }
      end
    end
    pos = entry:match('^%s*,()', after)
  end
  for k = #edits, 1, -1 do
    local e = edits[k]
    entry = entry:sub(1, e[1] - 1) .. e[3] .. entry:sub(e[2] + 1)
  end
  return entry
end

-- The comment that starts the CryptoBib section of a Quarto project's bibliography.
local function section_header()
  local dir = vim.fs.normalize(vim.g.cryptobib_dir or '~/work/cryptobib')
  local date = vim.trim(vim.fn.system { 'git', '-C', dir, 'log', '-1', '--format=%cs' })
  local export = vim.v.shell_error == 0 and date:match '^%d+%-%d+%-%d+$' and (' (export of ' .. date .. ')') or ''
  return ('%% ---- CryptoBib: copied from crypto.bib%s, https://cryptobib.di.ens.fr, by the Neovim\n'):format(export)
    .. ('%% CryptoBib picker; the @string macros of its %s.bib expanded\n'):format(vim.g.cryptobib_abbrev or 'abbrev3')
end

-- Appends to `refs` each item ({ key, start, length }) it does not hold yet; returns their keys.
-- With `opts.expand`, the entries' macros are expanded, under a `% ---- CryptoBib` section comment.
function M.copy_entries(refs, items, opts)
  opts = opts or {}
  local file = io.open(refs, 'r')
  if not file then
    vim.notify('CryptoBib: no ' .. refs .. ', so only the keys were inserted', vim.log.levels.WARN)
    return {}
  end
  local held = file:read 'a'
  file:close()
  local added = {}
  local out = assert(io.open(refs, 'a'))
  for _, item in ipairs(items) do
    if not held:find('{' .. item.key .. ',', 1, true) then
      local entry = read_entry(item.start, item.length)
      if opts.expand then
        if not held:find '\n%% %-%-%-%- CryptoBib' and #added == 0 then
          out:write('\n', section_header())
        end
        entry = M.expand_macros(entry, M.macros())
      end
      out:write('\n', entry, '\n')
      added[#added + 1] = item.key
    end
  end
  out:close()
  return added
end

-- Whether `before`, the text left of the cursor, ends inside the key list of a \cite-like command
-- (\cite, \citep, \Cite, \parencite, ... with up to two optional arguments).
local function in_cite(before)
  local open = before:match '.*(){[^}]*$'
  if not open then
    return false
  end
  local head = before:sub(1, open - 1)
  local cmd = '\\%a*[Cc]ite%a*%*?%s*'
  return (head:match(cmd .. '$') or head:match(cmd .. '%b[]%s*$') or head:match(cmd .. '%b[]%s*%b[]%s*$')) ~= nil
end

-- The pandoc citation `keys` for the text `before` the cursor: `key` right after an `@`, `@a; @b`
-- right after a `[` or inside a [@…] group (with a `; ` first if needed), else `[@a; @b]`.
local function pandoc_cite(before, keys)
  local list = table.concat(keys, '; @')
  if before:match '@$' then
    return list
  end
  local group = before:match '%[([^%]]*)$'
  if group and (group == '' or group:find('@', 1, true)) then
    return (group:match '^%s*$' and '' or before:match ';%s*$' and '' or '; ') .. '@' .. list
  end
  return '[@' .. list .. ']'
end

-- `line` with `keys` inserted at the cursor, and the 0-based column of the last inserted byte.
-- `col` is fzf-lua's: the cursor's byte column plus one.  In insert mode the keys go before that
-- byte, in normal mode after it, as `a` would put them.  With `pandoc`, as pandoc citations.
function M.insert_keys(line, col, keys, insert_mode, pandoc)
  local cut = insert_mode and col - 1 or math.min(col, #line)
  local before, after = line:sub(1, cut), line:sub(cut + 1)
  local list = table.concat(keys, ',')
  local text
  if pandoc then
    text = pandoc_cite(before, keys)
  elseif in_cite(before) then
    text = (before:match '[{,]%s*$' and '' or ',') .. list
  else
    text = '\\cite{' .. list .. '}'
  end
  return before .. text .. after, #before + #text - 1
end

function M.pick()
  local refs = M.refs_path()
  local pandoc = quarto()
  with_index(function()
    require('fzf-lua').fzf_exec('cat ' .. vim.fn.shellescape(index_path()), {
      prompt = 'CryptoBib> ',
      fzf_opts = {
        ['--delimiter'] = '\t',
        ['--with-nth'] = '1..4',
        ['--multi'] = true,
        ['--tiebreak'] = 'index', -- the index lists the newest papers first
        ['--no-hscroll'] = true, -- keep the key column in view when the match is in a long title
        ['--preview'] = 'tail -c +{5} ' .. vim.fn.shellescape(bib_path()) .. ' | head -c {6}',
        ['--preview-window'] = 'down,40%,wrap',
      },
      complete = function(selected, opts, line, col)
        local items = {}
        for _, entry in ipairs(selected) do
          local key, start, length = entry:match '^([^\t]+)\t.*\t(%d+)\t(%d+)$'
          items[#items + 1] = { key = key, start = tonumber(start), length = tonumber(length) }
        end
        local added = M.copy_entries(refs, items, { expand = pandoc })
        if #added > 0 then
          vim.notify('CryptoBib: added ' .. table.concat(added, ', ') .. ' to ' .. vim.fn.fnamemodify(refs, ':~:.'))
          vim.cmd.checktime()
        end
        local keys = vim.tbl_map(function(item)
          return item.key
        end, items)
        return M.insert_keys(line, col, keys, opts.__CTX.mode:sub(1, 1) == 'i', pandoc)
      end,
    })
  end)
end

return M
