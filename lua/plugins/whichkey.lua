-- Press <leader> and wait: a popup lists what every key does (from each map's desc).
return {
	"folke/which-key.nvim",
	version = "^3",
	event = "VeryLazy",
	opts = {
		preset = "helix",
		delay = 400,
		spec = {
			{ "<leader>c", group = "code / cmake" },
			{ "<leader>D", group = "debug" },
			{ "<leader>f", group = "find / format" },
			{ "<leader>g", group = "git" },
			{ "<leader>i", group = "inlay hints" },
			{ "<leader>l", group = "lsp" },
			{ "<leader>p", group = "project" },
			{ "<leader>q", group = "query (databases)" },
			{ "<leader>r", group = "run / rename" },
			{ "<leader>t", group = "tabs" },
		},
	},
	keys = {
		{ "<leader>?", function() require("which-key").show({ global = false }) end, desc = "Buffer-local keymaps" },
	},
}
