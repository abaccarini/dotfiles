-- Markdown emphasis on the triggers of tex/fonts.lua: bf **…**, tii and ;em *…*, tt `…`.
-- Not in front matter, code or math.

local ls = require 'luasnip'
local s = ls.snippet
local sn = ls.snippet_node
local i = ls.insert_node
local f = ls.function_node
local d = ls.dynamic_node
local fmta = require('luasnip.extras.fmt').fmta

local get_visual = function(args, parent)
  if #parent.snippet.env.LS_SELECT_RAW > 0 then
    return sn(nil, i(1, parent.snippet.env.LS_SELECT_RAW))
  else -- If LS_SELECT_RAW is empty, return a blank insert node
    return sn(nil, i(1))
  end
end

local function in_text()
  return require('quarto_refs').in_text()
end

return {
  s(
    { trig = 'bf', snippetType = 'autosnippet' },
    fmta('**<>**', {
      d(1, get_visual),
    }),
    { condition = in_text }
  ),
  s(
    { trig = 'tii', snippetType = 'autosnippet' },
    fmta('*<>*', {
      d(1, get_visual),
    }),
    { condition = in_text }
  ),
  s(
    { trig = ';em', snippetType = 'autosnippet' },
    fmta('*<>*', {
      d(1, get_visual),
    }),
    { condition = in_text }
  ),
  s(
    { trig = '([^%a])tt', regTrig = true, wordTrig = false, snippetType = 'autosnippet', priority = 2000 },
    fmta('<>`<>`', {
      f(function(_, snip)
        return snip.captures[1]
      end),
      d(1, get_visual),
    }),
    { condition = in_text }
  ),
}
