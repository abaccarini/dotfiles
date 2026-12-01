return {
  'nvim-lualine/lualine.nvim',
  dependencies = { 'nvim-tree/nvim-web-devicons' },
  -- enabled = false,
  -- opts = function(_, opts) -- This is the function that runs, AFTER loading
  opts = function() -- This is the function that runs, AFTER loading
    -- local trouble = require 'trouble'
    -- local symbols = trouble.statusline {
    --   mode = 'lsp_document_symbols',
    --   groups = {},
    --   title = false,
    --   filter = { range = true },
    --   format = '{kind_icon}{symbol.name:Normal}',
    --   -- The following line is needed to fix the background color
    --   -- Set it to the lualine section you want to use
    --   -- hl_group = 'None',
    --   -- hl_group = 'lualine_c_normal',
    -- }

    local function mode()
      -- Map of modes to their respective shorthand indicators
      local mode_map = {
        n = 'N', -- Normal mode
        i = 'I', -- Insert mode
        v = 'V', -- Visual mode
        [''] = 'V', -- Visual block mode
        V = 'V', -- Visual line mode
        c = 'C', -- Command-line mode
        no = 'N', -- NInsert mode
        s = 'S', -- Select mode
        S = 'S', -- Select line mode
        ic = 'I', -- Insert mode (completion)
        R = 'R', -- Replace mode
        Rv = 'R', -- Virtual Replace mode
        cv = 'C', -- Command-line mode
        ce = 'C', -- Ex mode
        r = 'R', -- Prompt mode
        rm = 'M', -- More mode
        ['r?'] = '?', -- Confirm mode
        ['!'] = '!', -- Shell mode
        t = 'T', -- Terminal mode
      }
      -- Return the mode shorthand or [UNKNOWN] if no match
      return mode_map[vim.fn.mode()] or '[UNKNOWN]'
    end
    local c_drac = require '../drac_lualine'

    -- VimTeX continuous compiler (latexmk -pvc). Hidden unless it is running for this
    -- buffer; compiler.status: 1 compiling, 2 last build OK, 3 last build failed.
    -- Glyphs are \u escapes because Nerd Font private-use characters get lost in edits.
    local vimtex_labels = {
      [1] = '\u{f0453} TeX Compiling\u{2026}', -- nf-md-refresh
      [2] = '\u{f00c} TeX Compiler running', -- nf-fa-check
      [3] = '\u{f00d} TeX Compile failed', -- nf-fa-times
    }
    local vimtex_colors = { [1] = 'yellow', [2] = 'green', [3] = 'red' }
    local function vimtex_compiler_status()
      if vim.bo.filetype ~= 'tex' or vim.fn.exists 'b:vimtex.compiler' == 0 then
        return nil
      end
      local ok, running = pcall(vim.fn.eval, 'b:vimtex.compiler.is_running()')
      if not ok or running ~= 1 then
        return nil
      end
      return vim.fn.eval 'b:vimtex.compiler.status'
    end
    local function vimtex_status()
      return vimtex_labels[vimtex_compiler_status()] or ''
    end
    local function vimtex_color()
      local c = vimtex_colors[vimtex_compiler_status()]
      return c and { fg = require('colors')[c] } or nil
    end

    vim.api.nvim_create_autocmd('User', {
      group = vim.api.nvim_create_augroup('LualineVimtex', { clear = true }),
      pattern = {
        'VimtexEventCompileStarted',
        'VimtexEventCompiling',
        'VimtexEventCompileSuccess',
        'VimtexEventCompileFailed',
        'VimtexEventCompileStopped',
      },
      callback = function()
        require('lualine').refresh()
      end,
    })

    vim.o.shortmess = vim.o.shortmess .. 'S'
    require('lualine').setup {
      options = {
        disabled_filetypes = { 'dashboard' },
        icons_enabled = true,
        globalstatus = true,
        theme = c_drac,
        component_separators = { left = '', right = '' },
        section_separators = { left = '', right = '' },
        -- section_separators = { left = '', right = '' },
      },
      --
      sections = {
        lualine_a = { mode },
        -- lualine_b = {
        --   { 'windows', use_mode_colors = true },
        -- },
        lualine_b = {},
        -- lualine_b = { 'branch', 'diff', 'diagnostics' },
        lualine_c = {
          -- { 'branch', icon = '', padding = { left = 0 } },
          { 'branch', icon = '' },

          {
            'diff',
            symbols = { added = ' ', modified = ' ', removed = ' ' },
            -- padding = { left = 0 },
          },
          { 'diagnostics', symbols = { error = ' ', warn = ' ', info = '', hint = ' ' } },
          function()
            -- Check if 'conform' is available
            local status, conform = pcall(require, 'conform')
            if not status then
              return 'Conform not installed'
            end

            local lsp_format = require 'conform.lsp_format'

            -- Get formatters for the current buffer
            local formatters = conform.list_formatters_for_buffer()
            if formatters and #formatters > 0 then
              local formatterNames = {}

              for _, formatter in ipairs(formatters) do
                table.insert(formatterNames, formatter)
              end

              return '󰷈 ' .. table.concat(formatterNames, ' ')
            end

            -- Check if there's an LSP formatter
            local bufnr = vim.api.nvim_get_current_buf()
            local lsp_clients = lsp_format.get_format_clients { bufnr = bufnr }

            if not vim.tbl_isempty(lsp_clients) then
              return '󰷈 LSP Formatter'
            end

            return ''
          end,
        },

        lualine_x = {
          { 'searchcount', draw_empty = true },
          { vimtex_status, color = vimtex_color },
          { 'filetype', padding = { right = 0 }, colored = false, icon = '' },
          'progress',
          { 'location', padding = { right = 1 } },
          --
          -- function()
          --   local cur = vim.fn.line '.'
          --   local total = vim.fn.line '$'
          --   local col = vim.fn.virtcol '.' -- return '  ' .. os.date '%R'
          --   -- return string.format('%2d%%%% ☰ %d/%d  %d', math.floor(cur / total * 100), cur, total, col)
          --   -- return string.format('%d/%d  %d', cur, total, col)
          --   return string.format('%2d%%%% %d:%d', math.floor(cur / total * 100), cur, col)
          --   -- return string.format('☰ %d/%d  %d', cur, total, col)
          -- end,
        },
        lualine_y = {},
        lualine_z = {},
      },
      -- inactive_sections = {
      --   -- lualine_c = { 'filename' },
      --   lualine_y = { 'progress' },
      --   lualine_z = {  },
      -- },
      -- extenstions = { 'trouble' },
    }
  end,
}
