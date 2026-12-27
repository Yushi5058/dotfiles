local jdtls = require("jdtls")
local home = vim.env.HOME or vim.fn.expand("~")
local system_tools = require("core.system_tools")
local jdtls_root = system_tools.paths.jdtls

system_tools.ensure({ "jdtls", "java_debug" })

if vim.fn.isdirectory(jdtls_root) == 0 then
	vim.notify("jdtls not found at " .. jdtls_root .. ". Install the system jdtls package.", vim.log.levels.WARN)
	return
end

local launcher_jar = vim.fn.glob(jdtls_root .. "/plugins/org.eclipse.equinox.launcher_*.jar", true, true)[1]
if not launcher_jar then
	vim.notify("jdtls launcher jar not found under " .. jdtls_root, vim.log.levels.WARN)
	return
end

local os_config = "config_linux"
if vim.fn.has("mac") == 1 then
	os_config = "config_mac"
elseif vim.fn.has("win32") == 1 then
	os_config = "config_win"
end

local config_dir = jdtls_root .. "/" .. os_config
local lombok_path = jdtls_root .. "/lombok.jar"

local project_root = jdtls.setup.find_root({ ".git", "mvnw", "gradlew", "pom.xml", "build.gradle" })

if not project_root then
	-- Fallback to current directory for single files
	project_root = vim.fn.getcwd()
end

-- Check if jdtls already running for this project
local project_name = vim.fn.fnamemodify(project_root, ":p:h:t")
local instance_key = "jdtls_" .. project_name

local workspace_dir = home .. "/.cache/jdtls/workspace/" .. project_name

local cmd = {
	"java",
	"-Declipse.application=org.eclipse.jdt.ls.core.id1",
	"-Dosgi.bundles.defaultStartLevel=4",
	"-Declipse.product=org.eclipse.jdt.ls.core.product",
	"-Dlog.protocol=true",
	"-Dlog.level=ALL",
	"-Xmx1g",
	"--add-modules=ALL-SYSTEM",
	"--add-opens",
	"java.base/java.util=ALL-UNNAMED",
	"--add-opens",
	"java.base/java.lang=ALL-UNNAMED",
}
if vim.fn.filereadable(lombok_path) == 1 then
	table.insert(cmd, "-javaagent:" .. lombok_path)
end
vim.list_extend(cmd, {
	"-jar",
	launcher_jar,
	"-configuration",
	config_dir,
	"-data",
	workspace_dir,
})

local config = {
	cmd = cmd,
	root_dir = project_root,
	handlers = {
		["$/progress"] = function() end,
	},
	settings = {
		java = {
			signatureHelp = { enabled = true },
			contentProvider = { preferred = "fernflower" },
		},
	},
}

-- Java debugger bundle from the system java-debug package (AUR PKGBUILD path).
-- The separate java-test jar bundle has no system package; test keymaps were
-- removed with Mason.
local debug_jar = {}
local debug_path = system_tools.paths.java_debug
if vim.fn.filereadable(debug_path) == 1 then
	debug_jar = { debug_path }
end

local bundles = {}
vim.list_extend(bundles, debug_jar)

-- Spring Boot jdtls extension jars (from spring-boot.nvim): adds Spring
-- dependency completion and Spring-aware code actions to jdtls.
if pcall(require, "spring_boot") then
	vim.list_extend(bundles, require("spring_boot").java_extensions())
end

config.init_options = { bundles = bundles }

-- DAP: java-debug-adapter is loaded as a jdtls bundle, so breakpoints are
-- injected by the language server itself.
if #debug_jar > 0 then
	local dap = require("dap")
	require("jdtls").setup_dap({ hotcodereplace = "auto" })

	dap.configurations.java = {
		{
			type = "java",
			request = "launch",
			name = "Launch current file",
			mainClass = "${file}",
		},
		{
			type = "java",
			request = "launch",
			name = "Launch project main",
			mainClass = function()
				return vim.fn.input("Main class: ", vim.fn.expand("%:t:r"), "file")
			end,
		},
		{
			type = "java",
			request = "attach",
			name = "Attach to remote (5005)",
			hostName = "127.0.0.1",
			port = 5005,
		},
	}
end

local map = vim.keymap.set
map("n", "<A-o>", jdtls.organize_imports, { buffer = true, desc = "Organize Imports" })
map("n", "crv", jdtls.extract_variable, { buffer = true, desc = "Extract Variable" })
map("v", "crv", function()
	jdtls.extract_variable(true)
end, { buffer = true, desc = "Extract Variable" })
map("n", "crc", jdtls.extract_constant, { buffer = true, desc = "Extract Constant" })
map("v", "crc", function()
	jdtls.extract_constant(true)
end, { buffer = true, desc = "Extract Constant" })
map("v", "crm", function()
	jdtls.extract_method(true)
end, { buffer = true, desc = "Extract Method" })
map("n", "<leader>rn", vim.lsp.buf.rename, { buffer = true, desc = "Rename Symbol" })

jdtls.start_or_attach(config)
