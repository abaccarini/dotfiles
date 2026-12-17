-- Citations and cross-references for Quarto, as texlab and VimTeX give them for LaTeX.
--
-- A small language server that runs inside Neovim (no process, no install), started for every
-- `quarto` buffer by after/ftplugin/quarto.lua.  It reads the whole Quarto project (the directory
-- with _quarto.yml) and its bibliography, so the usual LSP keys work on labels and citations:
--
--   completion   after `@` (and in `[@a; @…]`): the bibliography's keys, with authors, year and
--                title in the menu, and the project's labels (sec-, fig-, tbl-, eq-, thm-, …);
--                what is typed is matched against the key, the authors' last names and the
--                title, as VimTeX does.  After `](#`, `](page.qmd#` or `](page`: the pages and
--                ids a link can point to, matched anywhere in them
--   <leader>rn   rename the label or citation key under the cursor (on its `{#sec-…}`, an
--                `@sec-…`, or a `page.qmd#sec-…` link) in every file of the project, the .bib
--                and _quarto.yml included; the changes are listed in the quickfix list, unsaved
--   gd, gr, K    definition, references and hover for the label or key under the cursor
--   <leader>js   the labels of this page; <leader>ps the labels of the whole project
--   diagnostics  `@…` keys that are not in the bibliography, `@sec-…` labels that are not on
--                this page, and links to ids that the target page does not define
--
-- A website renders each page on its own: `@sec-x` resolves only on the page that defines
-- sec-x, and other pages link to it as `[text](page.qmd#sec-x)`.  So after `@`, a label of another
-- page completes to such a link (titled by its heading), unless the project is a book
-- (`project: type: book`), whose cross-references reach across chapters.  An id belongs to its
-- page: renaming page A's sec-x leaves page B's own sec-x and its uses alone.
--
-- The labels are the ids in `{#id …}` attributes (headings, divs, images, tables, `$$ … $$ {#eq-…}`)
-- and code-cell `#| label:` options, outside code and math.  The project's pages are the .qmd, .md
-- and .Rmd files under the root, except README files and those in or under a name starting with
-- `.` or `_` (Quarto does not render them); a `project: render:` list in _quarto.yml narrows the
-- extensions to the ones it names.  Open buffers are read as they are, the other files from disk.
-- The bibliography is `bibliography:` in _quarto.yml, the _metadata.yml files on the way to the
-- page, and the page's front matter.

local M = {}

-- Identifier prefixes that Quarto turns into numbered cross-references.
M.crossref_types = {}
for _, t in ipairs {
  'sec',
  'fig',
  'tbl',
  'eq',
  'lst',
  'thm',
  'lem',
  'cor',
  'prp',
  'cnj',
  'def',
  'exm',
  'exr',
  'sol',
  'rem',
  'alg',
  'tip',
  'nte',
  'wrn',
  'imp',
  'cau',
} do
  M.crossref_types[t] = true
end

