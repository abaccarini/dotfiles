return {
  'lervag/vimtex',
  -- ft = 'tex',
  -- enabled = false,
  -- tag = "v2.15", -- uncomment to pin to a specific release
  init = function()
    -- vim.o.conceallevel = 2
    -- vim.g.tex_conceal = ''
    -- vim.g.vimtex_quickfix_method = vim.fn.executable 'pplatex' == 1 and 'pplatex' or 'latexlog'
    -- vim.g.vimtex_quickfix_method = 'pplatex'

    if vim.loop.os_uname().sysname ~= 'Darwin' then
      vim.g.vimtex_quickfix_method = 'pplatex'
    end
    -- vim.g.vimtex_compiler_latexmk = {
    --   continuous = false,
    -- }

    vim.cmd [[
      let g:vimtex_compiler_latexmk = {
                  \ 'backend' : 'jobs',
                  \ 'background' : 1,
                  \ 'build_dir' : '',
                  \ 'callback' : 1,
                  \ 'continuous' : 1,
                  \ 'executable' : 'latexmk',
                  \ 'options' : [
                  \ '-pdf',
                  \ '-bibtex',
                  \ '-shell-escape',
                  \ '-verbose',
                  \ '-file-line-error',
                  \ '-synctex=1',
                  \ '-interaction=nonstopmode',
                  \ ],
                  \}
      ]]

    vim.cmd [[
        let g:vimtex_quickfix_ignore_filters = [
          \ '\(Ov\|Und\)erfull',
          \'Missing character',
          \'Label(s) may have changed',
          \'Missing "publisher"',
          \'Missing "author"',
          \'Missing "address"',
          \'(LaTeX Font)',
          \'Package caption Warning',
          \'(Package caption)',
          \'(Package fancyhdr)',
          \'Token not allowed in a PDF string',
          \'contains only floats',
          \'(Package hyperref)  removing',
          \'Float too large',
          \'Class acmart Warning:',
          \'Package fancyhdr Warning:',
          \'No file OMScmtt.fd.',
          \'balance=false',
          \'A possible image without description',
          \'(Class acmart)',
          \'No file TUzi4.fd.',
          \'Empty bibliography'
          \]
      ]]

    vim.cmd [[
      let g:vimtex_complete_bib = {
      \ 'abbr_fmt' : '[@type] @author_short (@year)',
      \ 'menu_fmt' : '@title',
      \}
      ]]

    -- vim.cmd [[ let g:vimtex_mappings_disable = {  'i': '\]\]', } ]]
    -- vim.api.nvim_set_keymap('i', ']', ']', { noremap = true, silent = true })
    -- vim.api.nvim_set_keymap('i', ']]', "<plug>(disable-]]) <plug>(vimtex-delim-close)", { noremap = true, silent = true });

    -- vim.cmd [[
    -- imap <plug>(disable-]]) <plug>(vimtex-delim-close)
    -- -- let g:vimtex_mappings_disable =
    -- --   \ 'i': ['\]\]']
    -- --   \}
    --   ]]
    -- vim.g.vimtex_mappings_disable = { 'i': ['\]\]'] }

    vim.api.nvim_set_keymap('i', '<c-|>', '<plug>(vimtex-delim-close)', { noremap = true }) -- set this to something I can't type, essentially just remove it
    -- vim.cmd [[
    -- let g:vimtex_mappings_disable = {
    --     " \ 'n': ['tse', 'tsd'],
    --     " \ 'x': ['tsd'],
    --     \ 'i': [' ]],
    --     \}
    -- ]]

    vim.g.vimtex_indent_enabled = 0
    vim.g.tex_indent_items = 0

    -- vim.g.vimtex_quickfix_enabled = 0
    vim.g.vimtex_quickfix_mode = 0
    vim.g.vimtex_matchparen_enabled = 0
    vim.g.vimtex_mwatchparen_enabled = 0
    -- vim.g.vimtex_format_enabled = 1

    vim.g.vimtex_syntax_nospell_comments = 1
    -- fontawesome5's syntax addon adds ~1,450 icon patterns that are tried at every
    -- position; in a project that loads the package it made each redraw ~60 ms.
    vim.g.vimtex_syntax_packages = { fontawesome5 = { load = 0 } }

    if vim.loop.os_uname().sysname == 'Darwin' then
      vim.g.vimtex_view_method = 'skim'
      -- vim.g.vimtex_view_method = 'sioyek'
      -- vim.g.vimtex_view_sioyek_exe = '/Applications/sioyek.app/Contents/MacOS/sioyek'
      vim.g.vimtex_view_skim_sync = 1
      vim.g.vimtex_view_skim_activate = 1
    else
      -- vim.g.vimtex_view_method = 'sioyek'
      vim.g.vimtex_callback_progpath = '/usr/bin/nvim'
      vim.g.vimtex_view_method = 'zathura'
    end
    local vimtex_group = vim.api.nvim_create_augroup('VimTeXFocus', { clear = true })

    vim.api.nvim_create_autocmd('User', {
      pattern = 'VimtexEventViewReverse',
      group = vimtex_group,
      callback = function()
        -- Replace 'iTerm' with 'Terminal', 'Ghostty', 'Alacritty', etc., if needed
        os.execute 'osascript -e \'tell application "Kitty" to activate\''
      end,
    })

    local colors = require 'colors'
    vim.cmd.hi('texCmdMath  guifg=' .. colors['red'])
    vim.cmd.hi('Conceal  guifg=' .. colors['bright_cyan'])
    vim.cmd.hi('texMathDelim  guifg=' .. colors['pink'])
    vim.cmd.hi('texMathDelimZoneTI  guifg=' .. colors['yellow'])
    -- vim.cmd.hi('texMathZone  guifg=' .. colors['cyan'])
    vim.cmd.hi('texRefArg gui=italic  guifg=' .. colors['orange'])
    vim.cmd.hi('texCmdPart  guifg=' .. colors['bright_cyan'])
    vim.cmd.hi('texPartArgTitle  gui=bold      guifg=' .. colors['bright_yellow'])
    vim.cmd.hi('texCmd  guifg=' .. colors['cyan'])
    vim.cmd.hi('texCmdRef  guifg=' .. colors['pink'])
    vim.cmd.hi('texCmdPackage  guifg=' .. colors['pink'])
    vim.cmd.hi('texFilesArg gui=italic  guifg=' .. colors['bright_cyan'])
    vim.cmd.hi('texFilesOpt gui=italic  guifg=' .. colors['orange'])
    vim.cmd.hi('texEnvArgName gui=italic guifg=' .. colors['orange'])
    vim.cmd.hi('texMathEnvArgName gui=italic guifg=' .. colors['orange'])
    vim.cmd.hi('texDefArgName  gui=italic guifg=' .. colors['orange'])
    vim.cmd.hi('texMathZone  gui=italic guifg=' .. colors['bright_cyan'])
    vim.cmd.hi('texCmdNew   guifg=' .. colors['pink'])
    vim.cmd.hi('texArgNew   guifg=' .. colors['bright_cyan'])
    -- vim.cmd.hi('texDefParm   guifg=' .. colors['bright_cyan'])
    -- hi! def link Conceal guifg=color ctermfg=color

    local augroup = vim.api.nvim_create_augroup('vimtexConfig', {})
    vim.api.nvim_create_autocmd('FileType', {
      pattern = 'tex',
      group = augroup,
      callback = function(event)
        local wk = require 'which-key'
        wk.add {
          buffer = event.buf,
          {
            '<localleader>l',
            group = 'VimTeX',
            icon = { icon = ' ', color = 'green' },
            mode = 'nx',
          },
          {
            mode = 'n',
            {
              '<localleader>ll',
              '<plug>(vimtex-compile)',
              desc = 'Compile',
              icon = { icon = ' ', color = 'green' },
            },
            {
              '<localleader>lL',
              '<plug>(vimtex-compile-selected)',
              desc = 'Compile selected',
              icon = { icon = ' ', color = 'green' },
              mode = 'nx',
            },
            {
              '<localleader>li',
              '<plug>(vimtex-info)',
              desc = 'Information',
              icon = { icon = '', color = 'purple' },
            },
            {
              '<localleader>lI',
              '<plug>(vimtex-info-full)',
              desc = 'Full information',
              icon = { icon = '󰙎', color = 'purple' },
            },
            {
              '<localleader>lt',
              '<plug>(vimtex-toc-open)',
              desc = 'ToC',
              icon = { icon = '󰠶', color = 'purple' },
            },
            {
              '<localleader>lT',
              '<plug>(vimtex-toc-toggle)',
              desc = 'Toggle ToC',
              icon = { icon = '󰠶', color = 'purple' },
            },
            {
              '<localleader>lq',
              '<plug>(vimtex-log)',
              desc = 'Log',
              icon = { icon = '', color = 'purple' },
            },
            {
              '<localleader>lv',
              '<plug>(vimtex-view)',
              desc = 'View',
              icon = { icon = '', color = 'green' },
            },
            {
              '<localleader>lr',
              '<plug>(vimtex-reverse-search)',
              desc = 'Reverse search',
              icon = { icon = '', color = 'purple' },
            },
            {
              '<localleader>lk',
              '<plug>(vimtex-stop)',
              desc = 'Stop',
              icon = { icon = '', color = 'red' },
            },
            {
              '<localleader>lK',
              '<plug>(vimtex-stop-all)',
              desc = 'Stop all',
              icon = { icon = '󰓛', color = 'red' },
            },
            {
              '<localleader>le',
              '<plug>(vimtex-errors)',
              desc = 'Errors',
              icon = { icon = '', color = 'red' },
            },
            {
              '<localleader>lo',
              '<plug>(vimtex-compile-output)',
              desc = 'Compile output',
              icon = { icon = '', color = 'purple' },
            },
            {
              '<localleader>lg',
              '<plug>(vimtex-status)',
              desc = 'Status',
              icon = { icon = '󱖫', color = 'purple' },
            },
            {
              '<localleader>lG',
              '<plug>(vimtex-status-full)',
              desc = 'Full status',
              icon = { icon = '󱖫', color = 'purple' },
            },
            {
              '<localleader>lc',
              '<plug>(vimtex-clean)',
              desc = 'Clean',
              icon = { icon = '󰃢', color = 'orange' },
            },
            {
              '<localleader>lh',
              '<Cmd>VimtexClearCache ALL<cr>',
              desc = 'Clear all cache',
              icon = { icon = '󰃢', color = 'grey' },
            },
            {
              '<localleader>lC',
              '<plug>(vimtex-clean-full)',
              desc = 'Full clean',
              icon = { icon = '󰃢', color = 'red' },
            },
            {
              '<localleader>lx',
              '<plug>(vimtex-reload)',
              desc = 'Reload',
              icon = { icon = '󰑓', color = 'green' },
            },
            {
              '<localleader>lX',
              '<plug>(vimtex-reload-state)',
              desc = 'Reload state',
              icon = { icon = '󰑓', color = 'cyan' },
            },
            {
              '<localleader>lm',
              '<plug>(vimtex-imaps-list)',
              desc = 'Input mappings',
              icon = { icon = '', color = 'purple' },
            },
            {
              '<localleader>ls',
              '<plug>(vimtex-toggle-main)',
              desc = 'Toggle main',
              icon = { icon = '󱪚', color = 'green' },
            },
            {
              '<localleader>la',
              '<plug>(vimtex-context-menu)',
              desc = 'Context menu',
              icon = { icon = '󰮫', color = 'purple' },
            },
            {
              '<localleader>lb',
              function()
                require('cryptobib').pick()
              end,
              desc = 'Cite from CryptoBib',
            },
            {
              '<C-x><C-b>',
              function()
                require('cryptobib').pick()
              end,
              desc = 'Cite from CryptoBib',
              mode = 'i',
            },
            {
              'ds',
              group = '+surrounding',
              icon = { icon = '󰗅', color = 'green' },
            },
            {
              'dse',
              '<plug>(vimtex-env-delete)',
              desc = 'environment',
              icon = { icon = '', color = 'red' },
            },
            {
              'dsc',
              '<plug>(vimtex-cmd-delete)',
              desc = 'command',
              icon = { icon = '', color = 'red' },
            },
            {
              'ds$',
              '<plug>(vimtex-env-delete-math)',
              desc = 'math',
              icon = { icon = '󰿈', color = 'red' },
            },
            {
              'dsd',
              '<plug>(vimtex-delim-delete)',
              desc = 'delimeter',
              icon = { icon = '󰅩', color = 'red' },
            },
            {
              'cs',
              group = '+surrounding',
              icon = { icon = '󰗅', color = 'green' },
            },
            {
              'cse',
              '<plug>(vimtex-env-change)',
              desc = 'environment',
              icon = { icon = '', color = 'blue' },
            },
            {
              'csc',
              '<plug>(vimtex-cmd-change)',
              desc = 'command',
              icon = { icon = '', color = 'blue' },
            },
            {
              'cs$',
              '<plug>(vimtex-env-change-math)',
              desc = 'math environment',
              icon = { icon = '󰿈', color = 'blue' },
            },
            {
              'csd',
              '<plug>(vimtex-delim-change-math)',
              desc = 'delimeter',
              icon = { icon = '󰅩', color = 'blue' },
            },
            {
              'ts',
              group = '+surrounding',
              icon = { icon = '󰗅', color = 'green' },
              mode = 'nx',
            },
            {
              'tsf',
              '<plug>(vimtex-cmd-toggle-frac)',
              desc = 'fraction',
              icon = { icon = '󱦒', color = 'yellow' },
              mode = 'nx',
            },
            {
              'tsc',
              '<plug>(vimtex-cmd-toggle-star)',
              desc = 'command',
              icon = { icon = '', color = 'yellow' },
            },
            {
              'tse',
              '<plug>(vimtex-env-toggle-star)',
              desc = 'environment',
              icon = { icon = '', color = 'yellow' },
            },
            {
              'ts$',
              '<plug>(vimtex-env-toggle-math)',
              desc = 'math environment',
              icon = { icon = '󰿈', color = 'yellow' },
            },
            {
              'tsb',
              '<plug>(vimtex-env-toggle-break)',
              desc = 'break',
              icon = { icon = '󰿈', color = 'yellow' },
            },
            {
              '<F6>',
              '<plug>(vimtex-env-surround-line)',
              desc = 'Surround line with environment',
              icon = { icon = '', color = 'purple' },
            },
            {
              '<F6>',
              '<plug>(vimtex-env-surround-visual)',
              desc = 'Surround selection with environment',
              icon = { icon = '', color = 'purple' },
              mode = 'x',
            },
            {
              'tsd',
              '<plug>(vimtex-delim-toggle-modifier)',
              desc = 'delimeter',
              icon = { icon = '󰅩', color = 'yellow' },
              mode = 'nx',
            },
            {
              'tsD',
              '<plug>(vimtex-delim-toggle-modifier-reverse)',
              desc = 'revers surrounding delimeter',
              icon = { icon = '󰅩', color = 'yellow' },
              mode = 'nx',
            },
            {
              '<F7>',
              '<plug>(vimtex-cmd-create)',
              desc = 'Create command',
              icon = { icon = '󰅩', color = 'green' },
              mode = 'nxi',
            },
            {
              ']]',
              '<plug>(vimtex-delim-close)',
              desc = 'Close delimeter',
              icon = { icon = '󰅩', color = 'green' },
              mode = 'i',
            },
            {
              '<F8>',
              '<plug>(vimtex-delim-add-modifiers)',
              desc = 'Add \\left and \\right',
              icon = { icon = '󰅩', color = 'green' },
              mode = 'n',
            },
          },
          {
            mode = 'xo',
            {
              'ac',
              '<plug>(vimtex-ac)',
              desc = 'command',
              icon = { icon = '', color = 'orange' },
            },
            {
              'ic',
              '<plug>(vimtex-ic)',
              desc = 'command',
              icon = { icon = '', color = 'orange' },
            },
            {
              'ad',
              '<plug>(vimtex-ad)',
              desc = 'delimiter',
              icon = { icon = '󰅩', color = 'orange' },
            },
            {
              'id',
              '<plug>(vimtex-id)',
              desc = 'delimiter',
              icon = { icon = '󰅩', color = 'orange' },
            },
            {
              'ae',
              '<plug>(vimtex-ae)',
              desc = 'environment',
              icon = { icon = '', color = 'orange' },
            },
            {
              'ie',
              '<plug>(vimtex-ie)',
              desc = 'environment',
              icon = { icon = '', color = 'orange' },
            },
            {
              'a$',
              '<plug>(vimtex-a$)',
              desc = 'math',
              icon = { icon = '󰿈', color = 'orange' },
            },
            {
              'i$',
              '<plug>(vimtex-i$)',
              desc = 'math',
              icon = { icon = '󰿈', color = 'orange' },
            },
            {
              'aP',
              '<plug>(vimtex-aP)',
              desc = 'section',
              icon = { icon = '󰚟', color = 'orange' },
            },
            {
              'iP',
              '<plug>(vimtex-iP)',
              desc = 'section',
              icon = { icon = '󰚟', color = 'orange' },
            },
            {
              'am',
              '<plug>(vimtex-am)',
              desc = 'item',
              icon = { icon = '', color = 'orange' },
            },
            {
              'im',
              '<plug>(vimtex-im)',
              desc = 'item',
              icon = { icon = '', color = 'orange' },
            },
          },
          {
            mode = 'nxo',
            {
              '%',
              '<plug>(vimtex-%)',
              desc = 'Matching pair',
              icon = { icon = '󰐱', color = 'cyan' },
            },
            {
              ']]',
              '<plug>(vimtex-]])',
              desc = 'Next end of a section',
              icon = { icon = '󰚟', color = 'cyan' },
            },
            {
              '][',
              '<plug>(vimtex-][)',
              desc = 'Next beginning of a section',
              icon = { icon = '󰚟', color = 'cyan' },
            },
            {
              '[]',
              '<plug>(vimtex-[])',
              desc = 'Previous end of a section',
              icon = { icon = '󰚟', color = 'cyan' },
            },
            {
              '[[',
              '<plug>(vimtex-[[)',
              desc = 'Previous beginning of a section',
              icon = { icon = '󰚟', color = 'cyan' },
            },
            {
              ']m',
              '<plug>(vimtex-]m)',
              desc = 'Next start of an environment',
              icon = { icon = '', color = 'cyan' },
            },
            {
              ']M',
              '<plug>(vimtex-]M)',
              desc = 'Next end of an environment',
              icon = { icon = '', color = 'cyan' },
            },
            {
              '[m',
              '<plug>(vimtex-[m)',
              desc = 'Previous start of an environment',
              icon = { icon = '', color = 'cyan' },
            },
            {
              '[M',
              '<plug>(vimtex-[M)',
              desc = 'Previous end of an environment',
              icon = { icon = '', color = 'cyan' },
            },
            {
              ']n',
              '<plug>(vimtex-]n)',
              desc = 'Next start of math',
              icon = { icon = '󰿈', color = 'cyan' },
            },
            {
              ']N',
              '<plug>(vimtex-]N)',
              desc = 'Next end of math',
              icon = { icon = '󰿈', color = 'cyan' },
            },
            {
              '[n',
              '<plug>(vimtex-[n)',
              desc = 'Previous start of math',
              icon = { icon = '󰿈', color = 'cyan' },
            },
            {
              '[N',
              '<plug>(vimtex-[N)',
              desc = 'Previous end of math',
              icon = { icon = '󰿈', color = 'cyan' },
            },
            {
              ']r',
              '<plug>(vimtex-]r)',
              desc = 'Next start of frame environment',
              icon = { icon = '󰹉', color = 'cyan' },
            },
            {
              ']R',
              '<plug>(vimtex-]R)',
              desc = 'Next end of frame environment',
              icon = { icon = '󰹉', color = 'cyan' },
            },
            {
              '[r',
              '<plug>(vimtex-[r)',
              desc = 'Previous start of frame environment',
              icon = { icon = '󰹉', color = 'cyan' },
            },
            {
              '[R',
              '<plug>(vimtex-[R)',
              desc = 'Previous end of frame environment',
              icon = { icon = '󰹉', color = 'cyan' },
            },
            {
              ']/',
              '<plug>(vimtex-]/)',
              desc = 'Next start of a comment',
              icon = { icon = '', color = 'cyan' },
            },
            {
              ']*',
              '<plug>(vimtex-]star)',
              desc = 'Next end of a comment',
              icon = { icon = '', color = 'cyan' },
            },
            {
              '[/',
              '<plug>(vimtex-[/)',
              desc = 'Previous start of a comment',
              icon = { icon = '', color = 'cyan' },
            },
            {
              '[*',
              '<plug>(vimtex-[star)',
              desc = 'Previous end of a comment',
              icon = { icon = '', color = 'cyan' },
            },
          },
          {
            'K',
            '<plug>(vimtex-doc-package)',
            desc = 'See package documentation',
            icon = { icon = '󱔗', color = 'azure' },
          },
        }
      end,
    })
  end,
}
