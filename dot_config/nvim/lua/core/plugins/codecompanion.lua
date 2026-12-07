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
		{ "<leader>ao", "<cmd>CodeCompanionChat adapter=opencode<cr>", mode = { "n", "v" }, desc = "AI: OpenCode chat (writes code)" },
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
							opts = {
								stream = true,
							},
							parameters = {
								stream_options = {
									include_usage = true,
								},
							},
							schema = {
								model = {
									-- Neon slug verified live from /v1/models (Google AI Pro account).
									default = "gemini-neon",
									-- Account's real model set; upstream's static gemini-3-* list is
									-- not served here. Swap freely — unknown slugs fall back to
									-- Google's default server-side.
									choices = { "gemini-neon", "gemini-4-hydrogen", "gemini-carbon", "gemini-auto" },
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

		-- 2. Track Gemini token counts from CodeCompanion events/requests

		local function is_gemini_adapter(adapter)
			if not adapter then
				return false
			end
			local name = type(adapter) == "table" and (adapter.name or adapter.formatted_name) or tostring(adapter)
			return string.find(string.lower(name), "gemini", 1, true) ~= nil
		end

		local group = vim.api.nvim_create_augroup("GeminiCodeCompanionTokens", { clear = true })

		vim.api.nvim_create_autocmd("User", {
			group = group,
			pattern = { "CodeCompanionRequestFinished", "CodeCompanionChatDone" },
			callback = function(args)
				local data = args.data or {}
				local bufnr = data.bufnr
				if not bufnr or not vim.api.nvim_buf_is_valid(bufnr) then
					return
				end

				local ok, chat_mod = pcall(require, "codecompanion.interactions.chat")
				local chat = ok and chat_mod.buf_get_chat and chat_mod.buf_get_chat(bufnr) or nil
				local adapter = data.adapter or (chat and chat.adapter)
				if not is_gemini_adapter(adapter) then
					return
				end

				local usage = data.usage or (data.response and data.response.usage)
				local total = type(usage) == "table" and (usage.total_tokens or usage.prompt_tokens)
					or (chat and chat.tokens)
				if tonumber(total) then
					vim.b[bufnr].gemini_tokens = tonumber(total)
				end
			end,
		})
	end,
}
