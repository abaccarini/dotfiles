-- From the repo root with lazy.nvim, autolist.nvim and nvim-autopairs installed:
-- for ft in markdown quarto lua; do nvim --clean -l .config/nvim/scripts/test_autolist.lua "$ft" || break; done
local plugins = vim.env.LAZY_ROOT or vim.fn.stdpath 'data' .. '/lazy'
vim.opt.rtp:prepend(plugins .. '/lazy.nvim')
vim.go.loadplugins = true
vim.cmd 'filetype plugin indent on'
vim.cmd 'set hidden noshowmode expandtab shiftwidth=4 tabstop=4 smartindent'

local lists = dofile '.config/nvim/lua/plugins/autolist.lua'
local npairs = dofile '.config/nvim/lua/plugins/autopairs.lua'
lists.dir = plugins .. '/autolist.nvim'
npairs.dir = plugins .. '/nvim-autopairs'
require('lazy').setup({ lists, npairs }, {
  install = { missing = false },
  local_spec = false,
  pkg = { enabled = false },
  performance = { cache = { enabled = false }, rtp = { reset = false } },
})

local function check(ft, input, expected)
  vim.cmd.enew()
  vim.bo.filetype = ft
  vim.v.errmsg = ''
  vim.api.nvim_feedkeys(vim.keycode('i' .. input .. '<Esc>'), 'xt', false)
  assert(vim.v.errmsg == '', vim.v.errmsg)
  local lines = vim.api.nvim_buf_get_lines(0, 0, -1, false)
  assert(vim.deep_equal(lines, expected), ft .. ' ' .. input .. ': ' .. vim.inspect(lines))
  return vim.api.nvim_get_current_buf()
end

local ft = arg[1] or 'markdown'
if ft == 'lua' then
  check('lua', '{<CR>x', { '{', '    x', '}' }) -- InsertEnter before Autolist
  ft = 'markdown'
end
local first = check(ft, '- one<CR>two', { '- one', '- two' })
check('markdown', '- one<CR>two', { '- one', '- two' })
check('quarto', '- one<CR>two', { '- one', '- two' })
check('quarto', '1. one<CR>two', { '1. one', '2. two' })
check('quarto', '- [x] done<CR>next', { '- [x] done', '- [ ] next' })
check('markdown', '- one<CR><CR>done', { '- one', 'done' })
check('markdown', 'one<CR>two', { 'one', 'two' })
check('text', '* one<CR>two', { '* one', '* two' })
check('norg', '-- one<CR>two', { '-- one', '-- two' })
check('plaintex', '\\item one<CR>two', { '\\item one', '\\item two' })
check('typst', '+ one<CR>two', { '+ one', '+ two' })
check('markdown', '- {<CR>x', { '- {', '    x', '}' })
check('lua', '{<CR>x', { '{', '    x', '}' })

vim.api.nvim_set_current_buf(first)
vim.api.nvim_feedkeys(vim.keycode 'A<CR>three<Esc>', 'xt', false)
assert(vim.api.nvim_get_current_line() == '- three')
vim.bo.filetype = 'lua'
assert(vim.fn.maparg('<CR>', 'i', false, true).buffer == 0)
