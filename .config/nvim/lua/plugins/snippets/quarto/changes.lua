-- Suggested edits and notes in CriticMarkup, on the triggers of tex/changes.lua (and `cmt` of
-- tex/fonts.lua).  Select text, press <Tab> (store_selection_keys), then type the trigger to wrap
-- the selection.  Not in front matter, code or math.
--
--   chg  {++new++}              inserted text           \chg
--   cdl  {--old--}              deleted text            \chgdel
--   crp  {~~old~>new~~}         replaced text           \chgrep
--   cmo  {==text==}{>>AB: …<<}  a note on text          \abon
--   cmd  {--old--}{>>AB: …<<}   a deletion with a note  \abdel
--   cmt  {>>AB: …<<}            a note on its own       \ab

local ls = require 'luasnip'
local s = ls.snippet
local sn = ls.snippet_node
local t = ls.text_node
local i = ls.insert_node
local d = ls.dynamic_node

-- What a note starts with, as \ab says whose it is.
local author = 'AB: '

local get_visual = function(_, parent)
  if #parent.snippet.env.LS_SELECT_RAW > 0 then
    return sn(nil, i(1, parent.snippet.env.LS_SELECT_RAW))
  else -- If LS_SELECT_RAW is empty, return a blank insert node
    return sn(nil, i(1))
  end
end

-- The selection as it is, with no stop to jump to, since crp, cmo and cmd leave the selected text
-- alone.  With no selection, there is a stop to type the text at, after the new text or note.
local get_fixed = function(_, parent)
  local selection = parent.snippet.env.LS_SELECT_RAW
  return sn(nil, #selection > 0 and t(selection) or i(1))
end

local function in_text()
  return require('quarto_refs').in_text()
end

local function auto(trig, dscr, nodes)
  return s({ trig = trig, dscr = dscr, snippetType = 'autosnippet', priority = 2000 }, nodes, { condition = in_text })
end

return {
  auto('chg', 'Inserted text', { t '{++', d(1, get_visual), t '++}' }),
  auto('cdl', 'Deleted text', { t '{--', d(1, get_visual), t '--}' }),
  -- the selection becomes the old text, and the cursor starts in the new
  auto('crp', 'Replaced text', { t '{~~', d(2, get_fixed), t '~>', i(1), t '~~}' }),
  -- the cursor starts in the note
  auto('cmo', 'Note on text', { t '{==', d(2, get_fixed), t('==}{>>' .. author), i(1), t '<<}' }),
  auto('cmd', 'Deletion with a note', { t '{--', d(2, get_fixed), t('--}{>>' .. author), i(1), t '<<}' }),
  auto('cmt', 'Note', { t('{>>' .. author), d(1, get_visual), t '<<}' }),
}
