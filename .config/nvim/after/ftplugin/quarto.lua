-- Quarto pages get what VimTeX and texlab give a .tex file:
--   completion   after `@` (`[@…; @…]`): the bibliography's keys, matched on key, authors and
--                title, and the project's labels (`@sec-…`, `@fig-…`, …); a label of another page
--                completes to a link.  After `](#`, `](page.qmd#` or `](page`: pages and their ids.
--   <leader>rn   rename the label or citation key under the cursor in every file of the project
--                (and the .bib); the changes land in the quickfix list, unsaved: `:wa` writes
--                them, `:cfdo undo` takes them back
--   gd, gr, K    definition, references and hover of a label or key
--   <leader>js, <leader>ps   the labels of this page, of the project
--   <localleader>lb, <C-x><C-b> (insert)   cite from CryptoBib: inserts [@key] and copies the entry,
--                macros expanded, into the project's bibliography
-- The server is lua/quarto_refs.lua; the LSP keys come from the LspAttach autocommand in init.lua.
-- Snippets: lua/plugins/snippets/quarto/.  `:let g:quarto_refs_diagnostics = v:false` turns off the
-- warnings about unresolved citations, labels and links.

local bufnr = vim.api.nvim_get_current_buf()

require('quarto_refs').start(bufnr)

vim.keymap.set('n', '<localleader>lb', function()
  require('cryptobib').pick()
end, { buffer = bufnr, desc = 'Cite from CryptoBib' })
vim.keymap.set('i', '<C-x><C-b>', function()
  require('cryptobib').pick()
end, { buffer = bufnr, desc = 'Cite from CryptoBib' })
