-- SQL: vim-dadbod runs queries against real databases (postgres via psql,
-- sqlite3, ...). <leader>qd opens the DB browser; in a .sql buffer attached
-- to a connection, <leader>S (dadbod-ui) executes the query.
return {
  {
    "tpope/vim-dadbod",
    cmd = { "DB" },
  },
  {
    "kristijanhusak/vim-dadbod-ui",
    dependencies = { "tpope/vim-dadbod" },
    cmd = { "DBUI", "DBUIToggle", "DBUIAddConnection", "DBUIFindBuffer" },
    keys = {
      { "<leader>qd", "<cmd>DBUIToggle<CR>", desc = "Query: toggle DB UI" },
      { "<leader>qa", "<cmd>DBUIAddConnection<CR>", desc = "Query: add DB connection" },
    },
    init = function()
      vim.g.db_ui_use_nerd_fonts = 1
      vim.g.db_ui_save_location = vim.fn.stdpath("data") .. "/db_ui"
    end,
  },
  {
    "kristijanhusak/vim-dadbod-completion",
    dependencies = { "tpope/vim-dadbod" },
    ft = { "sql", "mysql", "plsql" },
  },
}
