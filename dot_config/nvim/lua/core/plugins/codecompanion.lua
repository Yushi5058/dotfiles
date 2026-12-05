-- CodeCompanion: AI chat/inline via the local OpenAI-compatible Gemini web
-- proxy (http://localhost:8100/v1). No real API key needed.
--
-- Keymaps: <leader>a* for chat/actions/inline, <leader>ga to send a visual
-- selection to the chat (<leader>g* is taken by the snacks GitHub pickers,
-- ga was free).
return {
	"olimorris/codecompanion.nvim",
	version = "^19.0.0",
	dependencies = {
		"nvim-lua/plenary.nvim",
	},
	cmd = {
		"CodeCompanion",
		"CodeCompanionChat",
		"CodeCompanionActions",
	},
	keys = {
		{ "<leader>ac", "<cmd>CodeCompanionChat Toggle<cr>", mode = { "n", "v" }, desc = "AI: chat toggle" },
		{ "<leader>aa", "<cmd>CodeCompanionActions<cr>", mode = { "n", "v" }, desc = "AI: actions palette" },
		{ "<leader>ai", "<cmd>CodeCompanion<cr>", mode = { "n", "v" }, desc = "AI: inline prompt" },
		{ "<leader>ga", "<cmd>CodeCompanionChat Add<cr>", mode = "v", desc = "AI: add selection to chat" },
	},
	config = function()
		require("codecompanion").setup({
			adapters = {
				http = {
					-- Local Gemini web proxy speaking the OpenAI Chat Completions API.
					gemini_web = function()
						return require("codecompanion.adapters").extend("openai_compatible", {
							formatted_name = "Gemini Web",
							env = {
								url = "http://localhost:8100/v1",
								chat_url = "/chat/completions",
								models_endpoint = "/models",
								api_key = "dummy-key", -- proxy needs no real key
							},
							schema = {
								model = {
									default = "gemini-web/gemini-3-pro",
									-- To swap models, list slugs from `curl localhost:8100/v1/models`
									-- e.g. "gemini-web/gemini-neon" or "gemini-web/gemini-hydrogen".
									choices = { "gemini-web/gemini-3-pro" },
								},
							},
						})
					end,
				},
			},
			interactions = {
				chat = { adapter = "gemini_web" },
				inline = { adapter = "gemini_web" },
			},
		})
	end,
}
