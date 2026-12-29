" Pipe tables inside a fenced div.
"
" The runtime's pandoc.vim (sourced through rmd.vim) ends a pipe table only at
" a row followed by a blank line or `{`.  Quarto pages close a div right after
" the last row:
"
"   ::: {.table-responsive}
"   | a | b |
"   | -- | -- |
"   :::
"
" so the table region never ends and swallows the rest of the file, nesting
" another table at every later `|` line.  Redefine both table regions to also
" end before a `:::` fence (zero width, so the fence stays pandocDivEnd).

if !hlexists('pandocPipeTable')
  finish
endif

syn clear pandocPipeTable
syn region pandocPipeTable start=/\%#=2\([+|]\n\)\@<!\n\@1<=|\(.*|\)\@=/ end=/|.*\n\(\n\|{\)\|^\ze:\{3,}/ containedin=ALLBUT,pandocDelimitedCodeBlock,pandocYAMLHeader keepend
syn region pandocPipeTable start=/\%#=2^.*\n-.\{-}|/ end=/|.*\n\n\|^\ze:\{3,}/ keepend

" Heading IDs with digits.
"
" pandoc.vim's pandocHeaderID allows only letters and `-_:.`, so an ID such as
" `#sec-what-e2ee-hides` stops being an Identifier at the `2` and the rest shows
" in pandocHeaderAttr's color.  Pandoc identifiers may contain digits.
syn clear pandocHeaderID
syn match pandocHeaderID /#[-_:.[:alnum:]]*/ contained containedin=pandocHeaderAttr
