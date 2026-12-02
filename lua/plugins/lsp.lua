return {

	{
		"williamboman/mason.nvim",
		build = ":MasonUpdate",
		config = true,
	},

	{
		"williamboman/mason-lspconfig.nvim",
		dependencies = { "williamboman/mason.nvim" },

		config = function()
			require("mason-lspconfig").setup({
				ensure_installed = {
					"lua_ls",
					"pyright",
					"ruff",
					"html",
					"cssls",
					"ts_ls",
					"eslint",
					"emmet_language_server",
					"tailwindcss",
					"jsonls",
					"marksman",
					"bashls",
					"texlab",
				},
				-- Configured explicitly via vim.lsp.config / vim.lsp.enable below.
				automatic_enable = false,
			})
		end,
	},

	{
		"neovim/nvim-lspconfig",
		dependencies = {
			"hrsh7th/cmp-nvim-lsp",
			"p00f/clangd_extensions.nvim",
			"b0o/SchemaStore.nvim", -- JSON schemas for package.json, tsconfig.json, ...
		},

		config = function()
			local capabilities = require("cmp_nvim_lsp").default_capabilities()
			capabilities.general = capabilities.general or {}
			capabilities.general.positionEncodings = { "utf-16" }

			if vim.fn.exists(":LspInfo") == 0 then
				vim.api.nvim_create_user_command("LspInfo", function()
					vim.cmd("checkhealth vim.lsp")
				end, { desc = "Show LSP health information" })
			end

			-- Neovim 0.11+ turns virtual_text off by default; show errors inline.
			vim.diagnostic.config({
				virtual_text = { spacing = 2, source = "if_many", prefix = "●" },
				severity_sort = true,
				underline = true,
				update_in_insert = false,
				float = { border = "rounded", source = true },
			})

			vim.api.nvim_create_autocmd("LspAttach", {
				group = vim.api.nvim_create_augroup("nulldebaser_lsp_attach", { clear = true }),
				callback = function(ev)
					local function map(mode, lhs, rhs, desc)
						vim.keymap.set(mode, lhs, rhs, { buffer = ev.buf, desc = desc })
					end

					-- Diagnostics live on <leader>e; K is always documentation.
					map("n", "K", function()
						vim.lsp.buf.hover({ border = "rounded" })
					end, "LSP: hover docs")
					map("i", "<C-s>", function()
						vim.lsp.buf.signature_help({ border = "rounded" })
					end, "LSP: signature help")
					map("n", "gd", vim.lsp.buf.definition, "LSP: go to definition")
					-- Neovim 0.12 defaults also exist: grr / grn / gra / gri / gO
					map("n", "<leader>rn", vim.lsp.buf.rename, "LSP: rename")
					map("n", "<leader>ca", vim.lsp.buf.code_action, "LSP: code action")

					local client = vim.lsp.get_client_by_id(ev.data.client_id)
					if client and client.name == "clangd" then
						map("n", "<leader>o", "<cmd>ClangdSwitchSourceHeader<CR>", "C/C++: switch header/source")
					end

					if client and client.name == "rust-analyzer" then
						local function rust(cmd)
							return function()
								vim.cmd.RustLsp(cmd)
							end
						end
						-- Overrides of the generic maps above, with rust-analyzer extras.
						map("n", "K", rust({ "hover", "actions" }), "Rust: hover actions")
						map("n", "<leader>ca", rust("codeAction"), "Rust: code action (grouped)")
						-- Learning aids
						map("n", "<leader>ce", rust({ "explainError", "current" }), "Rust: explain error (E-code docs)")
						map("n", "<leader>cr", rust({ "renderDiagnostic", "current" }), "Rust: full cargo-style diagnostic")
						map("n", "<leader>cm", rust("expandMacro"), "Rust: expand macro")
						map("n", "<leader>cD", rust("openDocs"), "Rust: open docs.rs for symbol")
						map("n", "<leader>cc", rust("openCargo"), "Rust: open Cargo.toml")
						-- Run/test/debug targets (run & test go to the tmux pane)
						map("n", "<leader>rR", rust("runnables"), "Rust: pick runnable")
						map("n", "<leader>rt", rust("testables"), "Rust: pick test")
						map("n", "<leader>rT", rust({ "run" }), "Rust: run/test under cursor")
						map("n", "<leader>rd", rust("debuggables"), "Rust: pick debuggable")
					end

					-- Inlay hints: inferred types (Rust), parameter names (C/C++).
					if client and client:supports_method("textDocument/inlayHint") then
						vim.lsp.inlay_hint.enable(true, { bufnr = ev.buf })
						map("n", "<leader>ih", function()
							local on = vim.lsp.inlay_hint.is_enabled({ bufnr = ev.buf })
							vim.lsp.inlay_hint.enable(not on, { bufnr = ev.buf })
						end, "LSP: toggle inlay hints")
					end
				end,
			})

			local servers = {
				-- Neovim API types come from lazydev.nvim (plugins/lang.lua).
				lua_ls = {
					capabilities = capabilities,
				},
				pyright = {
					capabilities = capabilities,
					-- Point pyright at the project's .venv (or the activated venv) so
					-- imports of packages installed there resolve without `source`.
					settings = { python = {} },
					before_init = function(_, config)
						local py = require("nulldebaser.project").venv_python(config.root_dir)
						if py then
							-- Mutate in place: the client already holds this table.
							config.settings = config.settings or {}
							config.settings.python = config.settings.python or {}
							config.settings.python.pythonPath = py
						end
					end,
				},
				ruff = {
					capabilities = capabilities,
					on_attach = function(client)
						client.server_capabilities.documentFormattingProvider = false
					end,
				},
				html = {
					capabilities = capabilities,
				},
				cssls = {
					capabilities = capabilities,
				},
				ts_ls = {
					capabilities = capabilities,
				},
				-- Lints JS/TS with the project's eslint config (no-op without one).
				-- :LspEslintFixAll fixes everything fixable.
				eslint = {
					capabilities = capabilities,
				},
				-- Emmet abbreviations as completions: ul>li*3 -> list.
				emmet_language_server = {
					capabilities = capabilities,
				},
				-- Only attaches in projects that use Tailwind.
				tailwindcss = {
					capabilities = capabilities,
				},
				jsonls = {
					capabilities = capabilities,
					settings = {
						json = {
							schemas = require("schemastore").json.schemas(),
							validate = { enable = true },
						},
					},
				},
				marksman = {
					capabilities = capabilities,
				},
				-- Uses shellcheck (installed by mason-tool-installer) for linting.
				bashls = {
					capabilities = capabilities,
				},
				texlab = {
					capabilities = capabilities,
				},
				clangd = {
					capabilities = capabilities,
					-- System clangd (pacman `clang`) so it matches clang-tidy/clang-format.
					cmd = {
						vim.fn.executable("/usr/bin/clangd") == 1 and "/usr/bin/clangd" or "clangd",
						"--background-index",
						"--clang-tidy",
						"--completion-style=detailed",
						"--header-insertion=never",
						"--fallback-style=llvm",
					},
				},
			}

			require("clangd_extensions").setup()

			for name, config in pairs(servers) do
				vim.lsp.config(name, config)
			end
			vim.lsp.enable(vim.tbl_keys(servers))
		end,
	},

	{
		"hrsh7th/nvim-cmp",
		dependencies = {
			"hrsh7th/cmp-nvim-lsp",
			"hrsh7th/cmp-buffer",
			"hrsh7th/cmp-path",
			"saadparwaiz1/cmp_luasnip",
			"L3MON4D3/LuaSnip",
			"onsails/lspkind.nvim",
			"rafamadriz/friendly-snippets",
			"kristijanhusak/vim-dadbod-completion",
		},

		config = function()
			local cmp = require("cmp")
			local luasnip = require("luasnip")
			local lspkind = require("lspkind")

			require("luasnip.loaders.from_vscode").lazy_load()

			cmp.setup({
				snippet = {
					expand = function(args)
						luasnip.lsp_expand(args.body)
					end,
				},

				mapping = cmp.mapping.preset.insert({
					-- Jump between snippet placeholders (e.g. after expanding `for`).
					["<C-l>"] = cmp.mapping(function(fallback)
						if luasnip.expand_or_locally_jumpable() then
							luasnip.expand_or_jump()
						else
							fallback()
						end
					end, { "i", "s" }),
					["<C-h>"] = cmp.mapping(function(fallback)
						if luasnip.locally_jumpable(-1) then
							luasnip.jump(-1)
						else
							fallback()
						end
					end, { "i", "s" }),

					["<Tab>"] = cmp.mapping(function(fallback)
						if cmp.visible() then
							cmp.select_next_item()
						else
							fallback()
						end
					end, { "i", "s" }),

					["<S-Tab>"] = cmp.mapping(function(fallback)
						if cmp.visible() then
							cmp.select_prev_item()
						else
							fallback()
						end
					end, { "i", "s" }),

					["<CR>"] = cmp.mapping.confirm({ select = false }), -- only confirm an item you picked
					["<C-Space>"] = cmp.mapping.complete(),
				}),

				sources = {
					{ name = "lazydev", group_index = 0 }, -- Neovim API completion in Lua
					{ name = "nvim_lsp" },
					{ name = "buffer" },
					{ name = "path" },
					{ name = "luasnip" },
				},

				formatting = {
					format = lspkind.cmp_format(),
				},
			})

			cmp.setup.filetype({ "sql", "mysql", "plsql" }, {
				sources = {
					{ name = "vim-dadbod-completion" },
					{ name = "buffer" },
				},
			})
		end,
	},
}
