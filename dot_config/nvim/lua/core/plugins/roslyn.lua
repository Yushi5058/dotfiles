-- C# / Razor language server: Roslyn (the one shipped with the VS Code C#
-- extension), replacing OmniSharp.
--
-- Not lazy-loaded on FileType: the plugin's own plugin/roslyn.lua calls
-- vim.lsp.enable("roslyn") at load time, so deferring it to `ft` would miss the
-- buffer that triggered the load.
--
-- Server binary is the global dotnet tool (`dotnet tool install -g
-- roslyn-language-server`, ~/.dotnet/tools on PATH). Its runtimeconfig targets
-- net10.0 with rollForward=Major, so a newer SDK runtime keeps it working
-- without keeping the 10.x runtime around.
return {
	"seblyng/roslyn.nvim",
	opts = {
		-- The server does the file watching itself; Neovim's watcher and
		-- Roslyn's would duplicate work on large solutions.
		filewatching = "roslyn",
	},
	config = function(_, opts)
		-- The server is a global dotnet tool; a missing binary would otherwise
		-- only show up as "no LSP" on the first C# buffer.
		if vim.fn.executable("roslyn-language-server") ~= 1 then
			vim.notify(
				"roslyn.nvim: roslyn-language-server not found on PATH. Install it with:\n"
					.. "  dotnet tool install -g roslyn-language-server --prerelease",
				vim.log.levels.WARN,
				{ title = "roslyn.nvim" }
			)
		end
		-- Merged into the plugin's own vim.lsp.config("roslyn", …) call.
		vim.lsp.config("roslyn", {
			settings = {
				["csharp|formatting"] = {
					-- Same behaviour the OmniSharp setup had.
					dotnet_organize_imports_on_format = true,
				},
				["csharp|background_analysis"] = {
					-- Whole-solution analysis burns CPU on big solutions; the
					-- previous setup was open-file based too.
					dotnet_analyzer_diagnostics_scope = "openFiles",
					dotnet_compiler_diagnostics_scope = "openFiles",
				},
			},
		})
		require("roslyn").setup(opts)
	end,
}
