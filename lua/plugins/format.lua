return {
	{
		"stevearc/conform.nvim",
		event = { "BufWritePre" },
		cmd = { "ConformInfo" },
		keys = {
			{
				"<leader>fm",
				function()
					require("conform").format({ async = true, lsp_format = "fallback" })
				end,
				mode = "",
				desc = "Format buffer",
			},
		},
		opts = {
			formatters_by_ft = {
				c = { "clang_format" },
				cpp = { "clang_format" },
				lua = { "stylua" },
				rust = { "rustfmt" },
				python = { "ruff_format" },
				javascript = { "prettier" },
				javascriptreact = { "prettier" },
				typescript = { "prettier" },
				typescriptreact = { "prettier" },
				json = { "prettier" },
				jsonc = { "prettier" },
				scss = { "prettier" },
				yaml = { "prettier" },
				sh = { "shfmt" },
				bash = { "shfmt" },
				sql = { "sql_formatter" },
				html = { "prettier" },
				css = { "prettier" },
				markdown = { "prettier" },
			},
			formatters = {
				-- 4-space indent, matching the rest of the config.
				shfmt = {
					prepend_args = { "-i", "4", "-ci" },
				},
				clang_format = {
					-- Uses the nearest .clang-format (~/.clang-format is the global default).
					prepend_args = { "--style=file", "--fallback-style=llvm" },
				},
			},
			format_on_save = {
				timeout_ms = 500,
				lsp_format = "fallback",
			},
		},
	},
}
