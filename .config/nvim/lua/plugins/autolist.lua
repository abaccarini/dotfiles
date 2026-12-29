return {
  'gaoDean/autolist.nvim',
  -- enabled = false,
  ft = {
    'markdown',
    'quarto', -- .qmd files: Quarto markdown
    'text',
    'typst',
    'plaintex',
    'norg',
  },

  config = function(plugin)
    require('autolist').setup {
      -- colon = { -- if a line ends in a colon
      --   indent = false, -- if in list and line ends in `:` then create list
      --   indent_raw = false, -- above, but doesn't need to be in a list to work
      --   -- preferred = "-", -- what the new list starts with (can be `1.` etc)
      -- },
      lists = {
        -- autolist ships no lists for quarto; use the same ones as its markdown default
        quarto = {
          '[-+*]', -- unordered: - + *
          '%d+[.)]', -- 1. 2. 3.
          '%a[.)]', -- a) b) c)
          '%u+[.)]', -- I. II. III.
        },
        typst = {
          '[-+*]', -- unordered: - + *
          '%+', -- typst numbered: +
          '%d+%.', -- 1. 2. 3.
        },
      },
    }

    -- autolist reads the global tabstop once, at setup. Look the indent up per
    -- buffer instead, so it matches >> and <C-t> (vim-sleuth sets shiftwidth).
    local config = require 'autolist.config'
    config.tab, config.tabstop = nil, nil
    setmetatable(config, {
      __index = function(_, key)
        if key == 'tab' then
          return vim.bo.expandtab and (' '):rep(vim.fn.shiftwidth()) or '\t'
        elseif key == 'tabstop' then
          return vim.bo.expandtab and vim.fn.shiftwidth() or 1
        end
      end,
    })

    local function list_return()
      -- Autopairs loads on InsertEnter and returns encoded keys. Only continue
      -- lists on a plain newline, not when splitting a pair or accepting a popup.
      local npairs = package.loaded['nvim-autopairs']
      local keys = npairs and npairs.completion_confirm() or '\r'
      if keys == '\r' and vim.fn.pumvisible() == 0 then
        return vim.keycode '<CR><Cmd>AutolistNewBullet<CR>'
      end
      return keys
    end

    -- lazy.nvim replays FileType for the first buffer. Map every matching
    -- buffer locally so the global Autopairs mapping can load in either order.
    vim.api.nvim_create_autocmd('FileType', {
      group = vim.api.nvim_create_augroup('AutolistReturn', { clear = true }),
      pattern = plugin.ft,
      callback = function(event)
        vim.keymap.set('i', '<CR>', list_return, { buffer = event.buf, expr = true, replace_keycodes = false, desc = 'Continue list or split pair' })
        local b = vim.b[event.buf]
        b.undo_ftplugin = (b.undo_ftplugin or '') .. '\nsilent! iunmap <buffer> <CR>'
      end,
    })

    vim.keymap.set('i', '<tab>', '<cmd>AutolistTab<cr>')
    vim.keymap.set('i', '<s-tab>', '<cmd>AutolistShiftTab<cr>')
    -- vim.keymap.set("i", "<c-t>", "<c-t><cmd>AutolistRecalculate<cr>") -- an example of using <c-t> to indent

    vim.keymap.set('n', 'o', 'o<cmd>AutolistNewBullet<cr>')
    vim.keymap.set('n', 'O', 'O<cmd>AutolistNewBulletBefore<cr>')
    vim.keymap.set('n', '<CR>', '<cmd>AutolistToggleCheckbox<cr><CR>')
    -- vim.keymap.set('n', '<C-r>', '<cmd>AutolistRecalculate<cr>')

    -- cycle list types with dot-repeat
    vim.keymap.set('n', '<leader>cn', require('autolist').cycle_next_dr, { expr = true })
    vim.keymap.set('n', '<leader>cp', require('autolist').cycle_prev_dr, { expr = true })

    -- if you don't want dot-repeat
    -- vim.keymap.set("n", "<leader>cn", "<cmd>AutolistCycleNext<cr>")
    -- vim.keymap.set("n", "<leader>cp", "<cmd>AutolistCycleNext<cr>")

    -- functions to recalculate list on edit
    vim.keymap.set('n', '>>', '>><cmd>AutolistRecalculate<cr>')
    vim.keymap.set('n', '<<', '<<<cmd>AutolistRecalculate<cr>')
    vim.keymap.set('n', 'dd', 'dd<cmd>AutolistRecalculate<cr>')
    vim.keymap.set('v', 'd', 'd<cmd>AutolistRecalculate<cr>')
  end,
}
