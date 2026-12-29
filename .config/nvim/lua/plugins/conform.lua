return { -- Autoformat
  'stevearc/conform.nvim',
  lazy = false,
  keys = {
    {
      '<leader>f',
      -- '<C-S-i>',
      function()
        require('conform').format { async = true, lsp_fallback = true }
      end,
      mode = 'n',
      desc = 'Format buffer',
    },
  },
  opts = {
    notify_on_error = false,
    format_on_save = false,
    -- format_on_save = function(bufnr)
    --   -- Disable "format_on_save lsp_fallback" for languages that don't
    --   -- have a well standardized coding style. You can add additional
    --   -- languages here or re-enable it for the disabled ones.
    --   local disable_filetypes = { c = true, cpp = true }
    --   return {
    --     timeout_ms = 500,
    --     lsp_fallback = not disable_filetypes[vim.bo[bufnr].filetype],
    --   }
    -- end,

    formatters = {
      rustfmt = {
        command = 'rustfmt',
        -- A list of strings, or a function that returns a list of strings
        -- Return a single string instead of a list to run the command in a shell
        -- args = { '+nightly' },
      },
      latexindent = {
        -- Settings from ~/.config/latexindent/settings.yaml, then from a .latexindent.yaml above
        -- the file, if any; the log goes nowhere instead of indent.log in the working directory.
        prepend_args = function(_, ctx)
          local settings = { vim.fn.expand '~/.config/latexindent/settings.yaml' }
          local project = vim.fs.find({ '.latexindent.yaml', 'latexindent.yaml' }, { upward = true, path = ctx.dirname })[1]
          table.insert(settings, project)
          return { '-l=' .. table.concat(settings, ','), '-g=/dev/null' }
        end,
        command = function()
          -- Homebrew's first: it bundles the Perl modules TeX Live's macOS copy is missing
          -- (File::HomeDir). Then TeX Live's on Linux, then whatever is on $PATH.
          for _, path in ipairs { '/opt/homebrew/bin/latexindent', '/usr/local/texlive/2024/bin/x86_64-linux/latexindent' } do
            if vim.fn.executable(path) == 1 then
              return path
            end
          end
          return 'latexindent'
        end,
        -- Adds environment args to the yamlfix formatter
        -- env = {
        --   YAMLFIX_SEQUENCE_STYLE = 'block_style',
        -- },
      },
    },
    formatters_by_ft = {
      rust = { 'rustfmt' },
      lua = { 'stylua' },
      -- Conform can also run multiple formatters sequentially
      python = { 'black' },
      cpp = { 'clang-format' },
      tex = { 'latexindent' },
      bib = { 'bibtex-tidy' },
      markdown = { 'markdownlint' },
      quarto = { 'panache' },
      javascript = { 'prettier' },
      html = { 'prettier' },
      -- toml = { 'tombi' },
      toml = { 'taplo' },
      tpst = { 'typstyle' },
      --
      -- You can use a sub-list to tell conform to run *until* a formatter
      -- is found.
      -- javascript = { { "prettierd", "prettier" } },
    },
  },
}
