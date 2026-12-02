return {
  'nvim-telescope/telescope.nvim',
  version = '^0.2',
  dependencies = {
    'nvim-lua/plenary.nvim',
    {
      'nvim-telescope/telescope-fzf-native.nvim',
      build = 'make',
      cond = function()
        return vim.fn.executable('make') == 1
      end,
    },
  },
  config = function()
    require('telescope').setup {
      defaults = {
        preview = {
          treesitter = true,
        },
      },
      extensions = {
        fzf = {
          fuzzy = true,
          override_generic_sorter = true,
          override_file_sorter = true,
          case_mode = "smart_case",
        }
      }
    }

    pcall(require('telescope').load_extension, 'fzf')

    local builtin = require('telescope.builtin')
    local map = function(lhs, rhs, desc) vim.keymap.set('n', lhs, rhs, { desc = desc }) end
    map('<leader>fg', function()
      builtin.live_grep({ cwd = require('nulldebaser.project').root() })
    end, 'Find: live grep (project)')
    map('<leader>fw', builtin.grep_string, 'Find: word under cursor')
    map('<leader>fs', builtin.lsp_document_symbols, 'Find: symbols in file')
    map('<leader>fS', builtin.lsp_dynamic_workspace_symbols, 'Find: symbols in project')
    map('<leader>fd', function() builtin.diagnostics({ bufnr = 0 }) end, 'Find: diagnostics (file)')
    map('<leader>fD', builtin.diagnostics, 'Find: diagnostics (all)')
    map('<leader>fr', builtin.lsp_references, 'Find: references')
    map('<leader>fb', builtin.buffers, 'Find: open buffers')
    map('<leader>fo', builtin.oldfiles, 'Find: recent files')
    map('<leader>fh', builtin.help_tags, 'Find: help tags')
    map('<leader>fk', builtin.keymaps, 'Find: keymaps')
    map('<leader>fq', builtin.quickfix, 'Find: quickfix list')
  end
}
