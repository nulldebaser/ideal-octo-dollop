-- Per-language extras that aren't LSP servers (servers live in plugins/lsp.lua).
return {
	-- Lua: teaches lua_ls about the Neovim API (vim.*, plugins) for config editing.
	{
		"folke/lazydev.nvim",
		version = "^1",
		ft = "lua",
		opts = {
			library = {
				{ path = "${3rd}/luv/library", words = { "vim%.uv" } },
			},
		},
	},

	-- JSON schemas (used by jsonls in plugins/lsp.lua).
	{ "b0o/SchemaStore.nvim", lazy = true },

	-- Markdown: render headings, lists, code blocks and tables in the buffer.
	-- Raw text shows on the cursor line; :RenderMarkdown toggle switches it off.
	{
		"MeanderingProgrammer/render-markdown.nvim",
		version = "^8",
		ft = { "markdown" },
		dependencies = { "nvim-treesitter/nvim-treesitter", "nvim-tree/nvim-web-devicons" },
		opts = {},
		keys = {
			{ "<leader>tm", "<cmd>RenderMarkdown toggle<CR>", ft = "markdown", desc = "Toggle markdown rendering" },
		},
	},

	-- Non-LSP tools Mason should keep installed (formatters, linters, debuggers).
	{
		"WhoIsSethDaniel/mason-tool-installer.nvim",
		dependencies = { "williamboman/mason.nvim" },
		opts = {
			ensure_installed = {
				"stylua",
				"prettier",
				"shellcheck",
				"shfmt",
				"sql-formatter",
				"js-debug-adapter",
			},
		},
	},
}
