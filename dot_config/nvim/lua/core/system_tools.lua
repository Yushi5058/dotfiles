-- Local Mason replacement: map Neovim's external tools to system packages and
-- install missing ones through pacman/paru/npm instead of ~/.local/share/nvim/mason.
-- Arch-specific by design: this dotfiles repo targets Arch/CachyOS.
local M = {}

M.paths = {
	jdtls = "/usr/share/java/jdtls",
	java_debug = "/usr/share/java-debug/com.microsoft.java.debug.plugin.jar",
}

M.tools = {
	bashls = { bin = "bash-language-server", pkg = "bash-language-server" },
	clangd = { bin = "clangd", pkg = "clang" },
	cssls = {
		bin = "vscode-css-language-server",
		pkg = "vscode-langservers-extracted",
		source = "aur",
	},
	emmet_language_server = {
		bin = "emmet-language-server",
		pkg = "emmet-language-server",
		source = "aur",
	},
	eslint = {
		bin = "vscode-eslint-language-server",
		pkg = "vscode-langservers-extracted",
		source = "aur",
	},
	google_java_format = { bin = "google-java-format", pkg = "google-java-format", source = "aur" },
	html = {
		bin = "vscode-html-language-server",
		pkg = "vscode-langservers-extracted",
		source = "aur",
	},
	java_debug = {
		path = M.paths.java_debug,
		pkg = "java-debug",
		source = "aur",
	},
	jdtls = { bin = "jdtls", pkg = "jdtls", source = "aur" },
	jsonls = {
		bin = "vscode-json-language-server",
		pkg = "vscode-langservers-extracted",
		source = "aur",
	},
	lemminx = { bin = "lemminx", pkg = "lemminx-bin", source = "aur" },
	ltex_ls_plus = { bin = "ltex-ls-plus", pkg = "ltex-ls-plus-bin", source = "aur" },
	lua_ls = { bin = "lua-language-server", pkg = "lua-language-server" },
	marksman = { bin = "marksman", pkg = "marksman" },
	phpactor = { bin = "phpactor", pkg = "phpactor-bin", source = "aur" },
	pyright = { bin = "pyright-langserver", pkg = "pyright" },
	ruff = { bin = "ruff", pkg = "ruff" },
	sqlls = { bin = "sql-language-server", pkg = "sql-language-server", source = "aur" },
	tailwindcss = { bin = "tailwindcss-language-server", pkg = "tailwindcss-language-server" },
	ts_ls = { bin = "typescript-language-server", pkg = "typescript-language-server" },
	twiggy_language_server = { bin = "twiggy-language-server", pkg = "twiggy-language-server", source = "npm" },
	volar = { bin = "vue-language-server", pkg = "vue-language-server" },
}

local function installed(tool)
	if tool.path then
		local stat = vim.uv.fs_stat(tool.path)
		return stat ~= nil and stat.type ~= "directory"
	end
	return tool.bin ~= nil and vim.fn.executable(tool.bin) == 1
end

local function notify(msg, level)
	vim.notify("system_tools: " .. msg, level or vim.log.levels.INFO, { title = "Neovim system tools" })
end

local function shell_join(argv)
	local out = {}
	for _, arg in ipairs(argv) do
		table.insert(out, vim.fn.shellescape(arg))
	end
	return table.concat(out, " ")
end

local function build_commands(groups)
	local cmds = {}
	if #groups.repo > 0 then
		table.insert(cmds, vim.list_extend({ "sudo", "pacman", "-S", "--noconfirm", "--needed" }, groups.repo))
	end
	if #groups.aur > 0 then
		if vim.fn.executable("paru") == 1 then
			-- No --skipreview: the terminal is interactive so PKGBUILD review
			-- and pacman/paru confirmations stay available.
			table.insert(cmds, vim.list_extend({ "paru", "-S", "--needed", "--removemake" }, groups.aur))
		else
			notify(
				"paru missing; cannot install AUR packages: " .. table.concat(groups.aur, ", "),
				vim.log.levels.ERROR
			)
			return {}
		end
	end
	if #groups.npm > 0 then
		table.insert(cmds, vim.list_extend({ "sudo", "npm", "install", "-g", "--no-audit", "--no-fund" }, groups.npm))
	end
	return cmds