local ID = '[%w_][%w_%-:%.]*' -- a pandoc identifier, as written in {#id} and #id
local CITE_CHARS = '[%w_:%.#%$%%&%-%+%?<>~/]' -- what a citation key may contain
local CITE_TRAILING = '[:%.#%$%%&%-%+%?<>~/]+$' -- and may not end with

local uv = vim.uv

local function realpath(path)
  return vim.fs.normalize(uv.fs_realpath(path) or path)
end

local function is_crossref(id)
  local prefix = id:match '^(%a+)%-'
  return prefix ~= nil and M.crossref_types[prefix] == true
end
M.is_crossref = is_crossref

local function read_file(path)
  local file = io.open(path, 'rb')
  if not file then
    return nil
  end
  local text = file:read 'a'
  file:close()
  return text
end

local function split_lines(text)
  local lines = vim.split(text, '\n', { plain = true })
  if lines[#lines] == '' then
    lines[#lines] = nil
  end
  for n, line in ipairs(lines) do
    if line:sub(-1) == '\r' then
      lines[n] = line:sub(1, -2)
    end
  end
  return lines
end

local buf_paths = {} -- buffer name -> real path

-- The loaded buffer holding `path` (a real path), if any.
local function loaded_buf(path)
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    if vim.api.nvim_buf_is_loaded(buf) then
      local name = vim.api.nvim_buf_get_name(buf)
      if name ~= '' then
        buf_paths[name] = buf_paths[name] or realpath(name)
        if buf_paths[name] == path then
          return buf
        end
      end
    end
  end
end

-- A key that changes whenever the text of `path` may have: the buffer's changedtick if it is
-- loaded, else the file's mtime and size; nil if neither exists.
local function version(path)
  local buf = loaded_buf(path)
  if buf then
    return 'buf' .. buf .. ':' .. vim.api.nvim_buf_get_changedtick(buf), buf
  end
  local stat = uv.fs_stat(path)
  return stat and (stat.mtime.sec .. '.' .. stat.mtime.nsec .. ':' .. stat.size)
end

local disk_cache = {} -- path -> { key, lines }

-- The lines of `path`: its buffer's if loaded, else the file's.
local function file_lines(path)
  local key, buf = version(path)
  if buf then
    return vim.api.nvim_buf_get_lines(buf, 0, -1, false)
  end
  if not key then
    return nil
  end
  local cached = disk_cache[path]
  if not (cached and cached.key == key) then
    local text = read_file(path)
    cached = { key = key, lines = text and split_lines(text) }
    disk_cache[path] = cached
  end
  return cached.lines
end

local function uri_for(path)
  local buf = loaded_buf(path)
  return buf and vim.uri_from_bufnr(buf) or vim.uri_from_fname(path)
end

---------------------------------------------------------------------------------------------------
-- YAML: only the few keys read here, in the shapes Quarto projects write them.

local function unquote(s)
  s = vim.trim(s)
  return s:match '^"(.*)"$' or s:match "^'(.*)'$" or s
end

-- The values of `key:` (a scalar, a [flow, list] or a block list of `- items`) in lines first..last,
-- at any indentation, or nil if the key is absent.
local function yaml_list(lines, key, first, last)
  for n = first or 1, last or #lines do
    local indent, value = lines[n]:match('^(%s*)' .. key .. ':%s*(.-)%s*$')
    if indent then
      value = value:gsub('%s+#.*$', '')
      if value ~= '' and not value:match '^#' then
        if value:match '^%[.*%]$' then
          local out = {}
          for item in value:sub(2, -2):gmatch '[^,]+' do
            out[#out + 1] = unquote(item)
          end
          return out
        end
        return { unquote(value) }
      end
      local out = {}
      for m = n + 1, last or #lines do
        local item = lines[m]:match '^%s*%-%s+(.-)%s*$'
        if item then
          out[#out + 1] = unquote((item:gsub('%s+#.*$', '')))
        elseif not lines[m]:match '^%s*$' and not lines[m]:match '^%s*#' then
          break
        end
      end
      return out
    end
  end
end

-- The front matter of `lines` as a range of line numbers (without the --- lines), or nil.
local function front_matter(lines)
  if not (lines[1] and lines[1]:match '^%-%-%-%s*$') then
    return
  end
  for n = 2, #lines do
    if lines[n]:match '^%-%-%-%s*$' or lines[n]:match '^%.%.%.%s*$' then
      return 2, n - 1
    end
  end
end

-- The lines of the top-level `name:` mapping of a YAML file, as a range.
local function yaml_block(lines, name)
  for n, line in ipairs(lines) do
    if line:match('^' .. name .. ':%s*$') then
      local last = n
      for m = n + 1, #lines do
        if lines[m]:match '^%S' and not lines[m]:match '^#' then
          break
        end
        last = m
      end
      return n + 1, last
    end
  end
end

---------------------------------------------------------------------------------------------------
-- Projects.

local project_cache = {} -- root -> { time, project }

local function quarto_yml(dir)
  for _, name in ipairs { '_quarto.yml', '_quarto.yaml' } do
    if uv.fs_stat(dir .. '/' .. name) then
      return dir .. '/' .. name
    end
  end
end

-- The Quarto project root above `path` (the directory with _quarto.yml), or nil.
function M.root(path)
  local root = vim.fs.root(path, { '_quarto.yml', '_quarto.yaml' })
  return root and realpath(root)
end

local function list_pages(root, extensions)
  local files = {}
  for name, kind in
    vim.fs.dir(root, {
      depth = 20,
      skip = function(dir)
        local base = vim.fs.basename(dir)
        return not (base:match '^[._]' or base == 'node_modules' or base == 'renv' or base == 'venv')
      end,
    })
  do
    local base = vim.fs.basename(name)
    local ext = base:match '%.(%w+)$'
    if kind == 'file' and ext and extensions[ext:lower()] and not base:match '^[._]' and not base:lower():match '^readme%.' then
      files[#files + 1] = realpath(root .. '/' .. name)
    end
  end
  table.sort(files)
  return files
end

-- The project with root `root` (a real path, with _quarto.yml):
--   { root, files = { real paths }, yml = path, book = boolean }
-- The list of pages is read again at most every two seconds.
function M.project_at(root)
  local cached = project_cache[root]
  local now = uv.now()
  if cached and now - cached.time < 2000 then
    return cached.project
  end
  local yml = quarto_yml(root)
  local lines = yml and file_lines(yml) or {}
  local book, extensions = false, nil
  local first, last = yaml_block(lines, 'project')
  if first then
    for n = first, last do
      if lines[n]:match '^%s+type:%s*["\']?book' then
        book = true
      end
    end
    for _, pattern in ipairs(yaml_list(lines, 'render', first, last) or {}) do
      local ext = not pattern:match '^!' and pattern:match '%.(%w+)$'
      if ext then
        extensions = extensions or {}
        extensions[ext:lower()] = true
      end
    end
  end
  extensions = extensions or { qmd = true, md = true, rmd = true }
  local project = { root = root, yml = yml and realpath(yml), book = book, files = list_pages(root, extensions) }
  project_cache[root] = { time = now, project = project }
  return project
end

-- The project of the page at `path` (a real path).  Without _quarto.yml the page is a project of
-- its own; a page that the walk skips (a _draft.qmd, say) still belongs to its project.
function M.project(path)
  local root = M.root(path)
  if not root then
    return { root = vim.fs.dirname(path), files = { path }, book = false }
  end
  local project = M.project_at(root)
  if not vim.tbl_contains(project.files, path) then
    project = vim.tbl_extend('force', {}, project, { files = vim.list_extend({ path }, project.files) })
  end
  return project
end

-- The bibliography files of the page at `path` (real paths that exist).
function M.bibliographies(path, lines)
  path = realpath(path)
  local root = M.root(path)
  local found, seen = {}, {}
  local function add(base_dir, values)
    for _, value in ipairs(values or {}) do
      local bib = realpath(value:match '^/' and value or (base_dir .. '/' .. value))
      if not seen[bib] and uv.fs_stat(bib) then
        seen[bib] = true
        found[#found + 1] = bib
      end
    end
  end
  lines = lines or file_lines(path) or {}
  local first, last = front_matter(lines)
  if first then
    add(vim.fs.dirname(path), yaml_list(lines, 'bibliography', first, last))
  end
  if root then
    local dir = vim.fs.dirname(path)
    while dir and #dir >= #root do
      local meta = file_lines(dir .. '/_metadata.yml')
      if meta then
        add(dir, yaml_list(meta, 'bibliography'))
      end
      if dir == root then
        break
      end
      dir = vim.fs.dirname(dir)
    end
    local yml = quarto_yml(root)
    if yml then
      add(root, yaml_list(file_lines(yml) or {}, 'bibliography'))
    end
  end
  return found
end

---------------------------------------------------------------------------------------------------
-- Pages: the definitions of ids and the references to them.
--
-- defs:  { id, line, col, end_col, title, implicit }   (implicit: a heading's automatic id or an
--        HTML id="…", which links may target but which are not offered for completion or renamed)
-- refs:  { id, line, col, end_col, kind = 'at' | 'link', path }   (path: the link's file part, '' for
--        the same page)
-- Lines and columns are 0-based; columns are byte offsets of the id itself.

local function blank(s)
  return string.rep(' ', #s)
end

-- `line` with code spans replaced by spaces (same length).
local function mask_code(line)
  local pos = 1
  while true do
    local s, e = line:find('`+', pos)
    if not s then
      return line
    end
    local ticks, search, cs, ce = e - s + 1, e + 1, nil, nil
    while true do
      cs, ce = line:find('`+', search)
      if not cs or ce - cs + 1 == ticks then
        break
      end
      search = ce + 1
    end
    if cs then
      line = line:sub(1, s - 1) .. blank(line:sub(s, ce)) .. line:sub(ce + 1)
      pos = ce + 1
    else
      pos = e + 1
    end
  end
end

-- `line` with inline math and shortcodes replaced by spaces, as pandoc reads `$…$`: the opening $
-- has a non-space after it, the closing one a non-space before it and no digit after it.
local function mask_math(line)
  line = line:gsub('{{<.->}}', blank):gsub('%$%$.-%$%$', blank)
  return (
    line:gsub('()%$([^%$]+)%$()', function(_, body, after)
      if body:match '^%s' or body:match '%s$' or line:sub(after, after):match '%d' then
        return nil
      end
      return ' ' .. blank(body) .. ' '
    end)
  )
end

-- `line` with URLs and link destinations replaced by spaces, so `@` in them is not a citation.
local function mask_urls(line)
  return (
    line
      :gsub('%]%b()', function(m)
        return ']' .. blank(m:sub(2))
      end)
      :gsub('<%a[%w+.-]*:[^>]*>', blank)
      :gsub('%a[%w+.-]*://%S+', blank)
  )
end

-- The text a definition on `line` stands for, without attributes and markup.
local function def_title(line)
  local heading = line:match '^%s*#+%s+(.*)$'
  local text = (heading or line)
    :gsub('%b{}', '')
    :gsub('!?%[([^%]]*)%]%b()', '%1')
    :gsub('%s#+%s*$', '')
    :gsub('^%s*:::+', '')
    :gsub('^%s*:%s', '')
    :gsub('%$%$', '')
  return vim.trim(text)
end

-- Pandoc's automatic identifier for a heading's text.
local function auto_id(text)
  text = text:gsub('%^%b[]', ''):gsub('!?%[([^%]]*)%]%b()', '%1'):gsub('[`*_~]', ' ')
  text = text:lower():gsub('[^%w_%-%.%s\128-\255]', ''):gsub('%s+', '-'):gsub('^[^%a\128-\255]+', '')
  text = text:gsub('%-+$', '')
  return text ~= '' and text or 'section'
end

-- A link destination `dest` starting at 1-based `start` of its line, as a reference (or nil).
local function link_ref(dest, start, l)
  if dest:match '^%a[%w+.-]*:' then
    return
  end
  local hash = dest:find('#', 1, true)
  if not hash then
    return
  end
  local frag = dest:sub(hash + 1)
  if not frag:match('^' .. ID .. '$') then
    return
  end
  local col = start + hash - 1 -- 0-based column of the fragment
  return { id = frag, line = l, col = col, end_col = col + #frag, kind = 'link', path = dest:sub(1, hash - 1) }
end

local function scan_links(line, l, refs)
  -- [text](dest "title"), [text](<dest>)
  for s in line:gmatch '%]%(()' do
    local dest, offset = line:match('^<([^>]*)>', s), 1
    if not dest then
      dest, offset = line:match('^[^%s%)]*', s), 0
    end
    local ref = dest ~= '' and link_ref(dest, s + offset, l)
    if ref then
      refs[#refs + 1] = ref
    end
  end
  -- [label]: dest
  local ref_start, ref_dest = line:match '^%s*%[[^%]]+%]:%s*()(%S+)'
  if ref_start then
    local ref = link_ref(ref_dest, ref_start, l)
    if ref then
      refs[#refs + 1] = ref
    end
  end
  -- raw HTML
  for s, dest in line:gmatch 'href="()([^"]*)"' do
    local ref = link_ref(dest, s, l)
    if ref then
      refs[#refs + 1] = ref
    end
  end
end

local function scan_cites(line, l, refs)
  for at in line:gmatch '()@' do
    local before = at > 1 and line:sub(at - 1, at - 1) or ''
    if not before:match '[%w_@]' then
      local braced = line:match('^{([^}]+)}', at + 1)
      local key, col
      if braced then
        key, col = braced, at + 1
      else
        key = line:match('^[%w_]' .. CITE_CHARS .. '*', at + 1)
        key = key and key:gsub(CITE_TRAILING, '')
        col = at
      end
      if key and key ~= '' then
        refs[#refs + 1] = { id = key, line = l, col = col, end_col = col + #key, kind = 'at' }
      end
    end
  end
end

-- The `{… #id …}` definitions in `masked` (a masked line); `original` gives their titles.
local function scan_attrs(masked, original, l, defs, pending)
  for open, body in masked:gmatch '(){([^{}]*)}' do
    for p, id in body:gmatch('()#(' .. ID .. ')') do
      local prev = p > 1 and body:sub(p - 1, p - 1) or ''
      local next = body:sub(p + 1 + #id, p + 1 + #id)
      if (prev == '' or prev:match '%s') and (next == '' or next:match '%s') then
        local col = open + p -- 0-based: `{` is at 1-based open, `#` at open + p
        local def = { id = id, line = l, col = col, end_col = col + #id, title = def_title(original) }
        defs[#defs + 1] = def
        if def.title == '' then
          pending[#pending + 1] = def
        end
      end
    end
  end
end

-- Parses the lines of a page.
function M.parse(lines)
  local defs, refs = {}, {}
  local pending = {} -- defs waiting for a title from the next line of text
  local fence, cell, cell_def -- the open code fence, whether it is a code cell, its label's def
  local in_math, last_math = false, '' -- inside $$ … $$, and its last line
  local headings = {} -- auto ids already given, for pandoc's -1, -2 suffixes
  local fm_first, fm_last = front_matter(lines)
  for n, line in ipairs(lines) do
    local l = n - 1
    if fm_first and n <= fm_last + 1 then
      -- front matter
    elseif fence then
      local close = line:match '^%s*([`~]+)%s*$'
      if close and close:sub(1, 1) == fence:sub(1, 1) and #close >= #fence then
        fence, cell, cell_def = nil, nil, nil
      elseif cell then
        local pre, id = line:match('^(%s*%S-|%s*l?s?t?%-?label:%s*["\']?)(' .. ID .. ')')
        if pre then
          cell_def = { id = id, line = l, col = #pre, end_col = #pre + #id, title = 'code cell' }
          defs[#defs + 1] = cell_def
        end
        local cap = line:match '^%s*%S-|%s*%a+%-cap:%s*(.-)%s*$'
        if cap and cell_def then
          cell_def.title = unquote(cap)
        end
      end
    elseif in_math then
      local close = line:find('$$', 1, true)
      if close then
        in_math = false
        local rest = line:sub(close + 2)
        local masked = string.rep(' ', close + 1) .. mask_math(mask_code(rest))
        local before = #defs
        scan_attrs(masked, masked, l, defs, {})
        for k = before + 1, #defs do
          defs[k].title = vim.trim(last_math ~= '' and last_math or line:sub(1, close - 1))
        end
      elseif not line:match '^%s*$' then
        last_math = line
      end
    else
      local open_fence = line:match '^%s*(```+)' or line:match '^%s*(~~~+)'
      if open_fence then
        fence = open_fence
        cell = line:match '^%s*[`~]+%s*{' ~= nil
      else
        local code_masked = mask_code(line)
        if code_masked:match '^%s*%$%$' and not code_masked:match '^%s*%$%$.-%$%$' then
          in_math, last_math = true, code_masked:match '^%s*%$%$(.*)$'
        else
          local masked = mask_math(code_masked)
          if #pending > 0 and not line:match '^%s*$' and not line:match '^%s*:::' then
            local title = def_title(line)
            for _, def in ipairs(pending) do
              def.title = title
            end
            pending = {}
          end
          local before = #defs
          scan_attrs(masked, line, l, defs, pending)
          local text = line:match '^%s*#+%s+(.*)$'
          if text and #defs == before then
            local id = auto_id((text:gsub('%s+#+%s*$', '')))
            headings[id] = (headings[id] or -1) + 1
            if headings[id] > 0 then
              id = id .. '-' .. headings[id]
            end
            defs[#defs + 1] = { id = id, line = l, col = 0, end_col = 0, title = vim.trim(text), implicit = true }
          end
          for s, id in masked:gmatch '%sid="()([^"]+)"' do
            defs[#defs + 1] = { id = id, line = l, col = s - 1, end_col = s - 1 + #id, title = '', implicit = true }
          end
          scan_links(masked, l, refs)
          scan_cites(mask_urls(masked), l, refs)
        end
      end
    end
  end
  return { defs = defs, refs = refs }
end

-- _quarto.yml: `page.qmd#id` anywhere (sidebar and navbar hrefs), relative to the root.
local function parse_yml(lines)
  local refs = {}
  for n, line in ipairs(lines) do
    if not line:match '^%s*#' then
      for s, dest in line:gmatch '()([%w_%-%./]+%.%w+#[^%s"\']+)' do
        local ref = link_ref(dest, s, n - 1)
        if ref then
          refs[#refs + 1] = ref
        end
      end
    end
  end
  return { defs = {}, refs = refs }
end

local page_cache = {} -- path -> { key, index }

-- The parsed page at `path` (a real path), or nil if it cannot be read.
function M.page(path)
  local key = version(path)
  if not key then
    return nil
  end
  local cached = page_cache[path]
  if cached and cached.key == key then
    return cached.index
  end
  local lines = file_lines(path)
  if not lines then
    return nil
  end
  local base = vim.fs.basename(path)
  local index = (base == '_quarto.yml' or base == '_quarto.yaml') and parse_yml(lines) or M.parse(lines)
  page_cache[path] = { key = key, index = index }
  return index
end

-- The page a link written in `from` with file part `link_path` points to (a real path), or nil.
function M.resolve_link(from, link_path, root)
  if link_path == '' then
    return from
  end
  link_path = link_path:gsub('%%(%x%x)', function(h)
    return string.char(tonumber(h, 16))
  end)
  local base = (vim.fs.basename(from):match '^_quarto%.ya?ml$') and root or vim.fs.dirname(from)
  local target = link_path:match '^/' and ((root or '') .. link_path) or (base .. '/' .. link_path)
  target = vim.fs.normalize(target)
  local candidates = { target }
  if target:match '/$' or uv.fs_stat(target) and uv.fs_stat(target).type == 'directory' then
    candidates = { target .. '/index.qmd', target .. '/index.md' }
  elseif target:match '%.html?$' then
    local stem = target:gsub('%.html?$', '')
    candidates = { stem .. '.qmd', stem .. '.md', stem .. '.Rmd' }
  elseif not vim.fs.basename(target):match '%.' then
    candidates = { target .. '.qmd', target .. '.md' }
  end
  for _, candidate in ipairs(candidates) do
    if uv.fs_stat(candidate) then
      return realpath(candidate)
    end
  end
end

-- `to` relative to directory `from_dir`, with ../ as needed.
function M.relpath(from_dir, to)
  local a, b = vim.split(from_dir, '/', { trimempty = true }), vim.split(to, '/', { trimempty = true })
  local k = 1
  while k <= #a and k < #b and a[k] == b[k] do
    k = k + 1
  end
  local parts = {}
  for _ = k, #a do
    parts[#parts + 1] = '..'
  end
  for m = k, #b do
    parts[#parts + 1] = b[m]
  end
  return table.concat(parts, '/')
end

---------------------------------------------------------------------------------------------------
-- BibTeX.

local function clean_tex(s)
  s = s:gsub('\\[%a]+%s*', ''):gsub('\\.', ''):gsub('[{}]', ''):gsub('%-%-', '–')
  return vim.trim((s:gsub('%s+', ' ')))
end

-- The value starting at `pos` of `text` (after `=`): its parts joined by `#`, and the position after.
local function bib_value(text, pos)
  local parts = {}
  while true do
    pos = text:match('^%s*()', pos)
    local c = text:sub(pos, pos)
    if c == '{' then
      local depth, k = 0, pos
      repeat
        local ch = text:sub(k, k)
        if ch == '{' then
          depth = depth + 1
        elseif ch == '}' then
          depth = depth - 1
        end
        k = k + 1
      until depth == 0 or k > #text
      parts[#parts + 1] = { kind = 'braced', text = text:sub(pos + 1, k - 2) }
      pos = k
    elseif c == '"' then
      local depth, k = 0, pos + 1
      while k <= #text do
        local ch = text:sub(k, k)
        if ch == '{' then
          depth = depth + 1
        elseif ch == '}' then
          depth = depth - 1
        elseif ch == '"' and depth == 0 then
          break
        end
        k = k + 1
      end
      parts[#parts + 1] = { kind = 'quoted', text = text:sub(pos + 1, k - 1) }
      pos = k + 1
    else
      local word = text:match('^[^%s,#{}()"=]+', pos)
      if not word then
        break
      end
      parts[#parts + 1] = { kind = word:match '^%d+$' and 'number' or 'macro', text = word }
      pos = pos + #word
    end
    local hash = text:match('^%s*#()', pos)
    if not hash then
      break
    end
    pos = hash
  end
  return parts, pos
end
M.bib_value = bib_value

-- Parses a .bib file: { [key] = { key, type, fields = { name = parts }, line, col, end_col } }.
function M.parse_bib(text)
  local entries = {}
  local pos, line, counted = 1, 0, 1
  -- The 0-based line and column of position `p`; positions are asked for in increasing order.
  local function line_at(p)
    local _, n = text:sub(counted, p - 1):gsub('\n', '')
    line, counted = line + n, p
    local k = p - 1
    while k > 0 and text:byte(k) ~= 10 do
      k = k - 1
    end
    return line, p - k - 1
  end
  while true do
    local s, e, kind, open = text:find('@(%a+)%s*([{(])', pos)
    if not s then
      break
    end
    kind = kind:lower()
    local close = open == '{' and '}' or ')'
    if kind == 'comment' or kind == 'preamble' or kind == 'string' then
      local _, after = bib_value(text, e) -- skips the braced body
      pos = math.max(after, e + 1)
    else
      local key_pos, key = text:match('^%s*()([^,%s]+)', e + 1)
      if not key then
        pos = e + 1
      else
        local l, c = line_at(key_pos)
        local entry = { key = key, type = kind, fields = {}, line = l, col = c, end_col = c + #key }
        local p = key_pos + #key
        while true do
          local name_pos, name = text:match('^%s*,?%s*()([%w_%-:%.]+)%s*=', p)
          if not name then
            break
          end
          local parts, after = bib_value(text, text:match('=()', name_pos))
          entry.fields[name:lower()] = parts
          p = after
        end
        entries[key] = entries[key] or entry
        local stop = text:match('^%s*,?%s*' .. vim.pesc(close) .. '()', p)
        pos = stop or (p > e and p or e + 1)
      end
    end
  end
  return entries
end

local function field(entry, name)
  local parts = entry.fields[name]
  if not parts then
    return nil
  end
  local out = {}
  for _, part in ipairs(parts) do
    out[#out + 1] = part.text
  end
  return clean_tex(table.concat(out))
end

local function last_names(authors)
  local names = {}
  for name in (authors .. ' and '):gmatch '(.-)%s+and%s+' do
    name = vim.trim(name)
    if name ~= '' then
      names[#names + 1] = name:find ',' and vim.trim(name:match '^([^,]+)') or name:match '(%S+)$'
    end
  end
  return names
end

local bib_cache = {} -- path -> { key, entries }

-- The entries of the bib files `paths`, each with `file` set: { [key] = entry }.
function M.bib_entries(paths)
  local all = {}
  for _, path in ipairs(paths) do
    local key = version(path)
    local cached = bib_cache[path]
    if key and not (cached and cached.key == key) then
      local lines = file_lines(path)
      local entries = lines and M.parse_bib(table.concat(lines, '\n')) or {}
      for _, entry in pairs(entries) do
        entry.file = path
      end
      cached = { key = key, entries = entries }
      bib_cache[path] = cached
    end
    for k, entry in pairs(cached and cached.entries or {}) do
      all[k] = all[k] or entry
    end
  end
  return all
end

-- Authors, year and title of `entry`, for menus: "Cohn-Gordon et al. 2016: On Post-compromise…".
function M.bib_summary(entry, width)
  width = width or 60
  entry._summary = entry._summary or {}
  if not entry._summary[width] then
    entry._summary[width] = M.summarize(entry, width)
  end
  return entry._summary[width]
end

function M.summarize(entry, width)
  local names = last_names(field(entry, 'author') or field(entry, 'editor') or '')
  local who = #names == 0 and '' or #names == 1 and names[1] or #names == 2 and (names[1] .. ' & ' .. names[2]) or (names[1] .. ' et al.')
  local year = field(entry, 'year') or (field(entry, 'date') or ''):match '%d%d%d%d' or ''
  local title = field(entry, 'title') or ''
  local text = vim.trim(who .. ' ' .. year)
  text = text ~= '' and (text .. ': ' .. title) or title
  if vim.fn.strchars(text) > width then
    text = vim.fn.strcharpart(text, 0, width - 1) .. '…'
  end
  return text
end

-- The entry as Markdown, for hover and completion documentation.
function M.bib_markdown(entry, root)
  local out = { '**' .. (field(entry, 'title') or entry.key) .. '**', '' }
  local authors = field(entry, 'author') or field(entry, 'editor')
  if authors then
    out[#out + 1] = table.concat(last_names(authors), ', ')
    out[#out + 1] = ''
  end
  local venue = field(entry, 'booktitle') or field(entry, 'journal') or field(entry, 'howpublished') or field(entry, 'publisher') or field(entry, 'institution')
  local year = field(entry, 'year') or field(entry, 'date')
  local where = table.concat(
    vim.tbl_filter(function(s)
      return s and s ~= ''
    end, { venue, year }),
    ', '
  )
  if where ~= '' then
    out[#out + 1] = where
    out[#out + 1] = ''
  end
  local doi, url = field(entry, 'doi'), field(entry, 'url')
  if doi or url then
    out[#out + 1] = doi and ('doi:' .. doi) or url
    out[#out + 1] = ''
  end
  local file = root and M.relpath(root, entry.file) or vim.fs.basename(entry.file)
  out[#out + 1] = ('`@%s` · %s:%d'):format(entry.key, file, entry.line + 1)
  return table.concat(out, '\n')
end

---------------------------------------------------------------------------------------------------
-- Targets: what an id under the cursor stands for, and where it occurs.
--
-- A label target is { kind = 'label', file, id }: ids belong to a page.  A citation target is
-- { kind = 'cite', id }.

-- The page defining crossref `id`, preferring `file`, for books (whose `@id` reach across pages).
local function find_def(project, id, file)
  local files = { file }
  vim.list_extend(files, project.files)
  for _, f in ipairs(files) do
    local page = M.page(f)
    for _, def in ipairs(page and page.defs or {}) do
      if def.id == id and not def.implicit then
        return f, def
      end
    end
  end
end

local function target_of(project, file, item, kind)
  if kind == 'def' then
    return { kind = 'label', file = file, id = item.id }
  elseif item.kind == 'link' then
    local target = M.resolve_link(file, item.path, project.root)
    return target and { kind = 'label', file = target, id = item.id }
  elseif is_crossref(item.id) then
    local f = project.book and find_def(project, item.id, file) or file
    return { kind = 'label', file = f, id = item.id }
  end
  return { kind = 'cite', id = item.id }
end

-- The id under (0-based) `line`, `col` of `file`: its item, 'def' or 'ref', and its target.
function M.at(file, line, col)
  local project = M.project(file)
  local page = M.page(file)
  if not page then
    return
  end
  for _, def in ipairs(page.defs) do
    if def.line == line and col >= def.col and col <= def.end_col and not def.implicit then
      return def, 'def', target_of(project, file, def, 'def'), project
    end
  end
  for _, ref in ipairs(page.refs) do
    if ref.line == line and col >= ref.col and col <= ref.end_col then
      local target = target_of(project, file, ref, 'ref')
      if target then
        return ref, 'ref', target, project
      end
    end
  end
end

-- Every occurrence of `target`: { { file, line, col, end_col, def = boolean } }; with `only`, those
-- in that file.
function M.occurrences(project, target, bibs, only)
  local out = {}
  local files = only and { only } or vim.list_extend({ project.yml }, project.files)
  for _, file in ipairs(files) do
    local page = M.page(file)
    for _, def in ipairs(page and page.defs or {}) do
      if target.kind == 'label' and file == target.file and def.id == target.id and not def.implicit then
        out[#out + 1] = { file = file, line = def.line, col = def.col, end_col = def.end_col, def = true }
      end
    end
    for _, ref in ipairs(page and page.refs or {}) do
      if ref.id == target.id then
        local hit
        if ref.kind == 'link' then
          hit = target.kind == 'label' and M.resolve_link(file, ref.path, project.root) == target.file
        elseif target.kind == 'label' then
          hit = is_crossref(ref.id) and (file == target.file or project.book)
        else
          hit = not is_crossref(ref.id)
        end
        if hit then
          out[#out + 1] = { file = file, line = ref.line, col = ref.col, end_col = ref.end_col }
        end
      end
    end
  end
  if target.kind == 'cite' then
    local entry = M.bib_entries(bibs or {})[target.id]
    if entry then
      out[#out + 1] = { file = entry.file, line = entry.line, col = entry.col, end_col = entry.end_col, def = true }
    end
  end
  return out
end

-- The definition of `target`, as an occurrence, or nil.
function M.definition(project, target, bibs)
  if target.kind == 'cite' then
    local entry = M.bib_entries(bibs or {})[target.id]
    return entry and { file = entry.file, line = entry.line, col = entry.col, end_col = entry.end_col }
  end
  local page = M.page(target.file)
  for _, def in ipairs(page and page.defs or {}) do
    if def.id == target.id then
      return { file = target.file, line = def.line, col = def.col, end_col = def.end_col, def = def }
    end
  end
end

---------------------------------------------------------------------------------------------------
-- The language server.

local function range(line, col, end_col)
  return { start = { line = line, character = col }, ['end'] = { line = line, character = end_col } }
end

local function location(occ)
  return { uri = uri_for(occ.file), range = range(occ.line, occ.col, occ.end_col) }
end

local function doc_path(params)
  return realpath(vim.uri_to_fname(params.textDocument.uri))
end

local function bibs_for(file)
  return M.bibliographies(file)
end

-- Citations are File items (a publication), labels Reference items.  nvim-cmp sorts by kind before
-- sortText, and File comes first: after `@` a citation is likelier than a label, whose `sec-…`
-- prefix then leaves only labels.
local CompletionKind = { File = 17, Reference = 18 }

-- The lines of the page before `line` (0-based) put the cursor in code, math or front matter?
local function in_code(lines, line)
  local fm_first, fm_last = front_matter(lines)
  if fm_first and line <= fm_last then
    return true
  end
  local fence, math = nil, false
  for n = (fm_last and fm_last + 2 or 1), line do
    local text = lines[n]
    if fence then
      local close = text:match '^%s*([`~]+)%s*$'
      if close and close:sub(1, 1) == fence:sub(1, 1) and #close >= #fence then
        fence = nil
      end
    elseif math then
      math = not text:find('$$', 1, true)
    else
      fence = text:match '^%s*(```+)' or text:match '^%s*(~~~+)'
      if not fence then
        local masked = mask_code(text)
        math = masked:match '^%s*%$%$' ~= nil and not masked:match '^%s*%$%$.-%$%$'
      end
    end
  end
  return fence ~= nil or math
end

-- Whether the characters of `t` appear in `s` in order.
local function subsequence(t, s)
  local k = 1
  for c in t:gmatch '.' do
    k = s:find(c, k, true)
    if not k then
      return false
    end
    k = k + 1
  end
  return true
end

local function word_prefix(text, t)
  return (' ' .. text):find('[%s%p]' .. vim.pesc(t)) ~= nil
end

-- How well the typed `t` (lowercase) matches a bib entry, best first: 0 the key starts with it,
-- 1 the key contains it, 2 an author's last name starts with it, 3 a word of the title does,
-- 4 the title contains it, 5 the key has its letters in order; nil if none.
local function rank_cite(entry, t)
  if t == '' then
    return 0
  end
  if not entry._match then
    entry._match = {
      key = entry.key:lower(),
      names = vim.tbl_map(string.lower, last_names(field(entry, 'author') or field(entry, 'editor') or '')),
      title = (field(entry, 'title') or ''):lower(),
    }
  end
  local m = entry._match
  if m.key:sub(1, #t) == t then
    return 0
  elseif m.key:find(t, 1, true) then
    return 1
  end
  for _, name in ipairs(m.names) do
    if name:sub(1, #t) == t then
      return 2
    end
  end
  if word_prefix(m.title, t) then
    return 3
  elseif m.title:find(t, 1, true) then
    return 4
  elseif subsequence(t, m.key) then
    return 5
  end
end

-- The same for a label: its id, then the words of its title; letters in order only once the
-- type prefix (`sec-`) is typed.
local function rank_label(def, t, fuzzy)
  if t == '' then
    return 0
  end
  local id = def.id:lower()
  if id:sub(1, #t) == t then
    return 0
  elseif id:find(t, 1, true) then
    return 1
  elseif word_prefix(def.title:lower(), t) then
    return 3
  elseif fuzzy and subsequence(t, id) then
    return 5
  end
end

-- Whether the cursor of the current window is in prose: not in front matter, a code block or
-- span, or math.  For snippet conditions.
function M.in_text()
  local row, col = unpack(vim.api.nvim_win_get_cursor(0))
  local lines = vim.api.nvim_buf_get_lines(0, 0, -1, false)
  if in_code(lines, row - 1) then
    return false
  end
  local before = mask_code((lines[row] or ''):sub(1, col))
  if select(2, before:gsub('`', '')) % 2 == 1 then
    return false
  end
  return select(2, before:gsub('%$%$', ''):gsub('\\%$', ''):gsub('%$', '')) % 2 == 0
end

local function label_items(project, file, only_file, prefix_filter)
  local items = {}
  local files = only_file and { only_file } or project.files
  for _, f in ipairs(files) do
    local page = M.page(f)
    for _, def in ipairs(page and page.defs or {}) do
      if (not def.implicit or only_file) and (not prefix_filter or is_crossref(def.id)) then
        items[#items + 1] = { file = f, def = def }
      end
    end
  end
  return items
end

local function completion(params)
  local file = doc_path(params)
  local lines = file_lines(file) or {}
  local pos = params.position
  local text = lines[pos.line + 1] or ''
  local before = text:sub(1, pos.character)
  if in_code(lines, pos.line) or select(2, mask_code(before):gsub('`', '')) % 2 == 1 then
    return nil
  end
  local project = M.project(file)
  local dir = vim.fs.dirname(file)
  local items = {}
  local function edit(start_col, new_text)
    return { range = range(pos.line, start_col, pos.character), newText = new_text }
  end

  -- Citations and cross-references: @key, [@key; @key], -@key.  The server matches what was typed
  -- against keys, authors, titles and labels, and ranks the results; it is asked again after each
  -- key (isIncomplete), and filterText is what was typed, so the client keeps this order.
  local at, token = before:match('()@(' .. CITE_CHARS .. '*)$')
  if at and (at == 1 or not before:sub(at - 1, at - 1):match '[%w_@]') then
    local start = at -- 0-based column after the @
    local t = token:lower()
    local wants_label = token:match '^(%a+)%-' and is_crossref(token)
    -- In brackets, `@` is a citation or a label of this page: a link would not fit there.
    local bracketed = before:sub(1, at - 1):match '%[[^%]]*$' ~= nil
    if not wants_label then
      local bibs = bibs_for(file)
      for key, entry in pairs(M.bib_entries(bibs)) do
        local rank = rank_cite(entry, t)
        if rank then
          items[#items + 1] = {
            label = key,
            kind = CompletionKind.File,
            filterText = token,
            sortText = ('%d%s'):format(rank, key),
            labelDetails = { description = M.bib_summary(entry, 50) },
            textEdit = edit(start, key),
            data = { cite = key, file = file },
          }
        end
      end
    end
    for _, item in ipairs(label_items(project, file, nil, true)) do
      local def, same = item.def, item.file == file
      local rel = M.relpath(dir, item.file)
      local rank = (same or project.book or not bracketed) and rank_label(def, t, wants_label)
      local entry = rank
        and {
          label = def.id,
          kind = CompletionKind.Reference,
          filterText = token,
          sortText = ('%d%d%s'):format(rank, same and 0 or 1, def.id),
          labelDetails = { description = (def.title ~= '' and def.title or '') .. (same and '' or ('  ' .. rel)) },
          documentation = {
            kind = 'markdown',
            value = ('%s\n\n`%s:%d`'):format(def.title ~= '' and def.title or def.id, rel, def.line + 1),
          },
          textEdit = edit(start, def.id),
        }
      if entry and not same and not project.book then
        -- Another page: `@id` would not resolve, so link to it, titled by its heading.
        local title = def.title ~= '' and def.title or def.id
        entry.textEdit = edit(start, ('[%s](%s#%s)'):format(title, rel, def.id))
        entry.additionalTextEdits = { { range = range(pos.line, at - 1, at), newText = '' } }
      end
      if entry then
        items[#items + 1] = entry
      end
    end
    return { isIncomplete = true, items = items }
  end

  -- Links.  As after `@`, the server matches and ranks what was typed: nvim-cmp would refuse a
  -- match inside a word once the typed text has a `-`.
  local function rank_target(typed, rel, def)
    local t = typed:lower()
    if t == '' then
      return 0
    end
    local full = ((rel or '') .. (def and ('#' .. def.id) or '')):lower()
    if full:sub(1, #t) == t then
      return 0
    elseif def and def.id:lower():sub(1, #t) == t then
      return 1
    elseif full:find(t, 1, true) then
      return 2
    elseif def and word_prefix(def.title:lower(), t) then
      return 3
    elseif subsequence(t, full) then
      return 5
    end
  end
  local function add(typed, rank, group, item)
    if rank then
      item.filterText = typed
      item.sortText = ('%d%d%s'):format(rank, group, item.label)
      items[#items + 1] = item
    end
  end

  -- Anchors: ](#id, ](page.qmd#id, href="page.qmd#id
  local link_path, hash, frag = before:match '%]%(<?([^%s%)#>]*)()#([%w_%-:%.]*)$'
  if not link_path then
    link_path, hash, frag = before:match 'href="([^"#]*)()#([%w_%-:%.]*)$'
  end
  if link_path then
    local start = hash -- 0-based column after the #
    if link_path ~= '' then
      local target = M.resolve_link(file, link_path, project.root)
      if not target then
        return nil
      end
      for _, item in ipairs(label_items(project, file, target)) do
        add(frag, rank_target(frag, nil, item.def), item.def.implicit and 1 or 0, {
          label = item.def.id,
          kind = CompletionKind.Reference,
          labelDetails = { description = item.def.title },
          textEdit = edit(start, item.def.id),
        })
      end
    else
      -- This page's ids, then other pages' ones, completed with the page's path.
      for _, item in ipairs(label_items(project, file)) do
        local def, same = item.def, item.file == file
        local rel = M.relpath(dir, item.file)
        add(frag, rank_target(frag, nil, def), same and 0 or 1, {
          label = same and def.id or (rel .. '#' .. def.id),
          kind = CompletionKind.Reference,
          labelDetails = { description = def.title },
          textEdit = edit(start, def.id),
          additionalTextEdits = not same and { { range = range(pos.line, hash - 1, hash - 1), newText = rel } } or nil,
        })
      end
    end
    return { isIncomplete = true, items = items }
  end

  -- Targets: ](page — the project's pages, and their labels as page.qmd#id
  local path_start, partial = before:match '%]%(<?()([^%s%)#>"]*)$'
  if path_start and partial ~= '' and not partial:match '^%a[%w+.-]*:' then
    local start = path_start - 1
    for _, f in ipairs(project.files) do
      if f ~= file then
        local rel = M.relpath(dir, f)
        add(partial, rank_target(partial, rel, nil), 0, { label = rel, kind = CompletionKind.File, textEdit = edit(start, rel) })
        local page = M.page(f)
        for _, def in ipairs(page and page.defs or {}) do
          if not def.implicit then
            add(partial, rank_target(partial, rel, def), 1, {
              label = rel .. '#' .. def.id,
              kind = CompletionKind.Reference,
              labelDetails = { description = def.title },
              textEdit = edit(start, rel .. '#' .. def.id),
            })
          end
        end
      end
    end
    return { isIncomplete = true, items = items }
  end
  return nil
end

-- Lists a rename's changes in the quickfix list once the client has applied them (the client
-- applies the edit as soon as the response arrives; one that only previews it applies nothing, and
-- nothing is reported).
local function report_rename(old, new, occurrences)
  -- Columns after the edit: earlier occurrences on the same line moved the later ones.
  table.sort(occurrences, function(a, b)
    if a.file ~= b.file then
      return a.file < b.file
    end
    return a.line < b.line or (a.line == b.line and a.col < b.col)
  end)
  local shifted, prev = {}, nil
  for _, occ in ipairs(occurrences) do
    local k = (prev and prev.file == occ.file and prev.line == occ.line) and (prev.k + 1) or 0
    shifted[#shifted + 1] = { file = occ.file, line = occ.line, col = occ.col + k * (#new - #old), k = k }
    prev = shifted[#shifted]
  end
  vim.schedule(function()
    local items, files = {}, {}
    for _, occ in ipairs(shifted) do
      local buf = loaded_buf(occ.file)
      local text = buf and vim.api.nvim_buf_get_lines(buf, occ.line, occ.line + 1, false)[1] or ''
      if text:sub(occ.col + 1, occ.col + #new) == new then
        local name = vim.api.nvim_buf_get_name(buf)
        items[#items + 1] = { filename = name, lnum = occ.line + 1, col = occ.col + 1, text = vim.trim(text) }
        files[name] = true
      end
    end
    if #items == 0 then
      return
    end
    local title = ('Renamed %s to %s'):format(old, new)
    vim.fn.setqflist({}, ' ', { title = title, items = items })
    vim.notify(
      ('%s: %d occurrences in %d files, not saved yet.\n:wa saves them; :cfdo undo undoes the rename; :copen lists them.'):format(
        title,
        #items,
        vim.tbl_count(files)
      )
    )
  end)
end

local function rename(params)
  local file = doc_path(params)
  local _, _, target, project = M.at(file, params.position.line, params.position.character)
  if not target then
    error('Nothing to rename here: put the cursor on a label or citation key', 0)
  end
  local new = params.newName
  if not new:match('^' .. ID .. '$') or new:match '[%-:%.]$' then
    error(('%q is not a valid identifier'):format(new), 0)
  end
  if new == target.id then
    return nil
  end
  local bibs = bibs_for(file)
  local clash = M.definition(project, { kind = target.kind, file = target.file, id = new }, bibs)
  if clash then
    error(('%s is already defined in %s:%d'):format(new, vim.fs.basename(clash.file), clash.line + 1), 0)
  end
  local occurrences = M.occurrences(project, target, bibs)
  local changes = {}
  for _, occ in ipairs(occurrences) do
    local uri = uri_for(occ.file)
    changes[uri] = changes[uri] or {}
    table.insert(changes[uri], { range = range(occ.line, occ.col, occ.end_col), newText = new })
  end
  report_rename(target.id, new, occurrences)
  return { changes = changes }
end

local function hover(params)
  local file = doc_path(params)
  local _, _, target, project = M.at(file, params.position.line, params.position.character)
  if not target then
    return nil
  end
  local bibs = bibs_for(file)
  local value
  if target.kind == 'cite' then
    local entry = M.bib_entries(bibs)[target.id]
    value = entry and M.bib_markdown(entry, project.root)
      or ('`@%s`: no entry in %s'):format(target.id, #bibs > 0 and table.concat(vim.tbl_map(vim.fs.basename, bibs), ', ') or 'any bibliography')
  else
    local def = M.definition(project, target)
    local count = #M.occurrences(project, target) - (def and 1 or 0)
    local where = M.relpath(project.root, target.file)
    value = def
        and ('**%s**\n\n`#%s` · %s:%d · %d reference%s'):format(
          def.def.title ~= '' and def.def.title or target.id,
          target.id,
          where,
          def.line + 1,
          count,
          count == 1 and '' or 's'
        )
      or ('`#%s` is not defined in %s'):format(target.id, where)
  end
  return { contents = { kind = 'markdown', value = value } }
end

local function definition(params)
  local file = doc_path(params)
  local _, _, target, project = M.at(file, params.position.line, params.position.character)
  if not target then
    return nil
  end
  local def = M.definition(project, target, bibs_for(file))
  if def then
    return { location(def) }
  end
  if target.kind == 'label' then
    -- `@sec-x` from another page of a website: offer the pages that define it.
    local out = {}
    for _, f in ipairs(project.files) do
      local d = M.definition(project, { kind = 'label', file = f, id = target.id })
      if d then
        out[#out + 1] = location(d)
      end
    end
    return out
  end
end

local function references(params)
  local file = doc_path(params)
  local _, _, target, project = M.at(file, params.position.line, params.position.character)
  if not target then
    return nil
  end
  local include = params.context and params.context.includeDeclaration
  local out = {}
  for _, occ in ipairs(M.occurrences(project, target, bibs_for(file))) do
    if include or not occ.def then
      out[#out + 1] = location(occ)
    end
  end
  return out
end

local function highlights(params)
  local file = doc_path(params)
  local _, _, target, project = M.at(file, params.position.line, params.position.character)
  if not target then
    return nil
  end
  local out = {}
  for _, occ in ipairs(M.occurrences(project, target, {}, file)) do
    out[#out + 1] = { range = range(occ.line, occ.col, occ.end_col), kind = occ.def and 3 or 2 }
  end
  return out
end

local SymbolKind = { String = 15, Key = 20 }

local function symbol(file, def, root)
  return {
    name = def.id .. (def.title ~= '' and ('  ' .. def.title) or ''),
    kind = SymbolKind.Key,
    location = location { file = file, line = def.line, col = def.col, end_col = def.end_col },
    containerName = M.relpath(root, file),
  }
end

local function document_symbols(params)
  local file = doc_path(params)
  local project = M.project(file)
  local out = {}
  for _, def in ipairs((M.page(file) or { defs = {} }).defs) do
    if not def.implicit then
      out[#out + 1] = symbol(file, def, project.root)
    end
  end
  return out
end

local function workspace_symbols(params, root)
  if not (root and quarto_yml(root)) then
    return {}
  end
  local project = M.project_at(root)
  local query = (params.query or ''):lower()
  local out = {}
  for _, item in ipairs(label_items(project, nil)) do
    local s = symbol(item.file, item.def, project.root)
    if query == '' or s.name:lower():find(query, 1, true) then
      out[#out + 1] = s
    end
  end
  return out
end

-- Diagnostics for the page at `file`.
function M.diagnostics(file)
  local project = M.project(file)
  local page = M.page(file)
  if not page then
    return {}
  end
  local bibs = bibs_for(file)
  local entries = M.bib_entries(bibs)
  local here = {}
  for _, def in ipairs(page.defs) do
    here[def.id] = true
  end
  local out = {}
  local function add(ref, message, severity)
    out[#out + 1] = {
      range = range(ref.line, ref.col, ref.end_col),
      severity = severity or 2,
      source = 'quarto_refs',
      message = message,
    }
  end
  for _, ref in ipairs(page.refs) do
    if ref.kind == 'at' then
      if is_crossref(ref.id) then
        if not here[ref.id] then
          local elsewhere = find_def(project, ref.id, file)
          if project.book and elsewhere then
            -- resolves across chapters
          elseif elsewhere then
            add(
              ref,
              ('@%s is defined in %s, not on this page: link to it as [text](%s#%s)'):format(
                ref.id,
                M.relpath(vim.fs.dirname(file), elsewhere),
                M.relpath(vim.fs.dirname(file), elsewhere),
                ref.id
              )
            )
          else
            add(ref, ('No label %s in this project'):format(ref.id))
          end
        end
      elseif not entries[ref.id] then
        add(ref, ('No entry @%s in %s'):format(ref.id, #bibs > 0 and table.concat(vim.tbl_map(vim.fs.basename, bibs), ', ') or 'the bibliography (none found)'))
      end
    else
      local target = M.resolve_link(file, ref.path, project.root)
      if target then
        local target_page = M.page(target)
        local found = false
        for _, def in ipairs(target_page and target_page.defs or {}) do
          if def.id == ref.id then
            found = true
            break
          end
        end
        if not found then
          add(ref, ('%s has no id %s'):format(ref.path == '' and 'This page' or ref.path, ref.id))
        end
      end
    end
  end
  return out
end

-- The server: one per project root, sharing the caches above.
function M.server(dispatchers)
  local closing = false
  local next_id = 0
  local timers = {}
  local open_docs = {}
  local root -- the client's root_dir

  local function publish(uri)
    if vim.g.quarto_refs_diagnostics == false then
      return
    end
    local ok, diagnostics = pcall(M.diagnostics, realpath(vim.uri_to_fname(uri)))
    dispatchers.notification('textDocument/publishDiagnostics', { uri = uri, diagnostics = ok and diagnostics or {} })
  end

  -- Re-check every open page shortly after a change (a label may have gone from another page).
  local function schedule_diagnostics()
    if timers.all then
      timers.all:stop()
    else
      timers.all = uv.new_timer()
    end
    timers.all:start(
      300,
      0,
      vim.schedule_wrap(function()
        if closing then
          return
        end
        for uri in pairs(open_docs) do
          publish(uri)
        end
      end)
    )
  end

  local handlers = {
    initialize = function(params)
      root = params.rootUri and realpath(vim.uri_to_fname(params.rootUri))
      return {
        capabilities = {
          positionEncoding = 'utf-8',
          textDocumentSync = { openClose = true, change = 2, save = true },
          completionProvider = { triggerCharacters = { '@', '#', '-', ':' }, resolveProvider = true },
          renameProvider = { prepareProvider = true },
          definitionProvider = true,
          referencesProvider = true,
          hoverProvider = true,
          documentHighlightProvider = true,
          documentSymbolProvider = true,
          workspaceSymbolProvider = true,
        },
        serverInfo = { name = 'quarto_refs' },
      }
    end,
    shutdown = function()
      return vim.NIL
    end,
    ['textDocument/completion'] = completion,
    ['completionItem/resolve'] = function(item)
      local data = item.data
      if data and data.cite then
        local entry = M.bib_entries(bibs_for(data.file))[data.cite]
        if entry then
          item.documentation = { kind = 'markdown', value = M.bib_markdown(entry, M.project(data.file).root) }
        end
      end
      return item
    end,
    ['textDocument/prepareRename'] = function(params)
      local file = doc_path(params)
      local item, _, target = M.at(file, params.position.line, params.position.character)
      if not target then
        return nil
      end
      return { range = range(params.position.line, item.col, item.end_col), placeholder = target.id }
    end,
    ['textDocument/rename'] = rename,
    ['textDocument/hover'] = hover,
    ['textDocument/definition'] = definition,
    ['textDocument/references'] = references,
    ['textDocument/documentHighlight'] = highlights,
    ['textDocument/documentSymbol'] = document_symbols,
    ['workspace/symbol'] = function(params)
      return workspace_symbols(params, root)
    end,
  }

  local notifications = {
    ['textDocument/didOpen'] = function(params)
      open_docs[params.textDocument.uri] = true
      schedule_diagnostics()
    end,
    ['textDocument/didChange'] = schedule_diagnostics,
    ['textDocument/didSave'] = schedule_diagnostics,
    ['textDocument/didClose'] = function(params)
      open_docs[params.textDocument.uri] = nil
    end,
    exit = function()
      closing = true
      if timers.all then
        timers.all:close()
      end
      dispatchers.on_exit(0, 0)
    end,
  }

  return {
    request = function(method, params, callback, notify_reply_callback)
      next_id = next_id + 1
      local id = next_id
      local handler = handlers[method]
      local ok, result
      if handler then
        ok, result = pcall(handler, params)
      else
        ok, result = false, { code = -32601, message = 'quarto_refs does not handle ' .. method }
      end
      if notify_reply_callback then
        notify_reply_callback(id)
      end
      if ok then
        callback(nil, result, id)
      else
        local err = type(result) == 'table' and result or { code = -32603, message = tostring(result) }
        callback(err, nil, id)
      end
      return true, id
    end,
    notify = function(method, params)
      local handler = notifications[method]
      if handler then
        handler(params)
      end
      return true
    end,
    is_closing = function()
      return closing
    end,
    terminate = function()
      if not closing then
        closing = true
        dispatchers.on_exit(0, 15)
      end
    end,
  }
end

-- Attaches the server to buffer `bufnr` (a Quarto page), unless it is not a file: unnamed, or a
-- fugitive:// or diffview:// view of one.
function M.start(bufnr)
  bufnr = bufnr or vim.api.nvim_get_current_buf()
  local name = vim.api.nvim_buf_get_name(bufnr)
  if name == '' or vim.bo[bufnr].buftype ~= '' or name:match '^%a[%w+.-]*://' then
    return
  end
  local path = realpath(name)
  return vim.lsp.start({
    name = 'quarto_refs',
    cmd = M.server,
    root_dir = M.root(path) or vim.fs.dirname(path),
  }, { bufnr = bufnr })
end

return M
