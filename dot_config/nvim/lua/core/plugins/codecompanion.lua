-- CodeCompanion: AI chat/inline via the local OpenAI-compatible Gemini web
-- proxy (http://localhost:8100/v1). No real API key needed.
--
-- OpenRouter is available as a second, opt-in adapter (<leader>ar) for when
-- the Gemini proxy is idle-blocked or a specific hosted model is wanted. Its
-- key is never committed: export OPENROUTER_API_KEY in
-- ~/.config/zsh/conf.d/99-secrets.zsh (chezmoi-ignored, see .chezmoiignore).
-- Model override: OPENROUTER_MODEL (defaults to codecompanion's openrouter
-- adapter default; choices are fetched live from the OpenRouter models API).
--
-- Keymaps: <leader>a* for chat/actions/inline, <leader>ga to send a visual
-- selection to the chat (<leader>g* is taken by the snacks GitHub pickers,
-- ga was free). <leader>ag toggles the Gemini idle state: Gemini serves one
-- chat at a time, so requests are held back while the web chat (Floorp) is
-- focused to avoid colliding with the browser session.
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
		{ "<leader>ar", function()
				local key = vim.env.OPENROUTER_API_KEY
				if not key or key == "" then
					vim.notify(
						"OPENROUTER_API_KEY is not set. Add it to ~/.config/zsh/conf.d/99-secrets.zsh "
							.. "as: export OPENROUTER_API_KEY=... then restart Neovim "
							.. "(it inherits the environment at startup).",
						vim.log.levels.ERROR,
						{ title = "CodeCompanion" }
					)
					return
				end
				vim.cmd("CodeCompanionChat adapter=openrouter")
			end, mode = { "n", "v" }, desc = "AI: OpenRouter chat" },
		{ "<leader>ag", function()
				local cur = vim.g.codecompanion_gemini_idle
				local next_, label
				if cur == nil then
					next_, label = true, "paused"
				elseif cur == true then
					next_, label = false, "forced active (ignores Floorp focus)"
				else
					next_, label = nil, "auto (pauses while Floorp is focused)"
				end
				vim.g.codecompanion_gemini_idle = next_
				vim.notify("Gemini: " .. label, vim.log.levels.INFO, { title = "CodeCompanion" })
			end, mode = { "n", "v" }, desc = "AI: toggle Gemini idle" },
		{ "<leader>ga", "<cmd>CodeCompanionChat Add<cr>", mode = "v", desc = "AI: add selection to chat" },
	},
	config = function()
		-- Gemini serves one chat at a time: while the web chat is in use in
		-- Floorp, codecompanion must stay idle or Google flags the account
		-- (canned "hard time fulfilling" refusals). State:
		--   vim.g.codecompanion_gemini_idle = nil   auto (pause when Floorp focused)
		--                                     = true  always paused
		--                                     = false never paused (override)
		-- Focus detection never blocks prompt sends: swaymsg runs async with a
		-- 1 s kill-timeout and the last known focus is served from a 500 ms
		-- cache. First call / parse failure = nil = "not floorp" = request
		-- allowed (fail open); the cache is warmed once at config time.
		local focus_cache = { id = nil, ts = 0, inflight = false }
		local function parse_focus_id(stdout)
			if not stdout or stdout == "" then
				return nil
			end
			local okj, tree = pcall(vim.json.decode, stdout)
			if not okj or type(tree) ~= "table" then
				return nil
			end
			local function find_focused(node)
				if type(node) ~= "table" then
					return nil
				end
				if node.focused then
					return node
				end
				for _, list in ipairs({ node.nodes, node.floating_nodes }) do
					for _, child in ipairs(list or {}) do
						local hit = find_focused(child)
						if hit then
							return hit
						end
					end
				end
				return nil
			end
			local focused = find_focused(tree)
			if not focused then
				return ""
			end
			local props = focused.window_properties or {}
			return string.lower(table.concat({ focused.app_id or "", props.class or "", props.instance or "" }, " "))
		end
		local function floorp_focused()
			if not vim.env.SWAYSOCK then
				return false
			end
			local now = vim.uv.hrtime() / 1e6
			if focus_cache.id and now - focus_cache.ts < 500 then
				return focus_cache.id:find("floorp", 1, true) ~= nil
			end
			if not focus_cache.inflight then
				focus_cache.inflight = true
				vim.system({ "swaymsg", "-t", "get_tree" }, { text = true, timeout = 1000 }, function(res)
					focus_cache.inflight = false
					if res and res.code == 0 then
						local id = parse_focus_id(res.stdout)
						if id then
							focus_cache.id = id
							focus_cache.ts = vim.uv.hrtime() / 1e6
						end
					end
				end)
			end
			return focus_cache.id ~= nil and focus_cache.id:find("floorp", 1, true) ~= nil
		end
		floorp_focused() -- warm the cache while the user is still typing

		local function gemini_idle_reason()
			if vim.g.codecompanion_gemini_idle == true then
				return "paused (<leader>ag to change)"
			end
			if vim.g.codecompanion_gemini_idle == false then
				return nil
			end
			if floorp_focused() then
				return "Floorp focused - web chat in use, one chat at a time (<leader>ag to override)"
			end
			return nil
		end

		require("codecompanion").setup({
			adapters = {
				-- The opencode ACP adapter ships no `schema`, so codecompanion's
				-- context probe (manages_own_context -> model_choice) indexes a nil
				-- `schema` and logs "[Context Management] Failed to resolve model".
				-- opts.compaction == false is the guard shared.manages_own_context
				-- checks FIRST (adapters/shared.lua:95), so it returns before
				-- model_choice is ever called. ACP sessions never run codecompanion's
				-- compaction anyway (context_management.apply returns early for
				-- adapter.type == "acp"), and with no schema input_limit is nil, so
				-- messages are never falsely rejected as too big either.
				acp = {
					extend = {
						opencode = { opts = { compaction = false } },
					},
				},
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
								---Hold requests back while the Gemini web chat is in use
								---(one chat at a time per account) instead of colliding
								---with the browser session.
								---@param client CodeCompanion.HTTPClient
								---@param payload table
								---@param actions table
								---@param req_opts? table
								request = function(client, payload, actions, req_opts)
									local reason = gemini_idle_reason()
									if reason then
										local msg = "Gemini idle: " .. reason
										vim.notify(msg, vim.log.levels.WARN, { title = "CodeCompanion" })
										return actions.callback({ message = msg }, nil)
									end
									-- Not idle: run codecompanion's default HTTP request with
									-- this hook bypassed for the duration of the call. Lua
									-- runs this hook to completion without yielding (curl
									-- dispatch is async), so capturing the hook on entry and
									-- restoring it after pcall stays correct even for
									-- overlapping requests. The actions.callback spy records
									-- whether the HTTP layer already answered, so the pcall
									-- error path can never double-finish a request.
									local http = require("codecompanion.http")
									local adapter_opts = client.adapter and client.adapter.opts
									local hooked = adapter_opts and adapter_opts.request
									if hooked then
										adapter_opts.request = nil
									end
									local answered = false
									local spy = setmetatable({
										callback = function(...)
											answered = true
											return actions.callback(...)
										end,
									}, { __index = actions })
									local ok, res = pcall(http.request, client, payload, spy, req_opts)
									if hooked then
										adapter_opts.request = hooked
									end
									if not ok and not answered then
										return actions.callback({ message = tostring(res) }, nil)
									end
									return res
								end,
							},
							parameters = {
								stream_options = {
									include_usage = true,
								},
							},
							schema = {
								model = {
									-- Account's real registry, verified live against a fresh
									-- authenticated session: neon / hydrogen / auto all generate,
									-- gemini-carbon does not exist. Unknown slugs are mapped to
									-- gemini-4-hydrogen server-side (see gemini-proxy-launcher.py).
									default = "gemini-neon",
									choices = { "gemini-neon", "gemini-4-hydrogen", "gemini-auto" },
								},
							},
						})
					end,
					---Hosted multi-model gateway, used on demand (<leader>ar). The
					---built-in adapter already resolves env.api_key from
					---OPENROUTER_API_KEY; this extension only lets OPENROUTER_MODEL
					---pin the default model without editing config, and keeps the
					---chat/inline defaults on the local Gemini proxy.
					openrouter = function()
						local model = vim.env.OPENROUTER_MODEL
						---Built first, then extended: passing `schema = nil` would add a
						---dead key and leave the default-model override unreadable.
						local opts = {
							env = {
								api_key = "OPENROUTER_API_KEY",
							},
						}
						if model and model ~= "" then
							opts.schema = { model = { default = model } }
						end
						return require("codecompanion.adapters").extend("openrouter", opts)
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