end

local function run_in_terminal(cmds, on_done)
	local script = table.concat(vim.tbl_map(shell_join, cmds), " && ")
	local buf = vim.api.nvim_create_buf(false, true)
	vim.bo[buf].bufhidden = "wipe"
	local width = math.min(math.max(math.floor(vim.o.columns * 0.8), 60), 120)
	local height = math.min(math.max(math.floor(vim.o.lines * 0.4), 10), 24)
	local win = vim.api.nvim_open_win(buf, true, {
		relative = "editor",
		width = width,
		height = height,
		row = math.floor((vim.o.lines - height) / 2),
		col = math.floor((vim.o.columns - width) / 2),
		style = "minimal",
		border = "rounded",
		title = " System tool install ",
	})
	local ok, err = pcall(vim.fn.termopen, script, {
		on_exit = function(_, code)
			vim.schedule(function()
				if vim.api.nvim_win_is_valid(win) then
					vim.api.nvim_win_close(win, true)
				end
				if code ~= 0 then
					notify("install exited with code " .. code, vim.log.levels.ERROR)
				end
				on_done(code == 0)
			end)
		end,
	})
	if not ok then
		if vim.api.nvim_win_is_valid(win) then
			vim.api.nvim_win_close(win, true)
		end
		pcall(vim.api.nvim_buf_delete, buf, { force = true })
		notify("could not open installer terminal: " .. tostring(err), vim.log.levels.ERROR)
		on_done(false)
	end
end

--- Check the selected tool ids and install missing ones from system packages.
---@param ids string[]
---@param opts? { silent?: boolean }
function M.ensure(ids, opts)
	opts = opts or {}
	local missing = {}
	local groups = { repo = {}, aur = {}, npm = {} }
	local seen = { repo = {}, aur = {}, npm = {} }
	for _, id in ipairs(ids) do
		local tool = M.tools[id]
		if not tool then
			notify("unknown tool id: " .. id, vim.log.levels.WARN)
		elseif not installed(tool) then
			table.insert(missing, id)
			local source = tool.source or "repo"
			if tool.pkg and not seen[source][tool.pkg] then
				seen[source][tool.pkg] = true
				table.insert(groups[source], tool.pkg)
			end
		end
	end
	if #missing == 0 then
		return true
	end

	local cmds = build_commands(groups)
	local plan = #cmds > 0 and table.concat(vim.tbl_map(shell_join, cmds), " && ") or "(no package mapping)"
	if not opts.silent then
		notify("missing: " .. table.concat(missing, ", ") .. "\ninstall: " .. plan, vim.log.levels.WARN)
	end
	if #cmds == 0 or vim.g.system_tools_installing then
		return false
	end
	if #vim.api.nvim_list_uis() == 0 then
		return false
	end

	vim.g.system_tools_installing = true
	vim.schedule(function()
		local ok, err = pcall(function()
			run_in_terminal(cmds, function(success)
				vim.g.system_tools_installing = nil
				if success then
					notify("system tools ready; reopen the buffer or restart Neovim", vim.log.levels.INFO)
				end
			end)
		end)
		if not ok then
			vim.g.system_tools_installing = nil
			notify("could not start installer: " .. tostring(err), vim.log.levels.ERROR)
		end
	end)
	return false
end

vim.api.nvim_create_user_command("SystemToolsCheck", function()
	local missing = {}
	for id, tool in pairs(M.tools) do
		if not installed(tool) then
			table.insert(missing, id .. " (" .. (tool.pkg or tool.bin or tool.path or "?") .. ")")
		end
	end
	table.sort(missing)
	if #missing == 0 then
		notify("all registered tools are installed")
	else
		notify("missing: " .. table.concat(missing, ", "), vim.log.levels.WARN)
	end
end, { desc = "Check system tools used by Neovim" })

vim.api.nvim_create_user_command("SystemToolsSync", function()
	M.ensure(vim.tbl_keys(M.tools))
end, { desc = "Install missing Neovim system tools" })

return M
