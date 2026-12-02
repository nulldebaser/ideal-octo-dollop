return {
  "lervag/vimtex",
  lazy = false,
  init = function()
    vim.g.vimtex_view_method = "zathura"
    vim.g.vimtex_compiler_method = "latexmk"
    -- Only pop the quickfix list for errors, not every LaTeX warning.
    vim.g.vimtex_quickfix_open_on_warning = 0
  end,
}
