-- Quarto snippets, on the triggers of the tex ones (tex/doc.lua, tex/environments.lua).  Labels
-- are Quarto's: `sec-`, `fig-`, `tbl-`, `eq-`, `thm-`, …, written {#…}.  A section's label is
-- made from its title as it is typed, as in tex/doc.lua, with hyphens.  After `;ct`, `;rf` and
-- `;erf` the completion menu (lua/quarto_refs.lua) offers the keys and labels.
--
--   cha sec sub ssub par   # … through ##### heading with {#sec-…}   (at the start of a line)
--   ;ct  [@…] citation      ;rf  @… cross-reference      ;erf @eq-…      ;ll {#…} label
--   ;lk  [text](target) link (type `page.qmd#` for that page's labels)    ;ft ^[…] footnote
--   ;fig image figure       ;ffig div figure             ;tbl table with caption and label
--   beq  $$ … $$ {#eq-…}    bal  aligned equations       mm   $…$
--   ;thm ;lem ;def ;cor     theorem-like div with name and label           ;pf proof
--   ;cal callout            ;env any div

local ls = require 'luasnip'
local s = ls.snippet
local sn = ls.snippet_node
local t = ls.text_node
local i = ls.insert_node
local f = ls.function_node
local d = ls.dynamic_node
local fmta = require('luasnip.extras.fmt').fmta
local events = require 'luasnip.util.events'

local line_begin = require('luasnip.extras.expand_conditions').line_begin
local get_visual = function(args, parent)
  if #parent.snippet.env.LS_SELECT_RAW > 0 then
    return sn(nil, i(1, parent.snippet.env.LS_SELECT_RAW))
  else -- If LS_SELECT_RAW is empty, return a blank insert node
    return sn(nil, i(1))
  end
end

-- In the completion menu only where they expand: alone at the start of a line.
local function at_line_begin(line_to_cursor)
  return line_to_cursor:match '^%s*%a*$' ~= nil
end

-- Not in front matter, code or math.
local function in_text()
  return require('quarto_refs').in_text()
end

local function to_label(str)
  return (str:lower():gsub('[^%w]+', '-'):gsub('^%-', ''):gsub('%-$', ''))
end

-- Snippet options for `;ct`, `;rf` and `;erf`: expand in prose, then open the completion menu
-- on the keys and labels (an expansion does not open it by itself).
local function with_menu()
  return {
    condition = in_text,
    callbacks = {
      [-1] = {
        [events.enter] = function()
          vim.schedule(function()
            local ok, cmp = pcall(require, 'cmp')
            if ok then
              cmp.complete()
            end
          end)
        end,
      },
    },
  }
end

-- Node `jump`: a label made from the text of insert node `ref`, to keep or change.
local function label_from(jump, ref)
  return d(jump, function(args)
    return sn(nil, { i(1, to_label(args[1][1] or '')) })
  end, { ref })
end

local function heading(level)
  return s({ trig = ({ 'cha', 'sec', 'sub', 'ssub', 'par' })[level], dscr = ('Heading level %d with a label'):format(level) }, {
    t(string.rep('#', level) .. ' '),
    i(1),
    t ' {#sec-',
    label_from(2, 1),
    t { '}', '' },
    i(0),
  }, { condition = line_begin, show_condition = at_line_begin })
end

-- A theorem-like div (thm, lem, def, cor): name, then a label made from it, then the body.
local function theorem(kind)
  return s(
    { trig = ';' .. kind, snippetType = 'autosnippet' },
    fmta(
      [[
      ::: {#<>-<>}
      ## <>

      <>
      :::
      ]],
      {
        t(kind),
        label_from(2, 1),
        i(1),
        i(3),
      }
    ),
    { condition = in_text }
  )
end

return {
  heading(1),
  heading(2),
  heading(3),
  heading(4),
  heading(5),

  s(
    { trig = ';ct', snippetType = 'autosnippet', wordTrig = false },
    fmta('[@<>]', {
      d(1, get_visual),
    }),
    with_menu()
  ),
  s(
    { trig = ';rf', snippetType = 'autosnippet', wordTrig = false },
    fmta('@<>', {
      d(1, get_visual),
    }),
    with_menu()
  ),
  s(
    { trig = ';erf', snippetType = 'autosnippet', wordTrig = false },
    fmta('@eq-<>', {
      d(1, get_visual),
    }),
    with_menu()
  ),
  s(
    { trig = ';ll', snippetType = 'autosnippet', wordTrig = false },
    fmta('{#<>}', {
      d(1, get_visual),
    })
  ),
  s(
    { trig = ';lk', snippetType = 'autosnippet', wordTrig = false },
    fmta('[<>](<>)', {
      d(1, get_visual),
      i(2),
    }),
    { condition = in_text }
  ),
  s(
    { trig = ';ft', snippetType = 'autosnippet', wordTrig = false },
    fmta('^[<>]', {
      d(1, get_visual),
    }),
    { condition = in_text }
  ),

  -- FIGURES AND TABLES
  s(
    { trig = ';fig', snippetType = 'autosnippet' },
    fmta('![<>](<>){#fig-<>}', {
      i(1),
      i(2),
      label_from(3, 1),
    }),
    { condition = in_text }
  ),
  s(
    { trig = ';ffig', snippetType = 'autosnippet' },
    fmta(
      [[
      ::: {#fig-<>}
      <>

      <>
      :::
      ]],
      {
        i(1),
        i(2),
        i(3),
      }
    ),
    { condition = in_text }
  ),
  s(
    { trig = ';tbl', snippetType = 'autosnippet' },
    fmta(
      [[
      | <> | <> |
      |----|----|
      | <> | <> |

      : <> {#tbl-<>}
      ]],
      {
        i(3),
        i(4),
        i(5),
        i(6),
        i(1),
        label_from(2, 1),
      }
    ),
    { condition = in_text }
  ),

  -- MATH
  s(
    { trig = 'beq', dscr = 'Display equation with a label' },
    fmta(
      [[
      $$
      <>
      $$ {#eq-<>}
      ]],
      {
        d(1, get_visual),
        i(2),
      }
    ),
    { condition = line_begin, show_condition = at_line_begin }
  ),
  s(
    { trig = 'bal', dscr = 'Aligned equations' },
    fmta(
      [[
      $$
      \begin{aligned}
      <>
      \end{aligned}
      $$
      ]],
      { i(1) }
    ),
    { condition = line_begin, show_condition = at_line_begin }
  ),
  -- Pandoc reads $…$ as math only with no space inside the dollars.
  s(
    { trig = '([^%a])mm', wordTrig = false, regTrig = true, snippetType = 'autosnippet' },
    fmta('<>$<>$', {
      f(function(_, snip)
        return snip.captures[1]
      end),
      d(1, get_visual),
    }),
    { condition = in_text }
  ),
  s({ trig = 'mm', snippetType = 'autosnippet' }, fmta('$<>$', { i(1) }), {
    condition = function(line_to_cursor, matched_trigger)
      return line_begin(line_to_cursor, matched_trigger) and in_text()
    end,
  }),

  -- DIVS
  theorem 'thm',
  theorem 'lem',
  theorem 'def',
  theorem 'cor',
  s(
    { trig = ';pf', snippetType = 'autosnippet' },
    fmta(
      [[
      ::: {.proof}
      <>
      :::
      <>
      ]],
      {
        d(1, get_visual),
        i(2),
      }
    ),
    { condition = in_text }
  ),
  s(
    { trig = ';cal', snippetType = 'autosnippet' },
    fmta(
      [[
      ::: {.callout-<> title="<>"}
      <>
      :::
      ]],
      {
        i(1, 'note'),
        i(2),
        d(3, get_visual),
      }
    ),
    { condition = in_text }
  ),
  s(
    { trig = ';env', snippetType = 'autosnippet' },
    fmta(
      [[
      ::: {.<>}
      <>
      :::
      ]],
      {
        i(1),
        d(2, get_visual),
      }
    ),
    { condition = in_text }
  ),
}
