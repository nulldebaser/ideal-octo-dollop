-- Rust: rustaceanvim owns rust-analyzer (don't also enable it via lspconfig).
-- Buffer keymaps for Rust live in the LspAttach handler in plugins/lsp.lua.

--- Run rustaceanvim runnables/testables in the tmux pane (see nulldebaser.runner).
local tmux_executor = {
	execute_command = function(cmd, args, cwd, opts)
		local parts = {}
		for k, v in pairs((opts and opts.env) or {}) do
			table.insert(parts, k .. "=" .. vim.fn.shellescape(v))
		end
		table.insert(parts, cmd)
		for _, a in ipairs(args) do
			table.insert(parts, vim.fn.shellescape(a))
		end
		require("nulldebaser.runner").send(cwd or vim.fn.getcwd(), table.concat(parts, " "))
	end,
}

return {
	{
		"mrcjkb/rustaceanvim",
		version = "^9",
		lazy = false, -- it is a filetype plugin and lazy-loads itself
		init = function()
			-- ~/.local/bin/rust-analyzer is a link to rustup, so the server always
			-- matches the project's toolchain (Mason's would come first on PATH).
			local ra = vim.fn.expand("~/.local/bin/rust-analyzer")
			vim.g.rustaceanvim = {
				tools = {
					executor = tmux_executor,
					test_executor = tmux_executor,
					enable_clippy = true, -- clippy lints on save
					float_win_config = { border = "rounded" },
				},
				server = {
					cmd = vim.fn.executable(ra) == 1 and { ra } or nil,
					default_settings = {
						["rust-analyzer"] = {
							check = { command = "clippy" },
							inlayHints = {
								closureReturnTypeHints = { enable = "with_block" },
								lifetimeElisionHints = { enable = "skip_trivial" },
							},
						},
					},
				},
				-- dap: codelldb from Mason is detected automatically.
			}
		end,
	},
	{
		"saecki/crates.nvim",
		version = "^0.7",
		event = { "BufRead Cargo.toml" },
		opts = {
			completion = { crates = { enabled = true } },
			-- In-process LSP: completion (via cmp-nvim-lsp), hover (K), code actions.
			lsp = { enabled = true, actions = true, completion = true, hover = true },
		},
	},
}
