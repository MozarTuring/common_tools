--for windows
--mklink C:\Users\Mozar\AppData\Local\nvim\init.lua C:\Users\Mozar\BaiduSyncdisk\project\common_tools\init_nvim.lua

-- Disable netrw early, before any plugin loads (prevents duplicate explorer with neo-tree)
vim.g.loaded_netrw = 1
vim.g.loaded_netrwPlugin = 1

-- (moved after lazy.setup) vim.g.autoformat = false

local vim_version = vim.version()
--print(vim_version) it's not a string, although can print
local function isWindows()
	local uname = vim.loop.os_uname()
	return uname.sysname == "Windows" or uname.sysname == "Windows_NT"
end
is_win = isWindows()

local pkqMacHome = os.getenv("HOME")

if is_win then
	jwHomePath = "C:/Users/Mozar/BaiduSyncdisk/project"
else
	jwHomePath = "~"
end

local function directory_exists(dir_path)
	local stat = vim.loop.fs_stat(dir_path)
	return stat and stat.type == "directory"
end

local function file_exists(path)
	local stat = vim.loop.fs_stat(path)
	if stat and stat.type == "file" then
		return true
	else
		return false
	end
end

-- 基础设置

-- local tmp_path = jwHomePath .. '/nvim/vim_pack/autoload/plug.vim'
-- tmp = file_exists(tmp_path) -- will be false if using ~ rather than abs
-- if not tmp then
--     vim.cmd('!curl -fLo ' .. tmp_path .. ' --create-dirs https://raw.githubusercontent.com/junegunn/vim-plug/master/plug.vim')
-- end

if vim.fn.executable("rg") == 0 then
	vim.api.nvim_echo({
		{ "WARNING: ", "ErrorMsg" },
		{ "ripgrep (rg) not found. File search will not work properly.\n", "WarningMsg" },
		{ "Install with: brew install ripgrep\n\n", "Normal" },
		{ "Press any key to continue...", "Normal" },
	}, true, {})
	vim.fn.getchar()
end

local function python_package_exists(pkg)
	return os.execute("pip show " .. pkg .. " >/dev/null 2>&1") == 0
end

-- macneovim
local lazypath = vim.fn.stdpath("data") .. "/lazy/lazy.nvim"
if not (vim.uv or vim.loop).fs_stat(lazypath) then
	local lazyrepo = "https://github.com/folke/lazy.nvim.git"
	local out = vim.fn.system({ "git", "clone", "--filter=blob:none", "--branch=stable", lazyrepo, lazypath })
	if vim.v.shell_error ~= 0 then
		vim.api.nvim_echo({
			{ "Failed to clone lazy.nvim:\n", "ErrorMsg" },
			{ out, "WarningMsg" },
			{ "\nPress any key to exit..." },
		}, true, {})
		vim.fn.getchar()
		os.exit(1)
	end
end
vim.opt.rtp:prepend(lazypath)

require("lazy").setup({
	spec = {
		-- add LazyVim and import its plugins
		{
			"LazyVim/LazyVim",
			import = "lazyvim.plugins",
			version = "15.*",
			opts = { autoformat = false, colorscheme = "vscode" },
		},
		-- import/override with your plugins
		{ import = "plugins" },
		-- Disable LazyVim's gy LSP keymap so we can use it for buffer cycling
		{
			"neovim/nvim-lspconfig",
			opts = {
				servers = {
					["*"] = {
						keys = {
							{ "gy", false },
						},
					},
					pyright = {
						settings = {
							python = {
								analysis = {
									diagnosticSeverityOverrides = {
										reportPossiblyUnboundVariable = "none",
										reportMissingImports = "none",
										reportMissingModuleSource = "none",
									},
								},
							},
						},
					},
				},
			},
		},
		-- Always show the tab bar, even with one buffer
		{
			"akinsho/bufferline.nvim",
			opts = {
				options = {
					always_show_bufferline = true,
				},
			},
		},
		-- Show total lines in statusline (lualine), no time, no line:col
		{
			"nvim-lualine/lualine.nvim",
			opts = function(_, opts)
				-- Remove line:column (location) from the right side
				opts.sections.lualine_y = {}
				-- Replace lualine_z with only line/total (removes default time)
				opts.sections.lualine_z = {
					{
						function()
							return vim.fn.line(".") .. ":" .. vim.fn.col(".") .. "/" .. vim.fn.line("$")
						end,
					},
				}
			end,
		},
		-- Customize blink.cmp
		{
			"saghen/blink.cmp",
			version = "1.*",
			opts = function(_, opts)
				-- Show hidden files in path completion
				opts.sources = opts.sources or {}
				opts.sources.providers = opts.sources.providers or {}
				opts.sources.providers.path = opts.sources.providers.path or {}
				opts.sources.providers.path.opts = opts.sources.providers.path.opts or {}
				opts.sources.providers.path.opts.show_hidden_files_by_default = true

				-- Insert mode: Tab/S-Tab to navigate suggestions, Enter to confirm
				-- preselect=false ensures no item is auto-selected, must Tab first
				opts.completion = opts.completion or {}
				opts.completion.list = opts.completion.list or {}
				opts.completion.list.selection = { preselect = false, auto_insert = false }
				opts.keymap = opts.keymap or {}
				opts.keymap["<Tab>"] = { "select_next", "snippet_forward", "fallback" }
				opts.keymap["<S-Tab>"] = { "select_prev", "snippet_backward", "fallback" }
				opts.keymap["<CR>"] = { "accept", "fallback" }

				-- Disable cmdline completion entirely
				opts.cmdline = opts.cmdline or {}
				opts.cmdline.enabled = false
			end,
		},
		-- Disable noice.nvim to use built-in messages/cmdline
		{ "folke/noice.nvim", enabled = false },
		-- Disable neo-tree to avoid duplicate explorer with snacks.explorer
		{ "nvim-neo-tree/neo-tree.nvim", enabled = false },
		-- Configure snacks.explorer to show hidden/dot files, disable git icons
		{
			"folke/snacks.nvim",
			opts = function(_, opts)
				opts.notifier = opts.notifier or {}
				opts.notifier.timeout = 2000
				opts.styles = opts.styles or {}
				opts.styles.notification = opts.styles.notification or {}
				opts.styles.notification.wo = opts.styles.notification.wo or {}
				opts.styles.notification.wo.wrap = true

				local keys = vim.tbl_get(opts, "dashboard", "preset", "keys") or {}
				for _, k in ipairs(keys) do
					if k.key == "f" then
						k.action = function()
							PkqFindFiles()
						end
					end
				end

				opts.explorer = opts.explorer or {}
				opts.explorer.replace_netrw = false

				opts.picker = opts.picker or {}
				opts.picker.sources = opts.picker.sources or {}

				opts.picker.sources.files = opts.picker.sources.files or {}
				opts.picker.sources.files.win = opts.picker.sources.files.win or {}
				opts.picker.sources.files.win.input = opts.picker.sources.files.win.input or {}
				opts.picker.sources.files.win.input.keys = opts.picker.sources.files.win.input.keys or {}
				opts.picker.sources.files.win.input.keys["y"] = function()
					vim.defer_fn(function()
						local c = vim.fn.getcharstr()
						local pickers = Snacks.picker.get({ source = "files" })
						if #pickers == 0 then
							return
						end
						local item = pickers[1]:current()
						if not item or not item.file then
							return
						end
						if c == "y" then
							local name = vim.fn.fnamemodify(item.file, ":t")
							vim.fn.setreg("+", name)
							vim.notify("Copied name: " .. name)
						elseif c == "b" then
							local abs_path = vim.fn.fnamemodify(item.file, ":p")
							vim.fn.setreg("+", abs_path)
							vim.notify("Copied path: " .. abs_path)
						end
					end, 0)
				end

				opts.picker.sources.explorer = opts.picker.sources.explorer or {}
				local exp = opts.picker.sources.explorer
				exp.hidden = true
				exp.ignored = true
				exp.follow_file = true
				exp.git_status = false
				exp.git_untracked = false
				exp.diagnostics = false
				exp.auto_close = true
				exp.jump = { close = true }
				exp.matcher = { fuzzy = false }
				exp.win = exp.win or {}
				exp.win.list = exp.win.list or {}
				exp.win.list.keys = exp.win.list.keys or {}
				local keys = exp.win.list.keys

				keys["y"] = {
					function(self)
						vim.defer_fn(function()
							local c = vim.fn.getcharstr()
							local pickers = Snacks.picker.get({ source = "explorer" })
							if #pickers == 0 then
								return
							end
							local item = pickers[1]:current()
							if not item or not item.file then
								return
							end
							if c == "y" then
								local name = vim.fn.fnamemodify(item.file, ":t")
								vim.fn.setreg("+", name)
								vim.notify("Copied name: " .. name)
							elseif c == "b" then
								local abs_path = vim.fn.fnamemodify(item.file, ":p")
								vim.fn.setreg("+", abs_path)
								vim.notify("Copied path: " .. abs_path)
							end
						end, 0)
					end,
					desc = "yy=copy name, yb=copy abs path",
				}

				keys["c"] = {
					function(self)
						local pickers = Snacks.picker.get({ source = "explorer" })
						if #pickers == 0 then
							return
						end
						local picker = pickers[1]
						local item = picker:current()
						if not item or not item.file then
							return
						end
						local sel = vim.tbl_map(Snacks.picker.util.path, picker:selected())
						if #sel > 0 then
							local dir = picker:dir()
							Snacks.picker.util.copy(sel, dir)
							picker.list:set_selected()
							picker:find()
							return
						end
						local uv = vim.uv or vim.loop
						local cursor_dir
						if vim.fn.isdirectory(item.file) == 1 then
							cursor_dir = vim.fn.fnamemodify(item.file, ":p"):gsub("/$", "")
						else
							cursor_dir = vim.fn.fnamemodify(item.file, ":p:h")
						end
						Snacks.input({
							prompt = "Copy source path into " .. cursor_dir,
							completion = "file",
						}, function(value)
							if not value or value:find("^%s*$") then
								return
							end
							local src = vim.fs.normalize(vim.fn.expand(value))
							local src_stat = uv.fs_stat(src)
							if not src_stat then
								Snacks.notify.warn("Source not found:\n- `" .. src .. "`")
								return
							end
							local src_name = vim.fn.fnamemodify(src, ":t")
							local to = cursor_dir .. "/" .. src_name
							if uv.fs_stat(to) then
								Snacks.notify.warn("File already exists:\n- `" .. to .. "`")
								return
							end
							Snacks.picker.util.copy_path(src, to)
							local Tree = require("snacks.explorer.tree")
							local Actions = require("snacks.explorer.actions")
							Tree:open(to)
							Actions.update(picker, { target = to, refresh = true })
						end)
					end,
					desc = "Copy source into cursor dir",
				}

				keys["<cr>"] = {
					function()
						local pickers = Snacks.picker.get({ source = "explorer" })
						if #pickers == 0 then
							return
						end
						local picker = pickers[1]
						local item = picker:current()
						if not item or not item.file then
							return
						end
						if vim.fn.isdirectory(item.file) == 1 then
							picker:action("confirm")
							return
						end
						local file = item.file
						picker:close()
						local origin_buf = vim.api.nvim_get_current_buf()
						vim.cmd("edit " .. vim.fn.fnameescape(file))
						vim.schedule(function()
							local ok, bl = pcall(require, "bufferline")
							if not ok then
								return
							end
							local elems = bl.get_elements().elements
							local origin_pos = nil
							for i, e in ipairs(elems) do
								if e.id == origin_buf then
									origin_pos = i
									break
								end
							end
							if origin_pos then
								bl.move_to(origin_pos + 1)
							end
						end)
					end,
					desc = "Open file to the right in bufferline",
				}

				keys["d"] = {
					function()
						local pickers = Snacks.picker.get({ source = "explorer" })
						if #pickers == 0 then
							return
						end
						local picker = pickers[1]
						local item = picker:current()
						if not item or not item.file then
							return
						end
						local path = item.file
						local short = vim.fn.fnamemodify(path, ":~:.")
						local is_symlink = vim.uv.fs_lstat(path) and vim.uv.fs_lstat(path).type == "link"
						local action = is_symlink and "unlink" or "rm"
						vim.ui.input({ prompt = action .. " " .. short .. "? (y/N): " }, function(input)
							if input ~= "y" and input ~= "Y" then
								return
							end
							if is_symlink then
								local ok, err = vim.uv.fs_unlink(path)
								if not ok then
									vim.notify("unlink failed: " .. tostring(err), vim.log.levels.ERROR)
									return
								end
							else
								local shell = os.getenv("SHELL") or "bash"
								vim.fn.system(
									shell .. " -lic " .. vim.fn.shellescape("rm " .. vim.fn.shellescape(path))
								)
								if vim.v.shell_error ~= 0 then
									vim.notify("rm failed (exit " .. vim.v.shell_error .. ")", vim.log.levels.ERROR)
									return
								end
							end
							local full = vim.fn.fnamemodify(path, ":p")
							for _, buf in ipairs(vim.api.nvim_list_bufs()) do
								if vim.api.nvim_buf_get_name(buf) == full then
									local alt
									for _, b in ipairs(vim.api.nvim_list_bufs()) do
										if b ~= buf and vim.bo[b].buflisted then
											alt = b
											break
										end
									end
									for _, win in ipairs(vim.fn.win_findbuf(buf)) do
										vim.api.nvim_win_set_buf(win, alt or vim.api.nvim_create_buf(true, false))
									end
									pcall(vim.api.nvim_buf_delete, buf, { force = true })
								end
							end
							local Tree = require("snacks.explorer.tree")
							local Actions = require("snacks.explorer.actions")
							Actions.update(picker, { refresh = true })
						end)
					end,
					desc = "Delete with shell rm",
				}

				keys["p"] = "explorer_close"
				keys["r"] = "explorer_update"
			end,
		},
		{
			"stevearc/conform.nvim",
			event = { "BufReadPre" },
			cmd = { "ConformInfo" },
			opts = {
				format_on_save = false,
				formatters_by_ft = {
					python = { "black" },
					lua = { "stylua" },
					javascript = { "prettier" },
					typescript = { "prettier" },
					json = { "prettier" },
					yaml = { "prettier" },
					markdown = { "prettier" },
					tex = { "latexindent" },
				},
			},
		},
		{
			"pocco81/auto-save.nvim",
			opts = {
				execution_message = {
					message = "",
				},
				condition = function(buf)
					if not vim.api.nvim_buf_is_valid(buf) then
						return false
					end
					local bufname = vim.api.nvim_buf_get_name(buf)
					if bufname ~= "" and vim.fn.filereadable(bufname) == 0 then
						return false
					end
					local ext = vim.fn.expand("%:e")
					if ext == "tex" or ext == "bib" then
						return false
					end
					return true
				end,
			},
		},
		{ "Vigemus/iron.nvim" },
		{ "tpope/vim-fugitive" },
		{ "sindrets/diffview.nvim" },
		{
			"NeogitOrg/neogit",
			version = "3.*",
			dependencies = { "sindrets/diffview.nvim" },
			opts = {
				graph_style = "unicode",
				integrations = { diffview = true },
				commit_view = { kind = "tab" },
			},
			keys = {
				{
					"<leader>gg",
					function()
						local path = vim.fn.expand("%:p:h")
						if path == "" then
							path = vim.loop.cwd()
						end
						local git_dir = vim.fs.find(".git", { upward = true, path = path })[1]
						local cwd = git_dir and vim.fn.fnamemodify(git_dir, ":h") or vim.loop.cwd()
						require("neogit").open({ cwd = cwd })
					end,
					desc = "Neogit (closest repo)",
				},
			},
		},
		{ "iamcco/markdown-preview.nvim", build = "cd app && npx --yes yarn install" },
		-- Enable wrap in all Neogit buffers
		{
			"NeogitOrg/neogit",
			init = function()
				vim.api.nvim_create_autocmd({ "FileType", "BufEnter" }, {
					callback = function()
						local ft = vim.bo.filetype or ""
						local name = vim.api.nvim_buf_get_name(0)
						if ft:match("^Neogit") or ft:match("^neogit") or name:match("Neogit") then
							vim.wo.wrap = true
						end
					end,
				})
			end,
		},
		{ "HakonHarnes/img-clip.nvim" },
		{
			"lervag/vimtex",
			init = function()
				-- Each nvim keeps its own socket (v:servername). After a compile it records that socket under
				-- the document's real root path; skim_inverse.sh (Skim Cmd+Shift+click) looks up the clicked
				-- file's nearest recorded ancestor directory, or falls back to the last nvim that compiled.
				local skim_server_dir = "/tmp/nvim_vimtex_servers"
				local function register_skim_server()
					local vt = vim.b.vimtex
					if not (vt and vt.root) or vim.v.servername == "" then
						return
					end
					vim.fn.mkdir(skim_server_dir, "p")
					local root = vim.uv.fs_realpath(vt.root) or vt.root
					local key = root:gsub("/", "_")
					vim.fn.writefile({ vim.v.servername }, skim_server_dir .. "/" .. key)
					vim.fn.writefile({ vim.v.servername }, skim_server_dir .. "/last")
				end
				vim.g.vimtex_quickfix_mode = 0
				vim.g.vimtex_view_method = "skim"
				vim.g.vimtex_view_skim_sync = 1 -- forward sync (tex -> pdf)
				vim.g.vimtex_view_skim_activate = 1 -- bring Skim to the front on VimtexView
				vim.g.vimtex_compiler_method = "latexmk"
				local function get_latex_out_dir()
					local out_dir = vim.fn.expand("%:p:h") .. "/latex_compilation"
					vim.fn.mkdir(out_dir, "p")
					return out_dir
				end

				vim.g.vimtex_compiler_latexmk = {
					aux_dir = "latex_compilation",
					out_dir = "latex_compilation",
					continuous = 0, -- no file watching: edits outside nvim don't trigger a compile
					options = {
						"-synctex=1",
						"-interaction=nonstopmode",
						"-cd",
						"-e",
						"'$bibtex_use=2'", -- always run bibtex, so a missing .bib fails the compile
					},
				}

				vim.api.nvim_create_autocmd("User", {
					pattern = "VimtexEventInitPre",
					callback = function()
						local out_dir = get_latex_out_dir()
						local src_bbl = vim.fn.expand("%:p:r") .. ".bbl"
						local has_bib = false
						for _, line in ipairs(vim.api.nvim_buf_get_lines(0, 0, -1, false)) do
							line = line:gsub("^%%.*", ""):gsub("([^\\])%%.*", "%1")
							for names in line:gmatch("\\bibliography%s*{([^}]*)}") do
								for bib_name in names:gmatch("[^,%s]+") do
									local name = bib_name
									if not name:match("%.bib$") then
										name = name .. ".bib"
									end
									if name:sub(1, 1) ~= "/" then
										name = vim.fn.expand("%:p:h") .. "/" .. name
									end
									if vim.fn.filereadable(name) == 1 then
										has_bib = true
									end
								end
							end
						end
						local bibtex_use = "'$bibtex_use=2'"
						vim.b.pkq_shipped_bbl = nil
						if not has_bib and vim.fn.filereadable(src_bbl) == 1 then
							-- No .bib: each compile copies the shipped .bbl into the cleared build folder;
							-- bibtex_use=1 keeps latexmk from running bibtex or deleting it
							vim.b.pkq_shipped_bbl = src_bbl
							bibtex_use = "'$bibtex_use=1'"
						end
						-- Drop the PDF copy next to the tex file, so only a successful compile brings it back
						os.remove(vim.fn.expand("%:p:r") .. ".pdf")
						local cfg = {
							aux_dir = out_dir,
							out_dir = out_dir,
							continuous = 0,
							options = { "-synctex=1", "-interaction=nonstopmode", "-cd", "-e", bibtex_use },
						}
						vim.g.vimtex_compiler_latexmk = cfg
						vim.b.vimtex_compiler_latexmk = cfg
					end,
				})

				-- Open Skim and forward-sync after every successful compile
				vim.api.nvim_create_autocmd("User", {
					pattern = "PkqLatexCompileSuccess",
					callback = function()
						register_skim_server()
						local cur_out = (vim.b.vimtex_compiler_latexmk and vim.b.vimtex_compiler_latexmk.out_dir)
							or (vim.fn.expand("%:p:h") .. "/latex_compilation")
						vim.fn.system({
							"osascript",
							"-e",
							'tell application "Skim" to tell every document to revert',
						})
						vim.cmd("VimtexView")
						PkqSkimZoom()

						-- Copy the built PDF to the same directory as the tex file
						local vimtex_info = vim.b.vimtex
						if vimtex_info and vimtex_info.tex then
							local tex_dir = vim.fn.fnamemodify(vimtex_info.tex, ":h")
							local pdf_name = vim.fn.fnamemodify(vimtex_info.tex, ":t:r") .. ".pdf"
							local src = cur_out .. "/" .. pdf_name
							if vim.fn.filereadable(src) == 1 then
								vim.fn.system({ "cp", src, tex_dir .. "/" .. pdf_name })
							end
						end

						-- Clean up stale pdflatex<PID>.fls files left by crashed compiles
						local handle = io.popen('ls "' .. cur_out .. '"/pdflatex*.fls 2>/dev/null')
						if handle then
							for f in handle:lines() do
								os.remove(f)
							end
							handle:close()
						end

						vim.defer_fn(function()
							vim.cmd("echo ''")
						end, 2000)
					end,
				})

				-- Cross-process lock per output dir: when several nvims have the same file open, a change on
				-- disk makes all of them compile at once, and their pdflatex runs clobber each other's
				-- .synctex(busy), leaving no .synctex.gz (Skim inverse search then does nothing).
				-- The lock is stale when the nvim that took it no longer runs.
				local function take_compile_lock(out_dir)
					vim.fn.mkdir(out_dir, "p")
					local lock = out_dir .. "/.pkq_compile.lock"
					if not vim.uv.fs_mkdir(lock, 448) then
						local ok, lines = pcall(vim.fn.readfile, lock .. "/pid")
						local pid = ok and tonumber(lines[1] or "") or nil
						if pid and vim.uv.kill(pid, 0) == 0 then
							return nil
						end
						vim.fn.delete(lock, "rf")
						if not vim.uv.fs_mkdir(lock, 448) then
							return nil
						end
					end
					vim.fn.writefile({ tostring(vim.fn.getpid()) }, lock .. "/pid")
					return lock
				end

				-- Run latexmk ourselves and judge success by its exit code: vimtex judges by parsing
				-- the .log/.blg in the output dir, so a stale file from an earlier run can flip the verdict
				_G.PkqLatexCompile = function()
					local buf = vim.api.nvim_get_current_buf()
					local info = vim.b[buf].vimtex
					-- a .cls/.sty opened on its own is its own vimtex main file: nothing to compile
					if not info or vim.b[buf].pkq_latex_running or not (info.tex or ""):match("%.tex$") then
						return
					end
					local cfg = vim.b[buf].vimtex_compiler_latexmk or vim.g.vimtex_compiler_latexmk
					local cmd = { "latexmk", "-norc", "-pdf" }
					for _, opt in ipairs(cfg.options) do
						-- options carry shell quotes for vimtex's shell command; vim.system passes no shell
						table.insert(cmd, (opt:gsub("^'(.*)'$", "%1")))
					end
					local abs_out = cfg.out_dir:sub(1, 1) == "/" and cfg.out_dir
						or (vim.fn.fnamemodify(info.tex, ":h") .. "/" .. cfg.out_dir)
					-- an arXiv source whose 00README.json names this file as toplevel is compiled from that json's dir
					-- (its \input, \documentclass and \bibliography paths are relative to it), not from the tex dir
					local cwd = info.root
					local tex_real = vim.uv.fs_realpath(info.tex) or info.tex
					local dir = vim.fn.fnamemodify(tex_real, ":h")
					while dir ~= "/" do
						local readme = dir .. "/00README.json"
						if vim.fn.filereadable(readme) == 1 then
							local ok, meta = pcall(vim.json.decode, table.concat(vim.fn.readfile(readme), "\n"))
							for _, src in ipairs(ok and type(meta) == "table" and meta.sources or {}) do
								if src.usage == "toplevel" and dir .. "/" .. src.filename == tex_real then
									cwd = dir
									cmd = vim.tbl_filter(function(a)
										return a ~= "-cd"
									end, cmd)
								end
							end
							break
						end
						dir = vim.fn.fnamemodify(dir, ":h")
					end
					vim.list_extend(cmd, { "-outdir=" .. abs_out, info.tex })
					local lock = take_compile_lock(abs_out)
					if not lock then
						return
					end
					-- Start every compile from an empty build folder: files left by an earlier (killed or
					-- differently configured) run, e.g. a truncated .aux/.out or a stale .bbl, break the next one
					for name in vim.fs.dir(abs_out) do
						if name ~= ".pkq_compile.lock" then
							vim.fn.delete(abs_out .. "/" .. name, "rf")
						end
					end
					local shipped_bbl = vim.b[buf].pkq_shipped_bbl
					if shipped_bbl then
						local out_bbl = abs_out .. "/" .. vim.fn.fnamemodify(info.tex, ":t:r") .. ".bbl"
						vim.fn.writefile(vim.fn.readfile(shipped_bbl, "b"), out_bbl, "b")
					end
					vim.b[buf].pkq_latex_running = true
					vim.system(cmd, { cwd = cwd, env = { max_print_line = "2000" }, text = true }, function(res)
						vim.schedule(function()
							vim.fn.delete(lock, "rf")
							local out_file = abs_out .. "/latexmk_output.txt"
							local f = io.open(out_file, "w")
							if f then
								f:write((res.stdout or "") .. (res.stderr or ""))
								f:close()
							end
							if not vim.api.nvim_buf_is_valid(buf) then
								return
							end
							vim.b[buf].pkq_latex_running = false
							vim.api.nvim_buf_call(buf, function()
								if res.code == 0 then
									vim.notify("Compilation completed")
									vim.api.nvim_exec_autocmds("User", { pattern = "PkqLatexCompileSuccess" })
								else
									pcall(vim.fn["vimtex#qf#setqflist"])
									vim.notify(
										("Compilation failed (latexmk exit %d), output: %s"):format(res.code, out_file),
										vim.log.levels.WARN
									)
								end
							end)
						end)
					end)
				end

				-- Compile once on every save from nvim (continuous mode is off)
				vim.api.nvim_create_autocmd("BufWritePost", {
					pattern = "*.tex",
					callback = function()
						_G.PkqLatexCompile()
					end,
				})

				-- Compile once (same as \ll) when a tex file is opened
				vim.api.nvim_create_autocmd("User", {
					pattern = "VimtexEventInitPost",
					callback = function()
						if vim.bo.buftype ~= "" or vim.fn.filereadable(vim.fn.expand("%:p")) == 0 then
							return
						end
						-- \ll would go through vimtex's compiler and its log-based verdict
						vim.keymap.set(
							"n",
							"<localleader>ll",
							_G.PkqLatexCompile,
							{ buffer = true, desc = "latexmk compile" }
						)
						if _G.pkq_skim_inverse then
							return
						end
						_G.PkqLatexCompile()
					end,
				})

				-- Compile whenever a tex buffer is reloaded from disk, whatever ran the checktime
				-- (Skim focus below, LazyVim's FocusGained/TermLeave, :e, ...)
				vim.api.nvim_create_autocmd("FileChangedShellPost", {
					pattern = "*.tex",
					callback = function(ev)
						if vim.fn.filereadable(vim.api.nvim_buf_get_name(ev.buf)) == 0 then
							return
						end
						vim.api.nvim_buf_call(ev.buf, _G.PkqLatexCompile)
					end,
				})

				-- When Skim becomes the frontmost app, reload tex buffers changed on disk (the reload compiles them).
				-- nvim gets no event for another app gaining focus, so poll the frontmost app (async, 1s).
				-- Acts only on the switch to Skim; buffers with unsaved nvim edits are left alone.
				local skim_was_front = false
				local function on_skim_focus()
					for _, buf in ipairs(vim.api.nvim_list_bufs()) do
						local name = vim.api.nvim_buf_get_name(buf)
						if
							vim.api.nvim_buf_is_loaded(buf)
							and vim.bo[buf].buftype == ""
							and name:match("%.tex$")
							and not vim.bo[buf].modified
							and vim.fn.filereadable(name) == 1
						then
							vim.cmd("silent! checktime " .. buf)
						end
					end
				end
				local skim_timer = vim.uv.new_timer()
				skim_timer:start(1000, 1000, function()
					vim.system(
						{ "sh", "-c", 'lsappinfo info -only name "$(lsappinfo front)"' },
						{ text = true },
						function(res)
							local is_front = (res.stdout or ""):match('"Skim"') ~= nil
							if is_front and not skim_was_front then
								vim.schedule(on_skim_focus)
							end
							skim_was_front = is_front
						end
					)
				end)

				-- Close Skim when quitting Neovim
				vim.api.nvim_create_autocmd("VimLeavePre", {
					callback = function()
						vim.fn.system({ "osascript", "-e", 'tell application "Skim" to quit' })
					end,
				})
			end,
		},
		{
			"Mofiqul/vscode.nvim",
			lazy = false,
			priority = 1000,
			opts = {
				style = "light",
				transparent = false,
			},
			config = function(_, opts)
				require("vscode").setup(opts)
				vim.cmd.colorscheme("vscode")
			end,
		},
		{ "numToStr/Comment.nvim" },
	},
	defaults = {
		-- By default, only LazyVim plugins will be lazy-loaded. Your custom plugins will load during startup.
		-- If you know what you're doing, you can set this to `true` to have all your custom plugins lazy-loaded by default.
		lazy = false,
		-- It's recommended to leave version=false for now, since a lot the plugin that support versioning,
		-- have outdated releases, which may break your Neovim install.
		version = false, -- always use the latest git commit
		-- version = "*", -- try installing the latest stable version for plugins that support semver
	},
	install = { colorscheme = { "vscode", "tokyonight", "habamax" } },
	checker = {
		enabled = false,
	},
	performance = {
		rtp = {
			-- disable some rtp plugins
			disabled_plugins = {
				"gzip",
				-- "matchit",
				-- "matchparen",
				"netrwPlugin",
				"tarPlugin",
				"tohtml",
				"tutor",
				"zipPlugin",
			},
		},
	},
})

-- Disable LazyVim auto-format on save (must be after lazy.setup so it overrides LazyVim defaults)
vim.g.autoformat = false

local function jwview(inp)
	vim.cmd("tabnew")
	local winid = vim.api.nvim_get_current_win()
	return winid
end

local iron = require("iron.core")
local view = require("iron.view")

iron.setup({
	config = {
		-- Whether a repl should be discarded or not
		scratch_repl = true,
		-- Your repl definitions come here
		repl_definition = {
			sh = {
				-- Can be a table or a function that
				-- returns a table (see below)
				command = { "bash" },
			},
			python = {
				command = { "python3" }, -- or { "ipython", "--no-autoindent" }
				format = require("iron.fts.common").bracketed_paste_python,
			},
		},
		-- How the repl window will be displayed
		-- See below for more information
		-- repl_open_cmd = require('iron.view').bottom(40),
		--    repl_open_cmd = view.split.vertical.botright(50),
		--    repl_open_cmd = view.split.horizontal.below(0.3),
		repl_open_cmd = jwview,
	},
	-- Iron doesn't set keymaps by default anymore.
	-- You can set them here or manually add keymaps to the functions in iron.core
	keymaps = {
		--    visual_send = "<space>ll",
		--    send_line = "<space>ll",
		-- send_file = "<space>sf",
		-- send_motion = "<space>sc",
		-- send_paragraph = "<space>sp",
		-- send_until_cursor = "<space>su",
		-- send_mark = "<space>sm",
		-- mark_motion = "<space>mc",
		-- mark_visual = "<space>mc",
		-- remove_mark = "<space>md",
		-- cr = "<space>s<cr>",
		-- interrupt = "<space>s<space>",
		-- exit = "<space>sq",
		-- clear = "<space>cl",
	},
	-- If the highlight is on, you can change how it looks
	-- For the available options, check nvim_set_hl
	highlight = {
		italic = true,
	},
	ignore_blank_lines = true, -- ignore blank lines when sending visual select lines
})

-- Use snacks.picker (replaces telescope in modern LazyVim)
-- ff: fuzzy search. Empty input shows nothing; otherwise only the top ff_max_items
-- matches (by fuzzy score) are kept. Snacks ranks exactly the top 1000 via its topk heap.
local ff_max_items = 1000
local ff_truncpath_hooked = false
local function ff_hook_truncpath()
	if ff_truncpath_hooked then
		return
	end
	ff_truncpath_hooked = true
	local util = Snacks.picker.util
	local truncpath = util.truncpath
	-- snacks passes formatters.file.truncate through as opts.kind, so the custom kind only affects ff
	util.truncpath = function(path, len, opts)
		if not (opts and opts.kind == "parent_dirs") then
			return truncpath(path, len, opts)
		end
		local full = truncpath(path, math.huge, vim.tbl_extend("force", opts, { kind = "left" }))
		if vim.api.nvim_strwidth(full) <= len then
			return full
		end
		local parts = vim.split(full, "/")
		local ret = table.remove(parts)
		while #parts > 0 and vim.api.nvim_strwidth("../" .. parts[#parts] .. "/" .. ret) <= len do
			ret = table.remove(parts) .. "/" .. ret
		end
		return "../" .. ret
	end
end
function PkqFindFiles()
	ff_hook_truncpath()
	Snacks.picker.files({
		hidden = true,
		ignored = true,
		follow = true, -- descend into symlinked dirs (e.g. zzzpkqoutput)
		exclude = { "__pycache__/", ".git", ".hg", "zzzresources" },
		formatters = { file = { truncate = "parent_dirs" } },
		on_show = function(picker)
			local m = picker.matcher
			local run, on_done = m.run, m.on_done
			m.run = function(self, p)
				if self:empty() then
					self.task:abort()
					p.list:clear()
					p:update({ force = true })
					return
				end
				return run(self, p)
			end
			m.on_done = function(self, p)
				local list = p.list
				if not self:empty() and #list.items > ff_max_items then
					local top = {}
					for i = 1, ff_max_items do
						top[i] = list:get(i)
					end
					list.topk:clear()
					list.items = top
					p:update({ force = true })
				end
				return on_done(self, p)
			end
			m:run(picker) -- clear the list shown before the hook was installed
		end,
	})
end
vim.keymap.set("n", "ff", PkqFindFiles, { desc = "Find files" })
vim.keymap.set("n", "fg", function()
	Snacks.picker.grep({
		hidden = true,
		ignored = true,
		exclude = { "__pycache__/", ".git", ".hg", "zzzresources" },
		args = { "--fixed-strings" },
	})
end, { desc = "Live grep (literal)" })
vim.keymap.set("n", "fG", function()
	Snacks.picker.grep({
		hidden = true,
		ignored = true,
		exclude = { "__pycache__/", ".git", ".hg", "zzzresources" },
	})
end, { desc = "Live grep (regex)" })

local function setup_auto_refresh(file_path)
	-- Create an augroup to contain the autocommands
	vim.api.nvim_create_augroup("AutoRefresh", { clear = true })

	-- Define an autocommand for the specific file
	vim.api.nvim_create_autocmd("BufReadPost", {
		group = "AutoRefresh",
		pattern = file_path,
		callback = function()
			-- Check if the file has been modified externally
			local stat = vim.loop.fs_stat(file_path)
			if stat and stat.mtime.sec > vim.api.nvim_buf_get_mark(0, "<")[1] then
				-- If modified, reload the buffer
				local tmp = "edit " .. file_path
				vim.cmd("edit " .. file_path)
			end
		end,
	})
end

local function read_source(source)
	if vim.fn.filereadable(source) == 1 then
		-- If the source is a file path, read its content
		local source_file_handle = io.open(source, "r")
		if source_file_handle then
			local content = source_file_handle:read("*a") -- Read the entire file content
			source_file_handle:close() -- Close the source file handle
			return content
		else
			error("Error: Unable to open the source file.")
		end
	else
		-- If the source is not a file path, treat it as text
		return source
	end
end

-- Function to append content to the destination file
local function append_content(content, destination_file_path)
	-- Open the destination file in append mode
	local destination_file_handle = io.open(destination_file_path, "a")
	if destination_file_handle then
		-- Append the content to the destination file
		destination_file_handle:write(content)
		destination_file_handle:close() -- Close the destination file handle
	--        print("Content appended successfully.")
	else
		error("Error: Unable to open the destination file for appending.")
	end
end

-- Main function to append content from source to destination
local function pkq_append(source, dst)
	local content = read_source(source)
	append_content(content, dst)
end

local function pkq_mkdir(inp_dir)
	if not directory_exists(inp_dir) then
		vim.cmd("!mkdir -p " .. inp_dir)
	end
end

local function find_window_for_file(file_path)
	local windows = vim.api.nvim_list_wins()
	for _, win in ipairs(windows) do
		local buf = vim.api.nvim_win_get_buf(win)
		local buf_name = vim.api.nvim_buf_get_name(buf)
		--        print(buf_name, file_path, win)
		if buf_name == file_path then
			return win
		end
	end
	return nil
end

local function pkq_center()
	vim.cmd("normal! zz") -- in the middle
end

local function get_last_lines()
	local num_lines = 15
	local last_line_number = vim.api.nvim_buf_line_count(0)
	local start_line_number = math.max(1, last_line_number - num_lines)
	local last_5_lines = vim.api.nvim_buf_get_lines(0, start_line_number - 1, last_line_number, false)
	local new_lines = {}
	for _, line in ipairs(last_5_lines) do
		if line ~= "" then
			table.insert(new_lines, "")
		end
	end
	vim.api.nvim_buf_set_lines(0, last_line_number, -1, false, new_lines)
end

local function open_cur()
	local current_line = vim.api.nvim_get_current_line()
	local filename = current_line:match("^%s*(.-)%s*$") -- 去除前后空格

	local filename = string.sub(filename, 4)
	if filename ~= nil and vim.loop.fs_stat(filename) then
		vim.cmd("tabnew " .. filename)
		return "open"
	end
end

local function RefreshFile(buffer_name)
	local bufnr = vim.fn.bufnr(buffer_name)

	-- Check if the buffer exists and is loaded
	if bufnr ~= -1 and vim.fn.buflisted(bufnr) == 1 then
		-- Execute checktime for the specific buffer (bare checktime would scan every buffer)
		vim.api.nvim_buf_call(bufnr, function()
			vim.cmd("checktime " .. bufnr)
			--            local last_line_number = vim.api.nvim_buf_line_count(0)
			--            vim.api.nvim_win_set_cursor(0, {last_line_number, 0})
			--            pkq_center()
		end)
	else
		--        print("refresh error")
	end
	--    vim.api.nvim_set_current_win(current_win_nr)
end

local jwread = function(source_file_path, destination_file_path)
	-- Open the source file and read its content
	local source_file_handle = io.open(source_file_path, "r")
	if source_file_handle then
		local source_content = source_file_handle:read("*a") -- Read the entire file content
		source_file_handle:close() -- Close the source file handle

		-- Open the destination file in append mode
		local destination_file_handle = io.open(destination_file_path, "a")
		if destination_file_handle then
			-- Append the source content to the destination file
			destination_file_handle:write(source_content)
			destination_file_handle:close() -- Close the destination file handle

			print("Content appended successfully.")
		else
			print("Error: Unable to open the destination file for appending.")
		end
	else
		print("Error: Unable to open the source file.")
	end
end

local function clear_file(inp)
	local file = io.open(inp, "w")
	if file then
		file:close() -- 关闭文件
	else
		print("Error: unable to open file")
	end
end

--local function del_log(inp)
--    os.remove(inp)
--end

local function get_log_path(inp)
	local current_time = os.date("%Y%m%d%H%M%S")
	local tmp = GetAbsPath("a")
	local abs_dir = tmp[2]
	local cur_name = tmp[3]
	--    local abs_path = abs_dir .. '/' .. cur_name
	tmp_dir = abs_dir .. "/jwoutput/" .. cur_name .. "/logs"

	tmp_count = 1
	if _G.tmp_dir2 ~= nil then
		tmp_path2 = _G.tmp_dir2 .. "/" .. tmp_count .. ".txt"
		while file_exists(tmp_path2) do
			tmp_count = tmp_count + 1
			tmp_path2 = _G.tmp_dir2 .. "/" .. tmp_count .. ".txt"
		end
	else
		tmp_path2 = nil
	end

	if inp == "restart" then
		_G.jwsession = tmp[1]
		_G.tmp_dir2 = tmp_dir .. "/" .. current_time
		pkq_mkdir(_G.tmp_dir2)
		pkq_mkdir(tmp_dir)
		return current_time
	end

	local tmp_path = tmp_dir .. "/log.txt"
	return tmp_path, tmp_path2, tmp[1], tmp_dir
end

local timer = vim.loop.new_timer()
function OpenLog()
	tmp = vim.api.nvim_buf_get_name(0)
	if string.sub(tmp, -2) == "xt" then
		open_cur()
		return
	end
	local tmp_path = get_log_path()
	local current_win_nr = vim.api.nvim_get_current_win()
	tmp_win = find_window_for_file(tmp_path)
	if tmp_win == nil then
		vim.cmd("botright 32split " .. tmp_path)
		tmp_win = vim.api.nvim_get_current_win() -- if local tmp_win, it will be unknown outside if
	end
	vim.api.nvim_set_current_win(tmp_win)
	vim.cmd("edit")
	local last_line_number = vim.api.nvim_buf_line_count(0)
	vim.api.nvim_win_set_cursor(0, { last_line_number, 0 })
	pkq_center()
	if _G.jwtimer ~= tmp_path then
		timer:start(
			1000,
			1000,
			vim.schedule_wrap(function()
				RefreshFile(tmp_path)
			end)
		)
		_G.jwtimer = tmp_path
	end
	open_cur()
end

--local function pkq_restart()
--    local current_time = os.date("%Y%m%d%H%M%S")
--    local tmp = vim.fn.GetAbsPath("a")
--    local abs_dir = tmp[2]
--    local cur_name = tmp[3]
--    local tmp_dir = abs_dir .. "/jwo" ..  os.getenv("jwPlatform") .. '/' .. cur_name
--    local tmp_path = tmp_dir .. '/log.txt'
----    clear_file(tmp_path)
--    _G.jwsession = tmp[1]
--    _G.tmp_dir2 = tmp_dir .. '/logs/' .. current_time
--    pkq_mkdir(_G.tmp_dir2)
--    pkq_mkdir(tmp_dir)
--    return current_time
--end

local pkq_send = function(inp_send, inp_line)
	--    local today = os.date("%Y-%m-%d")
	--    session_start = '\n\n**********' .. today .. '**********\n'
	--    print(_G.jwsession) it will be set to nil when restart nvim
	local tmp = GetAbsPath("a")
	if not string.match(tmp[1], "%.py$") then
		error("not python")
	end

	local init = ""
	local startstamp = "jwstarttime=time.time()\n"
	local timecost = "jwtimecost=time.time()-jwstarttime\n"
	session_start = "\n" -- because most cases execute this
	if _G.jwsession == nil then
		tmp_time = get_log_path("restart")
		session_start = "\n************ " .. tmp_time .. " ************\n"
		tmp_path, tmp_path2, abs_path, tmp_dir = get_log_path()
		init = 'jwo="' .. tmp_dir .. '/.."\nfrom common_tools.jwu2 import *\n'
		err = 'sys.stderr = open("' .. tmp_path2 .. '", "a") \n'
		ou = 'sys.stdout = open("' .. tmp_path2 .. '", "w") \n'
		tmp_copy = '\n\njwcopy_file_content("'
			.. tmp_path2
			.. '", "'
			.. tmp_path
			.. '")\nsys.stdout.close()\nsys.stderr.close()\n'
	elseif _G.jwsession ~= tmp[1] then
		tmp_time = get_log_path("restart")
		--        tmp_time = pkq_restart()
		session_start = "\n************ " .. tmp_time .. " ************\n"
		tmp_path, tmp_path2, abs_path, tmp_dir = get_log_path()
		iron.repl_restart()
		init = 'jwo="' .. tmp_dir .. '/.."\nfrom common_tools.jwu2 import *\n'
		err = 'sys.stderr = open("' .. tmp_path2 .. '", "a") \n'
		ou = 'sys.stdout = open("' .. tmp_path2 .. '", "w") \n'
		tmp_copy = '\n\njwcopy_file_content("'
			.. tmp_path2
			.. '", "'
			.. tmp_path
			.. '")\nsys.stdout.close()\nsys.stderr.close()\n'
	else
		tmp_path, tmp_path2, abs_path, tmp_dir = get_log_path()
		err = 'sys.stderr = open("' .. tmp_path2 .. '", "a") \n'
		ou = 'sys.stdout = open("' .. tmp_path2 .. '", "w") \n'
		tmp_copy = '\n\njwcopy_file_content("'
			.. tmp_path2
			.. '", "'
			.. tmp_path
			.. '")\nsys.stdout.close()\nsys.stderr.close()\n'
	end

	inp_send = inp_send:gsub("^%s%s%s%s", "")
	local new_send = init .. err .. ou .. startstamp .. inp_send .. tmp_copy .. timecost
	pkq_append(session_start .. "\n[I] " .. inp_send .. "\n", tmp_path)
	iron.send(nil, new_send)
	OpenLog()
	--    local tmp_content = jwread(tmp_path2)
end

function Pkq_send_l()
	--    local mode_info = vim.api.nvim_get_mode()
	--    vim.api.nvim_echo({{"Current mode: " .. mode_info.mode}}, true)
	--    vim.api.nvim_feedkeys("<Esc>", "i", true)
	vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes("<Esc>", true, false, true), "n", true)
	--    local current_line = vim.api.nvim_get_current_line()
	local tmp_send = vim.fn.getline(".")
	local cursor_position = vim.api.nvim_win_get_cursor(0)
	local current_line_number = cursor_position[1]
	pkq_send(tmp_send, current_line_number)
	--    if current_line:match("^%s*$") then
	--        Jwcl()
	--    elseif string.sub(current_line, 1, 3) == "jwp" then
	--    elseif string.find(current_line, '=') then
	--    else
	--        current_line = 'jwp(' .. current_line .. ')'
	--        vim.api.nvim_feedkeys('ddO' .. current_line, 'n', true)
	--    end

	--    vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes("<Esc>", true, false, true), "n", true)
end

function Pkq_send_v()
	--    local mode_info = vim.api.nvim_get_mode()
	--    print("Current mode: " .. mode_info.mode)
	--    local mode = vim.api.nvim_get_mode().mode
	--    print(mode)
	tmp_start = vim.fn.line("'<")
	tmp_end = vim.fn.line("'>")
	tmp_gap = tmp_end - tmp_start
	vim.api.nvim_feedkeys(tmp_gap .. "j", "n", true)
	local lines = vim.fn.getline(tmp_start, tmp_end)
	local tmp_send = table.concat(lines, "\n")
	pkq_send(tmp_send, tmp_start)
end

function pkq_iron_restart()
	_G.jwsession = nil
	iron.repl_restart()
end

local function mygg(args)
	vim.api.nvim_feedkeys(args .. "gg", "n", true)
	vim.api.nvim_feedkeys("^", "n", true)
end
vim.keymap.set("n", "gg", function()
	mygg(vim.v.count)
	-- auto-refresh keeps jumping to the last line, so turn it off when going to the top
	if IsAutoRefreshOn() then
		ToggleAutoRefresh()
	end
end, { silent = true, noremap = true })

function is_in_inp_dir(current_file, inp_dir)
	--  print(current_file, current_file:sub(1, #inp_dir), inp_dir)
	return current_file:sub(1, #inp_dir) == inp_dir
end

function CopyFilePathToClipboard()
	local file_path = vim.fn.expand("%:p")
	vim.fn.setreg("+", file_path)
	vim.notify("Copied: " .. file_path)
end

-- SyncTeX gives real paths, map them back to the symlinked dirs the open .tex buffers use.
-- bufname(), not nvim_buf_get_name(): the latter is the full name, whose directory nvim has realpath'd
function PkqSymlinkPath(file)
	file = vim.fs.normalize(file)
	local best_real, best_link
	for _, buf in ipairs(vim.api.nvim_list_bufs()) do
		local name = vim.fn.fnamemodify(vim.fn.bufname(buf), ":p")
		if name:match("%.tex$") then
			local dir = vim.fn.fnamemodify(name, ":h")
			while dir ~= "/" and dir ~= "" do
				local st = vim.loop.fs_lstat(dir)
				if st and st.type == "link" then
					local real = vim.loop.fs_realpath(dir)
					if real and file:find(real .. "/", 1, true) == 1 and (not best_real or #real > #best_real) then
						best_real, best_link = real, dir
					end
				end
				dir = vim.fn.fnamemodify(dir, ":h")
			end
		end
	end
	if best_real then
		return best_link .. file:sub(#best_real + 1)
	end
	return file
end

-- called by skim_inverse.sh (Skim Cmd+Shift+click). pkq_skim_inverse stops VimtexEventInitPost from compiling a
-- newly opened file: the compile's VimtexView would bring Skim back to the front
-- A .pdf file comes from the .pdfsync written by PkqWritePdfsync: reveal the PDF in the explorer
function PkqSkimInverse(line, file)
	file = PkqSymlinkPath(file)
	if file:lower():match("%.pdf$") then
		PkqRevealInExplorer(file)
		return file
	end
	line = tonumber(line) or 1
	local buf = vim.fn.bufnr(file)
	local win = buf > 0 and vim.fn.win_findbuf(buf)[1] or nil
	if win then
		vim.api.nvim_set_current_win(win)
	else
		_G.pkq_skim_inverse = true
		local ok, err = pcall(vim.cmd, "edit " .. vim.fn.fnameescape(file))
		_G.pkq_skim_inverse = false
		if not ok then
			vim.notify(tostring(err), vim.log.levels.ERROR)
			return ""
		end
	end
	pcall(vim.api.nvim_win_set_cursor, 0, { line, 0 })
	vim.cmd("normal! zz")
	return file
end

function CopyRelativePathToClipboard()
	local file_path = vim.fn.expand("%:.") -- Gets the relative path of the current file
	vim.fn.setreg("+", file_path) -- Copies the path to the clipboard register (+)
	-- print("Copied to clipboard: " .. file_path)
end

function myWriteFile()
	local file_path = vim.fn.expand("%:p")

	if vim.fn.expand("%:e") == "tex" then
		local lines = vim.api.nvim_buf_get_lines(0, 0, -1, false)
		local has_begin_doc = false
		for _, line in ipairs(lines) do
			if line:match("\\begin{document}") then
				has_begin_doc = true
				break
			end
		end
		if not has_begin_doc then
			local header_lines = {}
			local hf = io.open("/Users/pkquser/project/common_tools/tex_header.txt", "r")
			if hf then
				for l in hf:lines() do
					header_lines[#header_lines + 1] = l
				end
				hf:close()
			end
			local tail_lines = {}
			local tf = io.open("/Users/pkquser/project/common_tools/tex_tail.txt", "r")
			if tf then
				for l in tf:lines() do
					tail_lines[#tail_lines + 1] = l
				end
				tf:close()
			end
			vim.api.nvim_buf_set_lines(0, 0, 0, false, header_lines)
			vim.api.nvim_buf_set_lines(0, -1, -1, false, tail_lines)
		end
	end

	vim.cmd("silent w")

	if vim.fn.expand("%:e") == "tex" then
		local tex_dir = vim.fn.fnamemodify(file_path, ":h")
		for _, buf in ipairs(vim.api.nvim_list_bufs()) do
			if vim.api.nvim_buf_is_valid(buf) and vim.bo[buf].modified and vim.bo[buf].buftype == "" then
				local bname = vim.api.nvim_buf_get_name(buf)
				if bname:match("%.bib$") and vim.fn.fnamemodify(bname, ":h") == tex_dir then
					vim.api.nvim_buf_call(buf, function()
						vim.cmd("silent w")
					end)
				end
			end
		end
	end

	if is_in_inp_dir(file_path, "/home/pkquser/project/common_tools") then
	end
end

--vim.api.nvim_create_autocmd("VimEnter", {
--  callback = function()
--    local cwd = vim.loop.cwd()
--    local target = vim.fn.expand("~/project")
--
--    if cwd ~= target then
--      vim.cmd("cd " .. target)
--    end
--  end
--})

function goto_or_open_terminal()
	local api = vim.api

	-- 1) If any window in any tab is already showing a terminal buffer, jump there.
	for _, tab in ipairs(api.nvim_list_tabpages()) do
		for _, win in ipairs(api.nvim_tabpage_list_wins(tab)) do
			local buf = api.nvim_win_get_buf(win)
			if vim.bo[buf].buftype == "terminal" then
				api.nvim_set_current_tabpage(tab)
				api.nvim_set_current_win(win)
				return
			end
		end
	end

	-- 2) Otherwise, if there exists a hidden terminal buffer, show it in a split.
	for _, buf in ipairs(api.nvim_list_bufs()) do
		if api.nvim_buf_is_loaded(buf) and vim.bo[buf].buftype == "terminal" then
			vim.cmd("botright split")
			api.nvim_win_set_buf(0, buf)
			vim.cmd("startinsert") -- optional: enter terminal input
			return
		end
	end

	-- 3) Otherwise, create a new terminal.
	vim.cmd("botright split | terminal")
	vim.cmd("startinsert") -- optional
end

function OpenOrSwitchToFile(filename)
	local cwd = vim.loop.cwd() -- absolute path, no ~
	local project_dir = vim.fn.expand("~/project")

	if cwd ~= project_dir then
		print("Not in ~/project")
	end
	local bfound = false
	-- Check all windows to see if the file is already open
	for _, win in ipairs(vim.api.nvim_list_wins()) do
		local buf = vim.api.nvim_win_get_buf(win)
		local buf_name = vim.api.nvim_buf_get_name(buf)
		--        print(buf_name, filename)
		--        print(type(buf_name), type(filename))
		--        local tmp = buf_name:find(filename)   this is pattern find not string find
		if filename:sub(1, 1) == "." then
			filename = filename:sub(3)
		end
		local tmp = buf_name:find(filename, 1, true)
		--        print(tmp)
		if tmp then
			vim.api.nvim_set_current_win(win)
			bfound = true
			break
		end
	end

	if not bfound then
		local dir = filename:match("^(.*)/")
		pkq_mkdir(dir)
		local bufnr = vim.fn.bufadd(filename)
		vim.bo[bufnr].buflisted = true
		vim.cmd("buffer " .. bufnr)
	end
end

vim.api.nvim_create_user_command("Jwtabnew", function(args)
	OpenOrSwitchToFile(args.args)
end, { nargs = 1, complete = "file" })

--function jwtabnewfunc(filename)
--    local bool_found = false
--    -- Check all windows to see if the file is already open
--    for _, win in ipairs(vim.api.nvim_list_wins()) do
--        local buf = vim.api.nvim_win_get_buf(win)
--        local buf_name = vim.api.nvim_buf_get_name(buf)
--        if buf_name:find(filename) then
--            -- File is open, switch to the window
--            vim.api.nvim_set_current_win(win)
--            found = true
--            break
--        end
--    end
--
--    if not bool_found then
--        -- File is not open, open it in a new buffer
--        vim.cmd('edit ' .. filename)
--    end
--end
--
--vim.api.nvim_create_user_command('jwtabnew', function(args)
--    jwtabnewfunc(args.args)
--end, { nargs = 1, complete = 'file' })
vim.cmd("set title")

-- Function to copy visually selected lines using start and end line numbers
function copy_visual_lines()
	-- Get the start and end positions of the visual selection
	local start_line = vim.fn.line("'<")
	local end_line = vim.fn.line("'>")
	local tmp_num = end_line - start_line

	-- Get lines from the buffer
	local lines = vim.api.nvim_buf_get_lines(0, start_line - 1, end_line, false)

	-- Convert the table of lines into a single string with newline characters
	local text = table.concat(lines, "\n")

	-- Copy the text to the unnamed register
	vim.fn.setreg("*", start_line .. "," .. tmp_num .. "|" .. text, "c")
	vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes("<Esc>", true, false, true), "n", true)
	vim.api.nvim_feedkeys(end_line .. "ggj", "n", true)
end

function copy_normal_lines()
	local start_line = vim.fn.line(".")
	local lines = vim.api.nvim_buf_get_lines(0, start_line - 1, start_line, false)

	-- Convert the table of lines into a single string with newline characters
	local text = table.concat(lines, "\n")

	-- Copy the text to the unnamed register
	vim.fn.setreg("*", start_line .. "," .. 0 .. "|" .. text, "c")
	vim.api.nvim_feedkeys("j", "n", true)
end

function goto_or_add_line(line_num)
	local total_lines = vim.api.nvim_buf_line_count(0) -- Get the total number of lines in the current buffer
	if line_num > total_lines then
		-- If the line number is greater than the total, add new lines
		local lines_to_add = line_num - total_lines
		local new_lines = {}
		for i = 1, lines_to_add do
			table.insert(new_lines, "") -- Add empty lines
		end
		vim.api.nvim_buf_set_lines(0, total_lines, total_lines, false, new_lines) -- Add new lines at the end of the buffer
	end
	vim.api.nvim_win_set_cursor(0, { line_num, 0 }) -- Move cursor to the specified line
end

-- function CursorPosition()
--     local row, col = unpack(vim.api.nvim_win_get_cursor(0))
--     return "Line " .. row .. ":" .. "Col " .. col
-- end
--vim.opt.statusline = "%f %h%m%r%=%{v:lua.CursorPosition()} %l/%L %c"
vim.opt.statusline = "%l:%c/%L %f %h%m%r"
vim.opt.endofline = true
-- vim.cmd('let g:jedi#show_call_signatures = "0"')
-- vim.cmd('let g:jedi#use_tabs_not_buffers = 1')
-- vim.cmd('let g:jedi#popup_on_dot = 0')

function MyRefreshFile()
	vim.cmd("e")
	vim.cmd("normal G")
end

local _pkq_auto_refresh_timers = {} -- abspath -> timer
local _pkq_auto_refresh_indicator_win = nil
local _pkq_auto_refresh_indicator_buf = nil

local function update_auto_refresh_indicator()
	if _pkq_auto_refresh_indicator_win and vim.api.nvim_win_is_valid(_pkq_auto_refresh_indicator_win) then
		vim.api.nvim_win_close(_pkq_auto_refresh_indicator_win, true)
	end
	_pkq_auto_refresh_indicator_win = nil
	_pkq_auto_refresh_indicator_buf = nil

	local count = vim.tbl_count(_pkq_auto_refresh_timers)
	if count == 0 then
		return
	end

	local text = " AUTO-REFRESH(" .. count .. ") "
	_pkq_auto_refresh_indicator_buf = vim.api.nvim_create_buf(false, true)
	vim.api.nvim_buf_set_lines(_pkq_auto_refresh_indicator_buf, 0, -1, false, { text })
	vim.api.nvim_set_option_value("modifiable", false, { buf = _pkq_auto_refresh_indicator_buf })
	_pkq_auto_refresh_indicator_win = vim.api.nvim_open_win(_pkq_auto_refresh_indicator_buf, false, {
		relative = "editor",
		row = 0,
		col = vim.o.columns - #text,
		width = #text,
		height = 1,
		style = "minimal",
		focusable = false,
		zindex = 100,
	})
	vim.api.nvim_set_option_value("winhl", "Normal:DiffAdd", { win = _pkq_auto_refresh_indicator_win })
end

local function stop_auto_refresh_for_path(abspath)
	local timer = _pkq_auto_refresh_timers[abspath]
	if timer then
		timer:stop()
		timer:close()
		_pkq_auto_refresh_timers[abspath] = nil
	end
end

local function find_buf_for_path(abspath)
	for _, bufnr in ipairs(vim.api.nvim_list_bufs()) do
		if vim.api.nvim_buf_is_valid(bufnr) and vim.api.nvim_buf_get_name(bufnr) == abspath then
			return bufnr
		end
	end
	return nil
end

function IsAutoRefreshOn()
	return _pkq_auto_refresh_timers[vim.api.nvim_buf_get_name(0)] ~= nil
end

function ToggleAutoRefresh()
	local bufnr = vim.api.nvim_get_current_buf()
	local abspath = vim.api.nvim_buf_get_name(bufnr)
	if abspath == "" then
		vim.notify("Cannot auto-refresh unnamed buffer", vim.log.levels.WARN)
		return
	end
	if _pkq_auto_refresh_timers[abspath] then
		stop_auto_refresh_for_path(abspath)
		update_auto_refresh_indicator()
		local short = vim.fn.fnamemodify(abspath, ":.")
		vim.notify("Auto-refresh OFF: " .. short)
	else
		local timer = vim.uv.new_timer()
		_pkq_auto_refresh_timers[abspath] = timer
		timer:start(
			2000,
			2000,
			vim.schedule_wrap(function()
				local buf = find_buf_for_path(abspath)
				if buf and vim.api.nvim_buf_is_valid(buf) and vim.fn.buflisted(buf) == 1 then
					vim.api.nvim_buf_call(buf, function()
						-- only this buffer; bare checktime would scan every buffer
						vim.cmd("checktime " .. buf)
						local last_line = vim.api.nvim_buf_line_count(0)
						local wins = vim.fn.win_findbuf(buf)
						for _, win in ipairs(wins) do
							vim.api.nvim_win_set_cursor(win, { last_line, 0 })
						end
					end)
				else
					stop_auto_refresh_for_path(abspath)
					vim.schedule(update_auto_refresh_indicator)
				end
			end)
		)
		update_auto_refresh_indicator()
		local short = vim.fn.fnamemodify(abspath, ":.")
		vim.notify("Auto-refresh ON: " .. short)
	end
end

function Clswap()
	-- 执行 shell 命令来删除交换文件
	vim.cmd("!rm " .. "~/.local/state/nvim/swap/*")
end

vim.api.nvim_set_keymap("n", "w", "<Nop>", { noremap = true, silent = true })
vim.api.nvim_set_keymap("n", "s", "<Nop>", { noremap = true, silent = true })
vim.api.nvim_set_keymap("n", "cc", "<Nop>", { noremap = true, silent = true })
vim.api.nvim_set_keymap("n", "I", "<Nop>", { noremap = true, silent = true })
vim.api.nvim_set_keymap("n", "A", "<Nop>", { noremap = true, silent = true })
vim.api.nvim_set_keymap("n", "B", "<Nop>", { noremap = true, silent = true })
vim.api.nvim_set_keymap("n", "C", "<Nop>", { noremap = true, silent = true })
vim.api.nvim_set_keymap("n", "D", "<Nop>", { noremap = true, silent = true })
vim.api.nvim_set_keymap("n", "E", "<Nop>", { noremap = true, silent = true })
vim.api.nvim_set_keymap("n", "F", "<Nop>", { noremap = true, silent = true })
vim.api.nvim_set_keymap("n", "H", "<Nop>", { noremap = true, silent = true })
vim.api.nvim_set_keymap("n", "J", "<C-f>", { noremap = true, silent = true, desc = "Page down" })
vim.api.nvim_set_keymap("n", "K", "<C-b>", { noremap = true, silent = true, desc = "Page up" })
vim.api.nvim_set_keymap("x", "J", "<C-f>", { noremap = true, silent = true, desc = "Page down" })
vim.api.nvim_set_keymap("x", "K", "<C-b>", { noremap = true, silent = true, desc = "Page up" })
vim.api.nvim_set_keymap("n", "L", "<Nop>", { noremap = true, silent = true })
vim.api.nvim_set_keymap("n", "M", "<Nop>", { noremap = true, silent = true })
vim.api.nvim_set_keymap("n", "Q", "<Nop>", { noremap = true, silent = true })
vim.api.nvim_set_keymap("n", "R", "<Nop>", { noremap = true, silent = true })
vim.api.nvim_set_keymap("n", "S", "<Nop>", { noremap = true, silent = true })
vim.api.nvim_set_keymap("n", "T", "<Nop>", { noremap = true, silent = true })
vim.api.nvim_set_keymap("n", "U", "<Nop>", { noremap = true, silent = true })
vim.api.nvim_set_keymap("n", "W", "<Nop>", { noremap = true, silent = true })
vim.api.nvim_set_keymap("n", "X", "<Nop>", { noremap = true, silent = true })
vim.api.nvim_set_keymap("n", "Y", "<Nop>", { noremap = true, silent = true })
vim.api.nvim_set_keymap("n", "Z", "<Nop>", { noremap = true, silent = true })
vim.api.nvim_set_keymap("n", ";p", "o<Esc>p", { noremap = true, silent = true, desc = "Paste to next line" })
vim.api.nvim_set_keymap("n", "t", "<Nop>", { noremap = true, silent = true })
vim.api.nvim_set_keymap("n", "<c-o>", "<Nop>", { noremap = true, silent = true })
vim.api.nvim_set_keymap("n", "<space>", "<Nop>", { noremap = true, silent = true })
vim.api.nvim_set_keymap("n", "<M-o>", "<Nop>", { noremap = true, silent = true })
vim.api.nvim_set_keymap("n", "r", "<Nop>", { noremap = true, silent = true })
vim.api.nvim_set_keymap("n", "<C-r>", "<Nop>", { noremap = true, silent = true })
vim.api.nvim_set_keymap("n", "<C-g>", "<Nop>", { noremap = true, silent = true })
vim.api.nvim_set_keymap("n", "<C-f>", "<Nop>", { noremap = true, silent = true })
vim.api.nvim_set_keymap("n", ",", "<Nop>", { noremap = true, silent = true })
vim.api.nvim_set_keymap("n", ";", "<Nop>", { noremap = true, silent = true })

--keymaps
--vim.api.nvim_set_keymap("n", "<2-LeftMouse>", "<cmd>lua CompileRunGcc('r')<CR>", { noremap = true, silent = true })
vim.api.nvim_set_keymap("n", "cls", ":lua Clswap()<CR>", { noremap = true })
vim.api.nvim_set_keymap("n", "fl", "<cmd>lua OpenLog()<CR>", { noremap = true, silent = true })
vim.api.nvim_set_keymap("n", "yb", "<cmd>lua CopyFilePathToClipboard()<CR>", { noremap = true, silent = true })

vim.api.nvim_set_keymap("v", "sy", ":lua copy_visual_lines()<CR>", { noremap = true, silent = true }) -- here <cmd> not work in windows

vim.api.nvim_set_keymap("n", "sy", ":lua copy_normal_lines()<CR>", { noremap = true, silent = true })
---------------------------------------------
-- Functions ported from init_nvim.vim
---------------------------------------------

local function _pkq_contains(list, val)
	for _, v in ipairs(list) do
		if v == val then
			return true
		end
	end
	return false
end

--- Escape a string for use as a \V (very nomagic) search pattern in :s
--- In \V mode only \ is special; we also escape / (the delimiter) and newlines
local function _pkq_escape_search(str)
	str = str:gsub("\\", "\\\\") -- \ → \\  (must be first)
	str = str:gsub("\n", "\\n") -- newline → \n  (\V still reads \n as newline atom)
	str = str:gsub("/", "\\/") -- / → \/  (separator)
	return str
end

--- Escape a string for the replacement part of :s
--- Special chars in replacement: \ / & ~   and \r = newline
local function _pkq_escape_replace(str)
	str = str:gsub("\\", "\\\\") -- \ → \\  (must be first)
	str = str:gsub("\n", "\\r") -- newline → \r  (in :s replacement \r = newline)
	str = str:gsub("/", "\\/") -- / → \/  (separator)
	str = str:gsub("&", "\\&") -- & → \&  (& = whole match)
	str = str:gsub("~", "\\~") -- ~ → \~  (~ = previous replacement)
	return str
end

-- Comment toggle --

local function _pkq_comment(firstline, lastline)
	local first_line_content = vim.fn.getline(firstline)
	vim.print(vim.bo.filetype)

	local first_char = ""
	for i = 1, #first_line_content do
		local c = first_line_content:sub(i, i)
		if c ~= " " then
			first_char = c
			break
		end
	end

	local ft = vim.bo.filetype
	local filetype_ls2 = { "html", "vue" }
	local filetype_ls3 = { "javascript", "css" }
	local prefix = firstline .. "," .. lastline
	local cmds = {}

	if _pkq_contains(filetype_ls2, ft) then
		if first_line_content:sub(1, 2) == "<!" then
			cmds = { firstline .. "s/<!--//", lastline .. "s/-->//" }
		else
			cmds = { firstline .. "s/^/<!--/", lastline .. "s/$/-->/" }
		end
	elseif _pkq_contains(filetype_ls3, ft) then
		if first_line_content:sub(1, 2) == "/*" then
			cmds = {
				firstline .. [[s/\/\*//]],
				lastline .. [[s/\*\///]],
			}
		else
			cmds = {
				firstline .. [[s/^/\/\*/]],
				lastline .. [[s/$/\*\//]],
			}
		end
	elseif ft == "lua" then
		if first_char == "-" then
			cmds = { prefix .. "s/^--//" }
		else
			cmds = { prefix .. "s/^/--/g" }
		end
	elseif ft == "vim" then
		if first_char == '"' then
			cmds = { prefix .. [[s/^"//]] }
		else
			cmds = { prefix .. [[s/^/"/g]] }
		end
	else
		if first_char == "#" then
			cmds = { prefix .. "s/#//" }
		else
			cmds = { prefix .. "s/^/#/" }
		end
	end

	for _, cmd in ipairs(cmds) do
		vim.cmd(cmd)
	end
	vim.cmd("nohlsearch")
	vim.cmd("redraw")
end

-- Expose for the visual-mode command-line mapping
function _G._pkq_comment_visual()
	_pkq_comment(vim.fn.line("'<"), vim.fn.line("'>"))
end

-- vim.keymap.set("v", "?", ":<C-u>lua _pkq_comment_visual()<CR>", { silent = true, noremap = true })
-- vim.keymap.set("n", "?", function()
-- 	local line = vim.fn.line(".")
-- 	_pkq_comment(line, line)
-- end, { silent = true, noremap = true })

-- MyReplace (visual mode) --
-- Uses \V (very nomagic) so every character is matched literally.
-- This fixes patterns like $\star$, [brackets], etc.

function _G._pkq_my_replace()
	-- Re-enter last visual selection and yank into register a
	vim.cmd('normal! gv"ay')
	local selected = vim.fn.getreg("a")
	print(selected)
	local escaped = _pkq_escape_search(selected)
	print(escaped)
	local rep_input = vim.fn.input("substitute with:")
	local escaped_rep = _pkq_escape_replace(rep_input)
	-- \V = very nomagic: every char is literal except \
	local cmd = [[%s/\V]] .. escaped .. "/" .. escaped_rep .. "/gc"
	print(cmd)
	vim.cmd(cmd)
end

vim.keymap.set("v", "<C-s>", ":<C-u>lua _pkq_my_replace()<CR>", { silent = true, noremap = true })

-- MyReplaceNormal (normal mode) --
-- Search pattern is typed by the user (can use regex); replacement is escaped.

function _G._pkq_my_replace_normal()
	local pattern = vim.fn.input("search for:")
	if #pattern == 0 then
		return
	end
	local rep_input = vim.fn.input("substitute with:")
	local escaped_rep = _pkq_escape_replace(rep_input)
	local cmd = ":%s/" .. pattern .. "/" .. escaped_rep .. "/gc"
	print(cmd)
	vim.cmd(cmd)
end

-- GetAbsPath --
-- Returns a table {abs_path, abs_dir, cur_name, abs_path_split} when inp_mode=="a"
-- to keep the same API as the VimScript version (callers use tmp[1], tmp[2], etc.)

function GetAbsPath(inp_mode)
	local cur_dir = vim.fn.getcwd()
	local cur_file_path = vim.fn.getreg("%")
	local tmp_abs_path
	if cur_file_path:sub(1, 1) == "/" then
		tmp_abs_path = cur_file_path
	else
		tmp_abs_path = cur_dir .. "/" .. cur_file_path
	end

	local parts = vim.split(tmp_abs_path, "/", { plain = true, trimempty = true })

	local dir_parts = {}
	for i = 1, #parts - 1 do
		dir_parts[i] = parts[i]
	end
	local tmp_abs_dir = "/" .. table.concat(dir_parts, "/")

	-- Resolve symlinks / normalise via cd + pwd
	local resolved = vim.fn.system("cd " .. vim.fn.shellescape(tmp_abs_dir) .. " && pwd")
	local abs_dir = resolved:gsub("\n$", "")
	local abs_path = abs_dir .. "/" .. parts[#parts]

	local abs_path_split = vim.split(abs_path, "/", { plain = true, trimempty = true })
	local cur_name = vim.split(abs_path_split[#abs_path_split], ".", { plain = true })[1]

	if inp_mode == "a" then
		return { abs_path, abs_dir, cur_name, abs_path_split }
	else
		return abs_path
	end
end

-- GetCommand --

local function _pkq_get_command(strStart, strEnd)
	local shell_start_line = vim.fn.search(strStart, "b")
	local shell_end_line = vim.fn.search(strEnd, "b")
	local content_ls = {}
	if shell_start_line ~= 0 then
		local line = shell_start_line
		while line < shell_end_line - 1 do
			line = line + 1
			table.insert(content_ls, vim.fn.getline(line))
		end
	end

	local command_ls = {}
	local stop_command = ""
	local ind = 1
	while ind <= #content_ls do
		local ele = content_ls[ind]
		if ele:sub(1, 5) == "stop," then
			stop_command = ele:sub(6)
		end
		if ele:sub(1, 5) == "line," then
			local ele_split = vim.split(ele, ",", { plain = true })
			local line_count = tonumber(ele_split[2])
			for i = ind + 1, math.min(ind + line_count, #content_ls) do
				table.insert(command_ls, content_ls[i])
			end
			break
		end
		ind = ind + 1
	end
	if #command_ls == 0 then
		command_ls = { "" }
	end
	return command_ls, stop_command
end

-- CompileRunGcc --

function CompileRunGcc(inp_mode)
	vim.cmd("e")
	local tmp = GetAbsPath("a")
	local abs_path_split = tmp[4]
	local cur_file = abs_path_split[#abs_path_split]
	local cur_dir = abs_path_split[#abs_path_split - 1]

	vim.cmd("!jwrun " .. cur_dir .. "/" .. cur_file)
	OpenLog()
	vim.cmd("redraw")
end

-- CompileStop --

function CompileStop()
	local tmp = GetAbsPath("a")
	local abs_path = tmp[1]
	if vim.bo.filetype == "sh" then
		local _, stop_command = _pkq_get_command(":<<EOF", "EOF")
		if #stop_command ~= 0 then
			vim.cmd("!jwkill " .. stop_command)
		end
	elseif vim.bo.filetype == "python" then
		vim.cmd("!jwkill " .. abs_path)
	end
	return tmp[1], tmp[2], tmp[3], tmp[4]
end

--vim.keymap.set("n", "fr", function()
--	CompileRunGcc("r")
--end, { silent = true, noremap = true })
vim.keymap.set("n", "fk", function()
	CompileStop()
end, { silent = true, noremap = true })

vim.g.NERDTreeShowModifiedFlag = 0

-- end of init_nvim.vim port
vim.opt.clipboard = "unnamedplus"
-- macneovim
-- Reverse explorer sort: files first, Z-A within each group
vim.defer_fn(function()
	local Tree = require("snacks.explorer.tree")
	local mt = getmetatable(Tree)
	if mt and mt.__index and mt.__index.walk then
		local orig_walk = mt.__index.walk
		mt.__index.walk = function(self, node, fn, opts)
			local abort = fn(node)
			if abort ~= nil then
				return abort
			end
			local children = vim.tbl_values(node.children)
			table.sort(children, function(a, b)
				if a.dir ~= b.dir then
					return a.dir
				end
				return a.name > b.name
			end)
			for c, child in ipairs(children) do
				child.last = c == #children
				abort = false
				if child.dir and (child.open or (opts and opts.all)) then
					abort = self:walk(child, fn, opts)
				else
					abort = fn(child)
				end
				if abort then
					return true
				end
			end
			return false
		end
	end
end, 100)

-- Spell a real path through the deepest symlink directly inside root that leads to it, e.g.
-- ~/Desktop/baidu/TA_work/x.pdf -> ~/project/TA_work/x.pdf; nil when no such symlink exists
function PkqPathUnderRoot(file, root)
	if file:find(root .. "/", 1, true) == 1 then
		return file
	end
	local best_real, best_link
	for name, type in vim.fs.dir(root) do
		if type == "link" then
			local real = vim.uv.fs_realpath(root .. "/" .. name)
			if real and file:find(real .. "/", 1, true) == 1 and (not best_real or #real > #best_real) then
				best_real, best_link = real, root .. "/" .. name
			end
		end
	end
	return best_link and best_link .. file:sub(#best_real + 1) or nil
end

-- Explorer rooted at ~/project; a file not reachable from there gets an explorer rooted at its own directory
function PkqRevealInExplorer(file)
	local pickers = Snacks.picker.get({ source = "explorer" })
	if #pickers > 0 then
		pickers[1]:close()
	end
	local root = pkqMacHome .. "/project"
	file = PkqPathUnderRoot(file, root) or file
	if file ~= "" and file:find(root .. "/", 1, true) ~= 1 then
		root = vim.fn.fnamemodify(file, ":h")
	end
	local Tree = require("snacks.explorer.tree")
	local Actions = require("snacks.explorer.actions")
	Snacks.explorer({
		cwd = root,
		on_show = function(picker)
			if file ~= "" then
				Tree:open(file)
				Actions.update(picker, { target = file, refresh = true })
			end
		end,
	})
end

vim.keymap.set("n", ",f", function()
	PkqRevealInExplorer(vim.fn.expand("%:p"))
end, { noremap = true, desc = "Open file explorer" })

local function bib_pkqlocaldir(key, bib_names)
	local texdir = vim.fn.expand("%:p:h")
	for name in bib_names:gmatch("[^,%s]+") do
		local path = texdir .. "/" .. name:gsub("%.bib$", "") .. ".bib"
		if vim.fn.filereadable(path) == 1 then
			local in_entry = false
			for _, l in ipairs(vim.fn.readfile(path)) do
				if l:match("^%s*@") then
					in_entry = l:match("^%s*@%w+%s*{%s*" .. vim.pesc(key) .. "%s*,") ~= nil
				elseif in_entry then
					local dir = l:match("^%s*pkqlocaldir%s*=%s*{([^}]+)}")
					if dir then
						return dir
					end
				end
			end
		end
	end
end

local function citation_dir(key)
	local lines = vim.api.nvim_buf_get_lines(0, 0, -1, false)
	for _, l in ipairs(lines) do
		local folder = l:match("\\bibitem{" .. vim.pesc(key) .. "}%s*\\path{([^}]+)}")
		if folder then
			for _, base in ipairs({
				pkqMacHome .. "/project/paper_reading/pkq_citations",
				pkqMacHome .. "/project/paper_reading",
			}) do
				if directory_exists(base .. "/" .. folder) then
					return base .. "/" .. folder
				end
			end
			return nil, folder
		end
	end
	for _, l in ipairs(lines) do
		local names = l:match("^[^%%]*\\bibliography{([^}]+)}")
		if names then
			local dir = bib_pkqlocaldir(key, names)
			if dir then
				if directory_exists(dir) then
					return dir
				end
				return nil, dir
			end
		end
	end
end

vim.keymap.set("n", ",t", function()
	local line = vim.api.nvim_get_current_line():match("^%s*(.-)%s*$")

	if vim.bo.filetype == "tex" then
		local dir, folder = citation_dir(vim.fn.expand("<cword>"))
		if dir then
			local function open_dir()
				local pickers = Snacks.picker.get({ source = "explorer" })
				if #pickers > 0 then
					pickers[1]:close()
				end
				Snacks.explorer({ cwd = dir })
			end
			local downloaded = false
			for name in vim.fs.dir(dir) do
				if name:sub(1, 1) ~= "." and name ~= "arxiv_id.txt" and name ~= "citation.bib" then
					downloaded = true
					break
				end
			end
			if downloaded then
				open_dir()
				return
			end
			if vim.fn.filereadable(dir .. "/arxiv_id.txt") == 0 then
				vim.notify("arxiv_id.txt not found in " .. dir, vim.log.levels.WARN)
				return
			end
			vim.notify("Downloading arXiv source into " .. dir .. " ...")
			vim.system(
				{ "python3", "-I", pkqMacHome .. "/project/common_tools/arxiv_fetch.py", dir },
				{ text = true },
				function(res)
					vim.schedule(function()
						if res.code == 0 then
							vim.notify("Downloaded: " .. vim.trim(res.stdout or ""))
							open_dir()
						else
							vim.notify(
								"arxiv_fetch.py failed: " .. vim.trim((res.stderr or "") .. (res.stdout or "")),
								vim.log.levels.ERROR
							)
						end
					end)
				end
			)
			return
		elseif folder then
			vim.notify("Citation folder not found: " .. folder, vim.log.levels.WARN)
			return
		end
	end

	local word = vim.fn.expand("<cword>")
	if word and word ~= "" then
		local matches = vim.fn.glob(pkqMacHome .. "/project/zzzpkqoutput/*/" .. word, false, true)
		local output_dir = matches[1]
		if output_dir and directory_exists(output_dir) then
			local log_path = output_dir .. "/nohup_monitor.log"
			OpenOrSwitchToFile(log_path)
			-- ToggleAutoRefresh()
			return
		end
	end

	if line:sub(1, 1) == "/" then
		local expanded = vim.fn.expand(line)
		local stat = vim.loop.fs_stat(expanded)
		if stat then
			if stat.type == "directory" then
				Snacks.explorer({ cwd = expanded })
			else
				OpenOrSwitchToFile(expanded)
				-- ToggleAutoRefresh()
			end
			return
		end
	end
end, { noremap = true, desc = "Open path under cursor" })

--    if not python_package_exists('jedi') then
--        print('install jedi')
--        os.execute('pip install jedi')
--    end
--    if not python_package_exists('pynvim') then
--        print('install pynvim')
--        os.execute('pip install pynvim')
--    end

-- Open preview when entering Normal mode
local function cmd_exists(cmd)
	return vim.fn.exists(":" .. cmd) == 2
end

--vim.cmd([[ function! mkdp#autocmd#clear_buf() abort
--  silent! augroup MKDP_REFRESH_INIT
--    autocmd! * <buffer>
--  augroup END
--endfunction
--]])

--require('glow').setup({
--  -- your override config
--})
-- Open Glow immediately on markdown open
--

vim.g.mkdp_browserfunc = "MkdpBrowserReuse"

vim.cmd([[
function! MkdpBrowserReuse(url) abort
  let l:script = printf(
    \ 'tell application "Safari"' . "\n" .
    \ '  set targetURL to "%s"' . "\n" .
    \ '  set foundTab to false' . "\n" .
    \ '  repeat with w in windows' . "\n" .
    \ '    set tabIdx to 1' . "\n" .
    \ '    repeat with t in tabs of w' . "\n" .
    \ '      try' . "\n" .
    \ '        set u to URL of t' . "\n" .
    \ '        if (u starts with "http://localhost" or u starts with "http://127.0.0.1") and u contains "/page/" then' . "\n" .
    \ '          set URL of t to targetURL' . "\n" .
    \ '          set current tab of w to tab tabIdx of w' . "\n" .
    \ '          set foundTab to true' . "\n" .
    \ '          exit repeat' . "\n" .
    \ '        end if' . "\n" .
    \ '      end try' . "\n" .
    \ '      set tabIdx to tabIdx + 1' . "\n" .
    \ '    end repeat' . "\n" .
    \ '    if foundTab then exit repeat' . "\n" .
    \ '  end repeat' . "\n" .
    \ '  if not foundTab then' . "\n" .
    \ '    open location targetURL' . "\n" .
    \ '  end if' . "\n" .
    \ 'end tell', a:url)
  call jobstart(['osascript', '-e', l:script], {'detach': v:true})
endfunction
]])

vim.cmd([[
let g:mkdp_auto_start = 0
let g:mkdp_auto_close = 0
let g:mkdp_browser = 'safari'
let g:mkdp_markdown_css = expand('~/project/common_tools/mkdp_markdown.css')
]])

local grip_port = 6419
local grip_bin = pkqMacHome .. "/go/bin/go-grip"
local grip_root = nil

local function grip_running()
	return os.execute("curl -s -o /dev/null http://localhost:" .. grip_port) == 0
end

local function find_grip_root(path)
	local dir = vim.fn.fnamemodify(path, ":p:h")
	local prev = nil
	while dir ~= prev do
		if vim.fn.filereadable(dir .. "/README.md") == 1 or vim.fn.isdirectory(dir .. "/.git") == 1 then
			return dir
		end
		prev = dir
		dir = vim.fn.fnamemodify(dir, ":h")
	end
	return vim.fn.fnamemodify(path, ":p:h")
end

local function start_grip(root)
	if grip_running() and grip_root == root then
		return
	end
	os.execute("pkill -f 'go-grip' 2>/dev/null")
	vim.wait(500, function()
		return false
	end)
	grip_root = root
	local cmd = grip_bin .. " -b=false" .. " -p " .. grip_port .. " " .. vim.fn.shellescape(root)
	vim.fn.jobstart(cmd, { detach = true })
	local ok = vim.wait(5000, grip_running, 200)
	if not ok then
		vim.notify("go-grip failed to start on " .. root, vim.log.levels.ERROR)
	end
end

local _grip_refresh_timer = nil
local _grip_fs_watcher = nil
local _grip_fs_watched_path = nil

local function refresh_safari_grip()
	if not grip_root then
		return
	end
	if _grip_refresh_timer then
		_grip_refresh_timer:stop()
	end
	_grip_refresh_timer = vim.defer_fn(function()
		_grip_refresh_timer = nil
		local script = string.format(
			[[
tell application "Safari"
	if (count of windows) > 0 then
		set theURL to URL of current tab of front window
		if theURL starts with "http://localhost:%d" then
			set URL of current tab of front window to theURL
		end if
	end if
end tell]],
			grip_port
		)
		vim.fn.jobstart({ "osascript", "-e", script }, { detach = true })
	end, 300)
end

local function stop_grip_file_watcher()
	if _grip_fs_watcher then
		pcall(function()
			_grip_fs_watcher:stop()
		end)
		pcall(function()
			_grip_fs_watcher:close()
		end)
		_grip_fs_watcher = nil
		_grip_fs_watched_path = nil
	end
end

local function start_grip_file_watcher(filepath)
	if _grip_fs_watched_path == filepath and _grip_fs_watcher then
		return
	end
	stop_grip_file_watcher()
	local w = vim.uv.new_fs_event()
	if not w then
		return
	end
	_grip_fs_watcher = w
	_grip_fs_watched_path = filepath
	w:start(
		filepath,
		{},
		vim.schedule_wrap(function(err, _, events)
			if err then
				stop_grip_file_watcher()
				return
			end
			refresh_safari_grip()
			-- Restart watcher on rename (file replaced by atomic write)
			if events and events.rename then
				vim.defer_fn(function()
					if _grip_fs_watched_path == filepath then
						stop_grip_file_watcher()
						start_grip_file_watcher(filepath)
					end
				end, 200)
			end
		end)
	)
end

local function open_in_grip()
	local file = vim.fn.expand("%:p")
	local root = find_grip_root(file)

	start_grip(root)

	-- go-grip serves from the parent of the path it receives,
	-- so the URL includes root's basename as a prefix.
	local serve_root = vim.fn.fnamemodify(root, ":h")
	local rel = file:sub(#serve_root + 2)
	local url = "http://localhost:" .. grip_port .. "/" .. rel
	local app = vim.fn
		.system(
			[[osascript -e 'tell application "System Events" to get name of first application process whose frontmost is true']]
		)
		:gsub("%s+$", "")
	vim.fn.system('open -a "Safari" ' .. vim.fn.shellescape(url) .. " >/dev/null 2>&1 &")
	vim.defer_fn(function()
		vim.fn.system([[osascript -e 'tell application "]] .. app .. [[" to activate']])
	end, 600)
	start_grip_file_watcher(file)
end

local _mkdp_watchers = {}

local function stop_mkdp_watcher(buf)
	local w = _mkdp_watchers[buf]
	if not w then
		return
	end
	_mkdp_watchers[buf] = nil
	pcall(function()
		w.timer:stop()
		w.timer:close()
	end)
	pcall(function()
		w.fs:stop()
		w.fs:close()
	end)
end

local function start_mkdp_watcher(buf)
	local path = vim.api.nvim_buf_get_name(buf)
	stop_mkdp_watcher(buf)
	if path == "" or vim.fn.filereadable(path) == 0 then
		return
	end
	local fs = vim.uv.new_fs_event()
	local timer = vim.uv.new_timer()
	if not fs or not timer then
		return
	end
	local w = { fs = fs, timer = timer, renamed = false }
	_mkdp_watchers[buf] = w
	fs:start(
		path,
		{},
		vim.schedule_wrap(function(err, _, events)
			if _mkdp_watchers[buf] ~= w then
				return
			end
			if err or not vim.api.nvim_buf_is_valid(buf) then
				stop_mkdp_watcher(buf)
				return
			end
			if events and events.rename then
				w.renamed = true
			end
			timer:stop()
			timer:start(
				200,
				0,
				vim.schedule_wrap(function()
					if _mkdp_watchers[buf] ~= w or not vim.api.nvim_buf_is_valid(buf) then
						return
					end
					-- an atomic save (write temp file + rename) leaves the watcher on the old inode
					if w.renamed then
						start_mkdp_watcher(buf)
					end
					-- checktime on a modified buffer would raise the "file changed" prompt
					if not vim.bo[buf].modified then
						vim.api.nvim_buf_call(buf, function()
							vim.cmd("silent! checktime " .. buf)
						end)
					end
				end)
			)
		end)
	)
end

vim.api.nvim_create_autocmd({ "BufDelete", "BufWipeout" }, {
	pattern = "*.md",
	callback = function(args)
		stop_mkdp_watcher(args.buf)
	end,
})

--local _typora_opened = {}
--
--vim.api.nvim_create_autocmd("BufReadPost", {
--	pattern = "*.md",
--	callback = function(args)
--		local path = vim.api.nvim_buf_get_name(args.buf)
--		-- BufReadPost also fires when checktime reloads the buffer; open each file in Typora only once
--		if vim.bo[args.buf].buftype ~= "" or vim.fn.filereadable(path) == 0 or _typora_opened[path] then
--			return
--		end
--		_typora_opened[path] = true
--		vim.fn.jobstart({ "open", "-g", "-a", "Typora", path }, { detach = true })
--		start_mkdp_watcher(args.buf)
--	end,
--})

-- called by the preview server (lazy_nvim/markdown-preview.nvim/app/routes.js) on cmd+shift+click in Safari
function _G.PkqMkdpJump(buf, line)
	if not vim.api.nvim_buf_is_valid(buf) then
		return
	end
	local win = vim.fn.bufwinid(buf)
	if win ~= -1 then
		vim.api.nvim_set_current_win(win)
	else
		vim.api.nvim_set_current_buf(buf)
	end
	line = math.min(line, vim.api.nvim_buf_line_count(buf))
	vim.api.nvim_win_set_cursor(0, { line, 0 })
	vim.cmd("normal! zz")
	local app = vim.env.__CFBundleIdentifier
	if app and app ~= "" then
		vim.fn.jobstart({ "open", "-b", app }, { detach = true })
	end
end

vim.api.nvim_create_autocmd("FileType", {
	pattern = "markdown",
	callback = function()
		vim.opt_local.spell = false
		vim.keymap.set("n", "m", function()
			vim.b._pkq_mkdp_started = true
			vim.cmd("MarkdownPreview")
			start_mkdp_watcher(vim.api.nvim_get_current_buf())
		end, { buffer = true, desc = "Markdown Preview" })
	end,
})

vim.api.nvim_create_autocmd("FileChangedShellPost", {
	pattern = "*.md",
	callback = function()
		if vim.fn.exists(":MarkdownPreview") == 2 then
			if not vim.b._pkq_mkdp_started then
				vim.b._pkq_mkdp_started = true
				vim.cmd("MarkdownPreview")
			else
				-- mkdp refreshes only on CursorHold/CursorMoved, not on TextChanged
				vim.fn["mkdp#rpc#preview_refresh"]()
			end
		end
	end,
})

vim.api.nvim_create_autocmd("BufWritePost", {
	pattern = "*.md",
	callback = function()
		refresh_safari_grip()
	end,
})

--vim.api.nvim_create_autocmd("BufEnter", {
--  pattern = "*.md",
--  callback = function()
--    if vim.fn.mode() == "n" then
--      pcall(vim.cmd, "MarkdownPreview")
--    end
--  end,
--})

-- Close preview when editing
--vim.api.nvim_create_autocmd("InsertEnter", {
--  pattern = "*.md",
--  callback = function()
--    pcall(vim.cmd, "")
--  end,
--})
--
---- Re-open preview when back to normal mode
--vim.api.nvim_create_autocmd("InsertLeave", {
--  pattern = "*.md",
--  callback = function()
--    pcall(vim.cmd, "MarkdownPreview")
--  end,
--})
--

require("img-clip").setup({
	default = {
		dir_path = "pkq_md_imgs",
		relative_to_current_file = true,
		prompt_for_file_name = false,
	},
	filetypes = {
		tex = {
			dir_path = "figures",
			relative_to_current_file = false,
			use_absolute_path = true,
			template = "\\includegraphics[width=\\linewidth, height=0.5\\textheight, keepaspectratio]{$FILE_PATH}",
		},
	},
})

vim.keymap.set({ "n" }, "<leader>v", "<cmd>PasteImage<CR>", { desc = "Smart Cmd+V" })

require("mason").setup()

-- 1) nvim-cmp
vim.opt.completeopt = { "menu", "menuone", "noselect" }

-- local cmp = require("cmp")
--
-- cmp.setup({
-- 	mapping = cmp.mapping.preset.insert({
-- 		["<C-Space>"] = cmp.mapping.complete(), -- manually trigger
-- 		["<CR>"] = cmp.mapping.confirm({ select = true }),
-- 		["<Tab>"] = cmp.mapping.select_next_item(),
-- 		["<S-Tab>"] = cmp.mapping.select_prev_item(),
-- 	}),
-- 	sources = cmp.config.sources({
-- 		{ name = "nvim_lsp" },
-- 		{ name = "buffer" },
-- 		{ name = "path" },
-- 	}),
-- })

-- 2) Hook LSP capabilities into cmp
-- local capabilities = require("cmp_nvim_lsp").default_capabilities()

-- 3) Mason + LSPConfig
-- require("mason").setup()
-- require("mason-lspconfig").setup({
-- 	ensure_installed = { "pyright", "lua_ls" },
-- })

vim.lsp.config("pyright", {
	capabilities = capabilities,
	settings = {
		python = {
			analysis = {
				diagnosticSeverityOverrides = {
					reportPossiblyUnboundVariable = "none",
					reportMissingImports = "none",
					reportMissingModuleSource = "none",
				},
			},
		},
	},
})

vim.lsp.config("lua_ls", {
	capabilities = capabilities,
	settings = {
		Lua = { diagnostics = { globals = { "vim" } } },
	},
})

vim.diagnostic.config({
	signs = false,
})

vim.api.nvim_set_hl(0, "DiagnosticUnnecessary", { strikethrough = false })
vim.api.nvim_set_hl(0, "@markup.strikethrough", { strikethrough = false })
vim.api.nvim_set_hl(0, "@markup.strikethrough.markdown_inline", { strikethrough = false })

vim.api.nvim_create_autocmd("ColorScheme", {
	callback = function()
		vim.api.nvim_set_hl(0, "DiagnosticUnnecessary", { strikethrough = false })
		vim.api.nvim_set_hl(0, "@markup.strikethrough", { strikethrough = false })
		vim.api.nvim_set_hl(0, "@markup.strikethrough.markdown_inline", { strikethrough = false })
	end,
})

-- Filter out noisy pyright diagnostics
local pkq_suppress = {
	"is possibly unbound",
	"Expression value is unused",
	"Expected indented block",
}
do
	local orig = vim.lsp.handlers["textDocument/publishDiagnostics"]
	vim.lsp.handlers["textDocument/publishDiagnostics"] = function(err, result, ctx, config)
		local filtered = {}
		for _, d in ipairs(result.diagnostics or {}) do
			local dominated = false
			for _, pattern in ipairs(pkq_suppress) do
				if d.message and d.message:match(pattern) then
					dominated = true
					break
				end
			end
			if not dominated then
				table.insert(filtered, d)
			end
		end
		result.diagnostics = filtered
		return orig(err, result, ctx, config)
	end
end

-- Disable LSP formatting for all servers
vim.api.nvim_create_autocmd("LspAttach", {
	callback = function(args)
		local client = vim.lsp.get_client_by_id(args.data.client_id)
		if client then
			client.server_capabilities.documentFormattingProvider = false
			client.server_capabilities.documentRangeFormattingProvider = false
		end
		-- Force gy/gt buffer cycling after all LSP keymaps are set
		local buf = args.buf
		vim.defer_fn(function()
			if vim.api.nvim_buf_is_valid(buf) then
				vim.keymap.set(
					"n",
					"gy",
					"<cmd>BufferLineCycleNext<CR>",
					{ buffer = buf, noremap = true, silent = true }
				)
				vim.keymap.set(
					"n",
					"gt",
					"<cmd>BufferLineCyclePrev<CR>",
					{ buffer = buf, noremap = true, silent = true }
				)
				vim.keymap.set("n", "K", "<C-b>", { buffer = buf, noremap = true, silent = true, desc = "Page up" })
			end
		end, 500)
	end,
})

-- Keep fugitive :Gedit buffers alive when they lose focus
vim.api.nvim_create_autocmd("BufReadPost", {
	pattern = "fugitive://*",
	callback = function()
		vim.bo.bufhidden = "hide"
	end,
})

vim.lsp.enable("pyright")
vim.lsp.enable("lua_ls")

vim.lsp.config("ltex", {
	filetypes = { "tex", "latex", "bib" },
	settings = {
		ltex = {
			language = "en-US",
			additionalRules = { enablePickyRules = true },
			disabledRules = {
				["en-US"] = { "MORFOLOGIK_RULE_EN_US" },
			},
		},
	},
})
vim.lsp.enable("ltex")

vim.api.nvim_create_autocmd("FileType", {
	pattern = { "tex", "latex", "bib" },
	callback = function()
		vim.opt_local.spell = false
	end,
})

vim.keymap.set("n", "gj", vim.lsp.buf.definition, { noremap = true, silent = true })

-- require("Comment").setup({
-- 	operator_mapping = "?",
-- 	mappings = {
-- 		basic = false,
-- 		extra = false,
-- 	},
-- })

--local api = require("Comment.api")
--
--vim.keymap.set("n", "?", api.toggle.linewise.current)
--vim.keymap.set("v", "?", function()
--  api.toggle.linewise(vim.fn.visualmode())
--end)

require("gitsigns").setup({
	signs = {
		add = { text = "┃" },
		change = { text = "┃" },
		delete = { text = "_" },
		topdelete = { text = "‾" },
		changedelete = { text = "~" },
		untracked = { text = "┆" },
	},
	signs_staged = {
		add = { text = "┃" },
		change = { text = "┃" },
		delete = { text = "_" },
		topdelete = { text = "‾" },
		changedelete = { text = "~" },
		untracked = { text = "┆" },
	},
	signs_staged_enable = true,
	signcolumn = true, -- Toggle with `:Gitsigns toggle_signs`
	numhl = false, -- Toggle with `:Gitsigns toggle_numhl`
	linehl = false, -- Toggle with `:Gitsigns toggle_linehl`
	word_diff = false, -- Toggle with `:Gitsigns toggle_word_diff`
	watch_gitdir = {
		follow_files = true,
	},
	auto_attach = true,
	attach_to_untracked = false,
	current_line_blame = false, -- Toggle with `:Gitsigns toggle_current_line_blame`
	current_line_blame_opts = {
		virt_text = true,
		virt_text_pos = "eol", -- 'eol' | 'overlay' | 'right_align'
		delay = 1000,
		ignore_whitespace = false,
		virt_text_priority = 100,
		use_focus = true,
	},
	current_line_blame_formatter = "<author>, <author_time:%R> - <summary>",
	sign_priority = 6,
	update_debounce = 100,
	status_formatter = nil, -- Use default
	max_file_length = 40000, -- Disable if file is longer than this (in lines)
	preview_config = {
		-- Options passed to nvim_open_win
		style = "minimal",
		relative = "cursor",
		row = 0,
		col = 1,
	},
})

vim.keymap.set("n", "<leader>h", require("gitsigns").preview_hunk, { desc = "Preview git hunk" })

-- Cmd+Z to undo in normal and insert mode
vim.keymap.set("n", "<D-z>", "u", { noremap = true, silent = true, desc = "Undo" })
vim.keymap.set("i", "<D-z>", "<C-o>u", { noremap = true, silent = true, desc = "Undo" })

vim.opt.number = true
vim.opt.wrap = true
vim.opt.linebreak = true
vim.opt.breakindent = true
vim.opt.spell = false
vim.opt.undofile = false
vim.opt.expandtab = true
vim.opt.tabstop = 4
vim.opt.shiftwidth = 4
vim.opt.softtabstop = 4
vim.opt.conceallevel = 0 -- Show all markup syntax (don't hide image links, etc.)
-- Only GUI frontends (Neovide, nvim-qt, ...) honour linespace; in a terminal the emulator sets line height.
vim.opt.linespace = 6
-- File diff (no git): mark first file with ;d, then ;d on second file to compare
local _pkq_diff_file = nil

local function diff_two_files(file_a, file_b)
	vim.cmd("tabnew " .. vim.fn.fnameescape(file_a))
	vim.cmd("diffthis")
	vim.cmd("vsplit " .. vim.fn.fnameescape(file_b))
	vim.cmd("diffthis")
end

vim.api.nvim_create_user_command("DiffFiles", function(args)
	local parts = {}
	for w in args.args:gmatch("%S+") do
		table.insert(parts, w)
	end
	if #parts ~= 2 then
		vim.notify("Usage: :DiffFiles <file1> <file2>", vim.log.levels.WARN)
		return
	end
	diff_two_files(parts[1], parts[2])
end, { nargs = "+", complete = "file", desc = "Diff two arbitrary files side by side" })

-- 重映射 gt/gy: use BufferLine commands since LazyVim uses buffers as "tabs"
vim.defer_fn(function()
	vim.keymap.set("x", "V", function()
		if vim.fn.mode() == "\22" then
			return "<Ignore>"
		end
		return "V"
	end, { expr = true, noremap = true, silent = true, desc = "Disable V in visual block mode" })
	vim.keymap.set("x", "G", function()
		vim.cmd("normal! G$")
	end, { silent = true, desc = "Go to end of file + end of line" })
	-- After yank in visual mode, move cursor to end of selection
	vim.keymap.set("x", "y", "ygv<Esc>", { noremap = true, silent = true, desc = "Yank and go to end" })
	-- Remap gt/gy for buffer cycling (override LazyVim's gy = Goto Type Definition)
	-- vim.keymap.set(
	-- 	"n",
	-- 	"gt",
	-- 	"<cmd>BufferLineCyclePrev<CR>",
	-- 	{ noremap = true, silent = true, desc = "Previous buffer" }
	-- )
	-- vim.keymap.set("n", "gy", "<cmd>BufferLineCycleNext<CR>", { noremap = true, silent = true, desc = "Next buffer" })
	vim.keymap.set(
		"v",
		"<leader>s",
		":<C-u>lua _pkq_my_replace()<CR>",
		{ noremap = true, silent = true, desc = "Search and replace selection" }
	)
	vim.keymap.set(
		"n",
		"<leader>s",
		"<cmd>lua _pkq_my_replace_normal()<CR>",
		{ noremap = true, silent = true, desc = "Search and replace (prompt both)" }
	)
	-- Disable F after flash.nvim has loaded (flash overrides f/F/t/T)
	vim.keymap.set("n", "F", "<Nop>", { noremap = true, silent = true })
	-- ; prefixed keymaps (must be deferred, flash.nvim overrides ; otherwise)
	vim.keymap.set("n", ";q", function()
		if vim.bo.buftype == "terminal" then
			vim.cmd("bd!")
		else
			vim.cmd("bd")
		end
	end, { noremap = true, silent = true, desc = "Close current buffer" })
	vim.keymap.set("n", ";a", function()
		-- batch timers live in this nvim: quitting would stop the remaining runs and the log tabs,
		-- but once a select_running_job.sh is started (detached, it outlives nvim) quitting is allowed
		if _G.pkq_batch_running then
			vim.notify(
				"Batch still running and select_running_job not started yet, not quitting (use :qa to force)",
				vim.log.levels.WARN
			)
			return
		end
		vim.cmd("qall")
	end, { noremap = true, silent = true, desc = "Quit all" })
	vim.keymap.set(
		"n",
		";e",
		":lua ToggleAutoRefresh()<CR>",
		{ noremap = true, silent = true, desc = "Toggle auto-refresh" }
	)
	vim.keymap.set("n", ";w", "<cmd>lua myWriteFile()<CR>", { noremap = true, silent = true, desc = "Save file" })
	vim.keymap.set("n", ";d", function()
		local cur = vim.fn.expand("%:p")
		if cur == "" then
			vim.notify("No file in current buffer", vim.log.levels.WARN)
			return
		end
		if _pkq_diff_file == nil then
			_pkq_diff_file = cur
			vim.notify("Diff A: " .. vim.fn.fnamemodify(cur, ":.") .. "  (open file B and press ;d)")
		else
			local file_a = _pkq_diff_file
			_pkq_diff_file = nil
			if file_a == cur then
				vim.notify("Same file — diff cancelled", vim.log.levels.WARN)
				return
			end
			diff_two_files(file_a, cur)
		end
	end, { noremap = true, silent = true, desc = "Diff: mark A / compare with B" })

	-- Format current buffer with conform.nvim
	vim.keymap.set({ "n", "v" }, "<leader>cf", function()
		local ok, conform = pcall(require, "conform")
		if not ok then
			vim.notify("conform.nvim not loaded!", vim.log.levels.ERROR)
			return
		end
		local formatters = conform.list_formatters()
		if #formatters == 0 then
			vim.notify("No formatters available for this filetype", vim.log.levels.WARN)
			return
		end
		vim.notify("Formatting with: " .. formatters[1].name, vim.log.levels.INFO)
		conform.format({ async = true, lsp_fallback = true })
	end, { desc = "Format buffer" })
end, 500)
vim.o.clipboard = "unnamedplus"

-- Skim runs skim_inverse.sh on Cmd+Shift+click only when a sync file sits next to the PDF. For a PDF with no
-- sync file and no .tex of the same name, write a <name>.pdfsync whose every page maps to the PDF itself, and
-- register this nvim's socket for the PDF's directory so skim_inverse.sh reaches it.
-- Skim needs a record on the clicked page, hence one per page.
function PkqWritePdfsync(pdf_path)
	pdf_path = vim.uv.fs_realpath(pdf_path) or pdf_path
	local base = pdf_path:gsub("%.[pP][dD][fF]$", "")
	for _, ext in ipairs({ ".synctex.gz", ".synctex", ".tex" }) do
		if vim.uv.fs_stat(base .. ext) then
			return
		end
	end
	if not vim.uv.fs_stat(base .. ".pdfsync") then
		local pages = tonumber(vim.trim(vim.fn.system({ "mdls", "-raw", "-name", "kMDItemNumberOfPages", pdf_path })))
			or 2000
		local lines = { vim.fn.fnamemodify(pdf_path, ":t"), "version 1" }
		for p = 1, pages do
			vim.list_extend(lines, { "s " .. p, "l " .. p .. " 1", "p " .. p .. " 0 0" })
		end
		vim.fn.writefile(lines, base .. ".pdfsync")
	end
	if vim.v.servername ~= "" then
		local server_dir = "/tmp/nvim_vimtex_servers"
		vim.fn.mkdir(server_dir, "p")
		local key = vim.fn.fnamemodify(pdf_path, ":h"):gsub("/", "_")
		vim.fn.writefile({ vim.v.servername }, server_dir .. "/" .. key)
	end
end

function PkqSkimZoom()
	vim.fn.jobstart({
		"osascript",
		"-e",
		table.concat({
			'tell application "Skim"',
			"  if not (zoomed of window 1) then set zoomed of window 1 to true",
			"  tell front document",
			"    set view settings to {scale factor:5.0, auto scales:false}",
			"  end tell",
			"end tell",
		}, "\n"),
	}, { detach = true })
end

-- Open PDF in Skim, zoomed like the view after a tex compile
vim.api.nvim_create_autocmd("BufReadCmd", {
	pattern = "*.pdf",
	callback = function(ev)
		local pdf_path = vim.api.nvim_buf_get_name(ev.buf)
		pcall(PkqWritePdfsync, pdf_path)
		vim.fn.system({ "open", "-a", "Skim", pdf_path })
		vim.fn.system({ "osascript", "-e", 'tell application "Skim" to activate' })
		vim.defer_fn(PkqSkimZoom, 500)
		vim.defer_fn(function()
			if vim.api.nvim_buf_is_valid(ev.buf) then
				vim.cmd("bd! " .. ev.buf)
			end
		end, 200)
	end,
})

local function run_in_terminal_app(cmd, app, auto_run)
	app = app or "terminal"
	if auto_run == nil then
		auto_run = true
	end
	local enter_key = auto_run and "\n\t\t\tkey code 36" or ""
	if app == "kitty" then
		local escaped = cmd:gsub("\\", "\\\\"):gsub('"', '\\"')
		local script = string.format([[
tell application "System Events"
	set found to false
	if exists process "kitty" then
		tell process "kitty"
			repeat with w in windows
				set wName to name of w
				if wName ends with "zsh" or wName ends with "bash" or wName ends with "fish" or wName ends with "sh" then
					perform action "AXRaise" of w
					set frontmost to true
					delay 0.3
					keystroke "%s"]] .. enter_key .. [[

					set found to true
					exit repeat
				end if
			end repeat
		end tell
	end if
	if not found then
		tell application "kitty" to activate
		delay 0.5
		tell process "kitty"
			set frontmost to true
			keystroke "n" using command down
			delay 0.5
			keystroke "%s"]] .. enter_key .. [[

		end tell
	end if
end tell]], escaped, escaped)
		vim.fn.jobstart({ "osascript", "-e", script }, { detach = true })
	else
		local escaped = cmd:gsub("\\", "\\\\"):gsub('"', '\\"')
		local run_action
		if auto_run then
			run_action = string.format(
				[[
		do script "%s" in idleTab
	else
		do script "%s"]],
				escaped,
				escaped
			)
		else
			run_action = string.format(
				[[
		set prevClip to the clipboard
		set the clipboard to "%s"
		tell application "System Events"
			keystroke "v" using command down
		end tell
		delay 0.1
		set the clipboard to prevClip
	else
		do script ""
		delay 0.5
		repeat 30 times
			if busy of selected tab of front window is false then exit repeat
			delay 0.2
		end repeat
		delay 0.1
		set prevClip to the clipboard
		set the clipboard to "%s"
		tell application "System Events"
			keystroke "v" using command down
		end tell
		delay 0.1
		set the clipboard to prevClip]],
				escaped,
				escaped
			)
		end
		local script = string.format(
			[[
tell application "Terminal"
	activate
	set idleTab to missing value
	set shells to {"bash", "zsh", "fish", "sh", "login", "-bash", "-zsh", "-fish", "-sh"}
	repeat with w in windows
		repeat with t in tabs of w
			if busy of t is false then
				set procList to processes of t
				set allShell to true
				repeat with p in procList
					set isShell to false
					repeat with s in shells
						if (contents of p) is equal to (contents of s) then
							set isShell to true
							exit repeat
						end if
					end repeat
					if not isShell then
						set allShell to false
						exit repeat
					end if
				end repeat
				if allShell then
					set idleTab to t
					set frontWindow to w
					exit repeat
				end if
			end if
		end repeat
		if idleTab is not missing value then exit repeat
	end repeat
	if idleTab is not missing value then
		set selected tab of frontWindow to idleTab
		set index of frontWindow to 1
		%s
	end if
end tell]],
			run_action
		)
		vim.fn.jobstart({ "osascript", "-e", script }, { detach = true })
	end
end
local claude_sessions_dir = pkqMacHome .. "/project/claude_settings/.claude/projects/-Users-jinma63-project"
vim.api.nvim_create_autocmd("BufReadPost", {
	pattern = "*.jsonl",
	once = false,
	callback = function(ev)
		if vim.b[ev.buf]._claude_resumed then
			return
		end
		local file = vim.fn.fnamemodify(vim.api.nvim_buf_get_name(ev.buf), ":p")
		local dir = vim.uv.fs_realpath(vim.fn.fnamemodify(file, ":h"))
		if not dir or dir ~= vim.uv.fs_realpath(claude_sessions_dir) then
			return
		end
		vim.b[ev.buf]._claude_resumed = true
		local session_id = vim.fn.fnamemodify(file, ":t:r")
		run_in_terminal_app("cd " .. pkqMacHome .. "/project && claude --resume " .. session_id, "terminal")
	end,
})

local function close_buf_keep_windows(buf)
	for _, win in ipairs(vim.fn.win_findbuf(buf)) do
		local target
		local alt = vim.api.nvim_win_call(win, function()
			return vim.fn.bufnr("#")
		end)
		if alt > 0 and alt ~= buf and vim.api.nvim_buf_is_valid(alt) and vim.bo[alt].buflisted then
			target = alt
		else
			for _, b in ipairs(vim.api.nvim_list_bufs()) do
				if b ~= buf and vim.api.nvim_buf_is_valid(b) and vim.bo[b].buflisted then
					target = b
					break
				end
			end
		end
		vim.api.nvim_win_set_buf(win, target or vim.api.nvim_create_buf(true, false))
	end
	pcall(vim.api.nvim_buf_delete, buf, { force = true })
end

-- only buffers whose file was read from / written to disk, so new unsaved files are never closed
local function close_deleted_bufs()
	for _, buf in ipairs(vim.api.nvim_list_bufs()) do
		if
			vim.api.nvim_buf_is_valid(buf)
			and vim.b[buf]._pkq_on_disk
			and vim.bo[buf].buftype == ""
			and not vim.bo[buf].modified
		then
			local name = vim.api.nvim_buf_get_name(buf)
			if name ~= "" and vim.fn.filereadable(name) == 0 and vim.fn.isdirectory(name) == 0 then
				close_buf_keep_windows(buf)
			end
		end
	end
end

vim.api.nvim_create_autocmd({ "BufReadPost", "BufWritePost" }, {
	callback = function(ev)
		if vim.bo[ev.buf].buftype == "" then
			vim.b[ev.buf]._pkq_on_disk = true
		end
	end,
})

vim.api.nvim_create_autocmd({ "FocusGained", "BufEnter", "FileChangedShellPost", "ShellCmdPost" }, {
	callback = function()
		vim.schedule(close_deleted_bufs)
	end,
})

-- reload files modified outside nvim before editing them (autoread reloads unmodified buffers silently)
-- :checktime with no argument checks every loaded buffer, not just the current one
vim.o.autoread = true
vim.api.nvim_create_autocmd({ "FocusGained", "BufEnter", "CursorHold", "InsertEnter" }, {
	command = "silent! checktime",
})

-- After a tex buffer is reloaded from disk (external edit), compile it once, same as on save
vim.api.nvim_create_autocmd("FileChangedShellPost", {
	pattern = "*.tex",
	callback = function(args)
		local buf = args.buf
		if not vim.api.nvim_buf_is_valid(buf) or vim.bo[buf].buftype ~= "" then
			return
		end
		if _G.PkqLatexCompile then
			vim.api.nvim_buf_call(buf, _G.PkqLatexCompile)
		end
	end,
})

-- vim.keymap.set("n", "fj", function()
-- 	local log = vim.fn.expand("~/hammerspoon_cmd.log")
-- 	OpenOrSwitchToFile(log)
-- 	vim.cmd("edit!")
-- 	vim.cmd("normal! G")
-- end, { noremap = true, silent = true, desc = "Open hammerspoon cmd log" })

local function parse_batch_file(batch_file)
	local f = io.open(batch_file, "r")
	if not f then
		return nil
	end

	local keys_order = {}
	local keys_values = {}
	local server_gpu = {}
	local pending_line = nil
	for line in f:lines() do
		-- Handle line continuation (trailing backslash)
		if pending_line then
			line = pending_line .. line
			pending_line = nil
		end
		if line:match("\\%s*$") then
			pending_line = line:gsub("\\%s*$", "")
		else
			local trimmed = line:match("^%s*(.-)%s*$")
			if trimmed ~= "" and trimmed:sub(1, 1) ~= "#" then
				local key, value = trimmed:match("^export%s+(%S-)=(.*)$")
				if not key then
					key, value = trimmed:match("^(%S-)=(.*)$")
				end
				if value then
					value = value:match("^%s*(.-)%s*$")
				end
				if key == "PKQ_SERVER_NAME" and value then
					local name, gpu = value:match("^(.-)%s*,%s*(%d+)$")
					if name then
						value = name
						server_gpu[name] = gpu
					end
				end
				if key and key ~= "" then
					if not keys_values[key] then
						keys_values[key] = {}
						keys_order[#keys_order + 1] = key
					end
					-- PKQ_GPU_NUM is a single setting: the later occurrence overrides earlier ones
					if key == "PKQ_GPU_NUM" then
						keys_values[key] = {}
					end
					for _, existing in ipairs(keys_values[key]) do
						if existing == value then
							f:close()
							return nil, "Duplicate: " .. key .. "=" .. value
						end
					end
					keys_values[key][#keys_values[key] + 1] = value
				end
			end
		end
	end
	f:close()

	-- Cartesian product of all key values: the last key in combo_order varies fastest.
	-- PKQ_SERVER_NAME is moved to the end so consecutive runs cycle through servers first
	local combo_order = {}
	for _, k in ipairs(keys_order) do
		if k ~= "PKQ_SERVER_NAME" then
			combo_order[#combo_order + 1] = k
		end
	end
	if keys_values["PKQ_SERVER_NAME"] then
		combo_order[#combo_order + 1] = "PKQ_SERVER_NAME"
	end
	-- PKQ_GPU_NUM comes from the server's ",<n>" suffix (default 1) unless the file sets it explicitly;
	-- it goes right after PKQ_SERVER_NAME in keys_order so later exports such as MEM_PER_TASK can use it
	local gpu_from_server = keys_values["PKQ_SERVER_NAME"] ~= nil and keys_values["PKQ_GPU_NUM"] == nil
	if gpu_from_server then
		for i, k in ipairs(keys_order) do
			if k == "PKQ_SERVER_NAME" then
				table.insert(keys_order, i + 1, "PKQ_GPU_NUM")
				break
			end
		end
	end
	local entries = {}
	local function build_combo(idx, current)
		if idx > #combo_order then
			if gpu_from_server then
				current["PKQ_GPU_NUM"] = server_gpu[current["PKQ_SERVER_NAME"]] or "1"
			end
			local raw_parts = {}
			for _, k in ipairs(keys_order) do
				raw_parts[#raw_parts + 1] = k .. "=" .. current[k]
			end
			entries[#entries + 1] = { overrides = vim.deepcopy(current), raw = table.concat(raw_parts, " ") }
			return
		end
		local key = combo_order[idx]
		for _, val in ipairs(keys_values[key]) do
			current[key] = val
			build_combo(idx + 1, current)
		end
	end
	build_combo(1, {})
	return entries, nil, keys_order
end

local function generate_from_template(template_path, output_path, overrides, keys_order)
	local lines = {}
	local f = io.open(template_path, "r")
	if not f then
		return false, "Cannot open template: " .. template_path
	end
	for l in f:lines() do
		lines[#lines + 1] = l
	end
	f:close()

	-- Save all values before template matching removes matched keys
	local all_values = {}
	for k, v in pairs(overrides) do
		all_values[k] = v
	end

	for i, l in ipairs(lines) do
		for key, value in pairs(overrides) do
			local prefix_export = "export " .. key .. "="
			local prefix_comment = "# " .. key .. "="
			local prefix_plain = key .. "="
			if l:sub(1, #prefix_export) == prefix_export then
				lines[i] = prefix_export .. value
				overrides[key] = nil
				break
			elseif l:sub(1, #prefix_comment) == prefix_comment then
				lines[i] = prefix_comment .. value
				overrides[key] = nil
				break
			elseif l:sub(1, #prefix_plain) == prefix_plain then
				lines[i] = prefix_plain .. value
				overrides[key] = nil
				break
			end
		end
	end

	-- Always prepend ALL overrides in batch-file order so variable
	-- references like ${PKQ_TASK_NAMES} expand correctly
	local prepend = {}
	if keys_order then
		for _, key in ipairs(keys_order) do
			if all_values[key] ~= nil then
				prepend[#prepend + 1] = "export " .. key .. "=" .. all_values[key]
			end
		end
	else
		for key, value in pairs(all_values) do
			prepend[#prepend + 1] = "export " .. key .. "=" .. value
		end
		table.sort(prepend)
	end

	os.remove(output_path)
	f = io.open(output_path, "w")
	if not f then
		return false, "Cannot write file: " .. output_path
	end
	if #prepend > 0 then
		f:write(table.concat(prepend, "\n") .. "\n")
	end
	f:write(table.concat(lines, "\n") .. "\n")
	f:close()
	return true, nil
end

-- batch state for the fr mapping: ;a refuses to quit while running, and caffeinate keeps the Mac
-- awake (sleep drops the ssh connections a running meta_script.sh needs)
function pkq_batch_start()
	pkq_batch_stop()
	_G.pkq_batch_running = true
	-- -w: caffeinate also exits if nvim dies
	_G.pkq_caffeinate_job = vim.fn.jobstart({ "caffeinate", "-i", "-w", tostring(vim.fn.getpid()) })
end

function pkq_batch_stop()
	_G.pkq_batch_running = false
	if _G.pkq_caffeinate_job and _G.pkq_caffeinate_job > 0 then
		vim.fn.jobstop(_G.pkq_caffeinate_job)
	end
	_G.pkq_caffeinate_job = nil
end

-- stop the batch and bring the app holding the error to the front:
-- kitty (nvim) for errors in the lua code, Terminal for a failed meta_script.sh run
local function pkq_batch_fail(msg, app)
	pkq_batch_stop()
	vim.notify(msg, vim.log.levels.ERROR)
	vim.fn.jobstart({ "open", "-a", app or "kitty" }, { detach = true })
end

-- wrap a batch timer callback so a lua error stops the timer and the batch instead of repeating every tick
local function batch_timer_cb(timer, fn)
	return vim.schedule_wrap(function()
		local ok, err = pcall(fn)
		if not ok then
			if not timer:is_closing() then
				timer:stop()
				timer:close()
			end
			pkq_batch_fail("Batch error: " .. tostring(err))
		end
	end)
end

local run_batch_step

local function run_batch_sequence(...)
	local ok, err = pcall(run_batch_step, ...)
	if not ok then
		pkq_batch_fail("Batch error: " .. tostring(err))
	end
end

run_batch_step = function(template_path, output_path, batch_entries, index, keys_order, seen_servers)
	seen_servers = seen_servers or {}
	if index > #batch_entries then
		vim.notify("Batch run complete (" .. #batch_entries .. " runs finished)", vim.log.levels.INFO)
		return
	end

	local entry = batch_entries[index]
	-- tmpdate recreated whenever run_batch_sequence(); it also names this run's config local_<tmpdate>.sh
	local tmpdate = os.date("%Y%m%d%H%M%S")
	local config_path = output_path:format(tmpdate) -- if not use tmpdate, then first run may not finish read it when next run override it
	local cmd_base = "bash ~/project/common_tools/meta_script.sh " .. config_path .. " "

	if index == 1 then
		-- drop the per-run configs of previous batches
		for _, old in ipairs(vim.fn.glob(output_path:format("*"), false, true)) do
			vim.fn.delete(old)
		end
	end
	local f_out = io.open(config_path, "w")
	if not f_out then
		pkq_batch_fail("Cannot write file: " .. config_path)
		return
	end
	for _, key in ipairs(keys_order) do
		if entry.overrides[key] ~= nil then
			f_out:write("export " .. key .. "=" .. entry.overrides[key] .. "\n")
		end
	end
	f_out:close()

	-- local ok, err = generate_from_template(template_path, output_path, vim.deepcopy(entry.overrides))
	-- if not ok then
	-- 	vim.notify("Batch stopped: " .. err, vim.log.levels.ERROR)
	-- 	return
	-- end

	local prefix = pkqMacHome .. "/project/"
	local rel = output_path:sub(#prefix + 1)
	local dir_name = rel:match("^([^/]+)")
	if not dir_name then
		pkq_batch_fail("File is not under " .. prefix)
		return
	end
	local log_dir = prefix .. "zzzpkqoutput/" .. dir_name
	vim.fn.mkdir(log_dir, "p")
	vim.fn.mkdir(log_dir .. "/" .. tmpdate, "p")
	local log_file = log_dir .. "/" .. tmpdate .. "/nohup_monitor.log"

	local cmd = "bash "
		.. pkqMacHome
		.. "/project/common_tools/meta_script.sh "
		.. vim.fn.shellescape(config_path)
		.. " "
		.. tmpdate
	-- here shellescape is to correct interpret path with space
	local run_flags = ""
	-- a group is a run of consecutive entries that differ only in PKQ_SERVER_NAME
	-- (parse_batch_file varies PKQ_SERVER_NAME fastest); flag its first and last entry
	local function group_key(i)
		local parts = {}
		for _, key in ipairs(keys_order) do
			if key ~= "PKQ_SERVER_NAME" and key ~= "PKQ_GPU_NUM" then
				parts[#parts + 1] = key .. "=" .. tostring(batch_entries[i].overrides[key])
			end
		end
		return table.concat(parts, "\n")
	end
	local group_of = { 1 }
	for i = 2, #batch_entries do
		group_of[i] = group_of[i - 1] + (group_key(i) ~= group_key(i - 1) and 1 or 0)
	end
	local group_num = group_of[index]
	local num_groups = group_of[#batch_entries]
	local is_group_end = index == #batch_entries or group_key(index) ~= group_key(index + 1)
	-- every run carries its group, so meta_script.sh records its job in remote_job_idgroup<N>.txt
	if index == 1 then
		-- drop job lists left over from previous batches
		local function delete_and_close(old)
			vim.fn.delete(old)
			local full = vim.fn.fnamemodify(old, ":p")
			for _, buf in ipairs(vim.api.nvim_list_bufs()) do
				if vim.api.nvim_buf_get_name(buf) == full then
					pcall(vim.api.nvim_buf_delete, buf, { force = true })
				end
			end
		end
		for _, old in ipairs(vim.fn.glob(log_dir .. "/remote_job_id*.txt", false, true)) do
			delete_and_close(old)
		end
		-- for _, old in ipairs(vim.fn.glob(log_dir .. "/select_running_job/*", false, true)) do
		-- 	delete_and_close(old)
		-- end
		-- number of finished groups, for the last run's timer
		_G.pkq_batch_groups = { done = 0 }
	end
	local function mark_group_done()
		local groups = _G.pkq_batch_groups
		groups.done = groups.done + 1
		-- the last group to finish is the batch's final step
		if groups.done == num_groups then
			pkq_batch_stop()
		end
	end
	run_flags = run_flags .. " group" .. group_num
	if is_group_end then
		run_flags = run_flags .. " end"
	end
	cmd = cmd .. run_flags
	vim.fn.writefile({ cmd }, log_file)

	local bg_cmd = cmd --.. " >> " .. vim.fn.shellescape(log_file) .. " 2>&1"
	-- local full_cmd = cmd_base .. tmpdate .. run_flags
	-- vim.fn.setreg("+", full_cmd)

	local function start_run()
		vim.notify(string.format("Batch run [%d/%d]", index, #batch_entries), vim.log.levels.INFO)
		local tmux = vim.fn.exepath("tmux")
		if tmux == "" then
			tmux = vim.fn.filereadable("/opt/homebrew/bin/tmux") == 1 and "/opt/homebrew/bin/tmux"
				or "/usr/local/bin/tmux"
		end
		local groups = _G.pkq_batch_groups
		groups.tmux_prefix = groups.tmux_prefix or ("pkqbatch" .. tmpdate)
		local session = groups.tmux_prefix .. "_group" .. group_num
		local is_group_start = index == 1 or group_key(index) ~= group_key(index - 1)
		local pane
		if is_group_start then
			-- created detached from nvim so that later runs of the group can split it before Terminal attaches
			pane = vim.trim(vim.fn.system({
				tmux,
				"new-session",
				"-d",
				"-s",
				session,
				"-x",
				"240",
				"-y",
				"60",
				"-P",
				"-F",
				"#{pane_id}",
			}))
		else
			pane = vim.trim(vim.fn.system({
				tmux,
				"split-window",
				"-h",
				"-t",
				session,
				"-P",
				"-F",
				"#{pane_id}",
			}))
			vim.fn.system({ tmux, "select-layout", "-t", session, "even-horizontal" })
		end
		if vim.v.shell_error ~= 0 or pane == "" or not pane:match("^%%") then
			pkq_batch_fail(string.format("tmux failed for run %d (session %s): %s", index, session, pane))
			return
		end
		-- keys typed while the pane's bash still loads its profile are echoed by the tty and then again after the prompt
		local function send_when_prompt(tries)
			local screen = vim.fn.system({ tmux, "capture-pane", "-p", "-t", pane })
			if screen:match("%$%s*$") or tries >= 100 then
				vim.fn.system({ tmux, "send-keys", "-t", pane, "-l", bg_cmd })
				vim.fn.system({ tmux, "send-keys", "-t", pane, "Enter" })
			else
				vim.defer_fn(function()
					send_when_prompt(tries + 1)
				end, 100)
			end
		end
		send_when_prompt(0)
		groups.group_runs = groups.group_runs or {}
		groups.group_runs[group_num] = groups.group_runs[group_num] or {}
		table.insert(groups.group_runs[group_num], { tmpdate = tmpdate, pane = pane })
		if is_group_end then
			-- meta_script.sh signals each channel when its run ends; a signal sent before this wait starts is not lost
			for _, run in ipairs(groups.group_runs[group_num]) do
				vim.fn.jobstart({ tmux, "wait-for", "pkq_run_end_" .. run.tmpdate }, {
					on_exit = function(_, code)
						if code ~= 0 then
							return
						end
						vim.defer_fn(function()
							vim.fn.system({ tmux, "kill-pane", "-t", run.pane })
							vim.fn.system({ tmux, "select-layout", "-t", session, "even-horizontal" })
						end, 5000)
					end,
				})
			end
			vim.fn.jobstart({
				"osascript",
				pkqMacHome .. "/project/common_tools/run_in_idle_terminal.applescript",
				-- relies on the Terminal profile counting a tab running tmux as busy, so the chosen tab is never in tmux
				tmux .. " attach -t " .. session,
			}, { detach = true }) -- in terminal setting profile, set tmux would be count as busy
		end
		-- within a group, launch the next run without waiting for this one;
		-- only the group's last run starts the group's selection below, and the next group waits for it to finish
		if not is_group_end then
			vim.defer_fn(function()
				run_batch_sequence(template_path, output_path, batch_entries, index + 1, keys_order, seen_servers)
			end, 2000)
			return
		end

		-- select one running job among group g's jobs, wait for it to write group<g>_done, then open its monitor log
		local function start_group_selection(g, jobs_file)
			local select_dir = log_dir .. "/select_running_job"
			local select_log_file = select_dir .. "/group" .. g
			vim.fn.mkdir(select_dir, "p")
			-- drop the done file of a previous batch
			vim.fn.delete(select_log_file .. "_done")
			local select_cmd = "bash "
				.. vim.fn.shellescape(pkqMacHome .. "/project/common_tools/select_running_job.sh")
				.. " "
				.. vim.fn.shellescape(jobs_file)
				.. " remoteslurm group"
				.. g
			vim.fn.writefile({ select_cmd, "" }, select_log_file)
			local select_argv = "bash "
				.. pkqMacHome
				.. "/project/common_tools/select_running_job.sh "
				.. jobs_file
				.. " remoteslurm group"
				.. g
			local old_pids = vim.fn.systemlist({
				"pgrep",
				"-f",
				"-x",
				(select_argv:gsub("[%^%$%.%*%+%?%(%)%[%]%{%}%|\\]", "\\%0")),
			})
			for _, old_pid in ipairs(old_pids) do
				old_pid = tonumber(vim.trim(old_pid))
				if old_pid then
					vim.loop.kill(-old_pid, "sigusr1")
				end
			end
			-- created before the job so that a failed selection can stop it
			local done_timer = vim.loop.new_timer()
			local killed_by_user = false
			local select_job = vim.fn.jobstart({
				"bash",
				"-c",
				"exec " .. select_cmd .. " >>" .. vim.fn.shellescape(select_log_file) .. " 2>&1",
			}, {
				detach = true,
				-- the next group starts only once this group's select_running_job.sh has exited cleanly
				on_exit = function(_, code)
					vim.schedule(function()
						if code ~= 0 then
							-- no group<g>_done will come: stop waiting for it
							if not done_timer:is_closing() then
								done_timer:stop()
								done_timer:close()
							end
							if killed_by_user then
								pkq_batch_fail(string.format("select_running_job.sh of group %d killed by user", g))
							else
								pkq_batch_fail(
									string.format("select_running_job.sh of group %d failed (exit %d)", g, code)
								)
							end
							return
						end
						vim.notify(string.format("select_running_job.sh of group %d finished", g))
						if index < #batch_entries then
							run_batch_sequence(
								template_path,
								output_path,
								batch_entries,
								index + 1,
								keys_order,
								seen_servers
							)
						end
					end)
				end,
			})
			if select_job > 0 then
				_G.pkq_batch_running = false
			end
			vim.cmd("tabnew " .. vim.fn.fnameescape(select_log_file))
			-- keep the buffer handle so it can be closed once the monitor log opens
			local select_buf = vim.api.nvim_get_current_buf()
			ToggleAutoRefresh()
			-- <leader>k in the select_running_job tab kills the job; detach=true made it a process group leader and exec
			-- left no bash -c wrapper, so signalling -pid hits select_running_job.sh (its trap cleans up) and the
			-- command it is waiting on, and on_exit fires only once the trap's cleanup has finished
			vim.keymap.set("n", "<leader>k", function()
				local ok, pid = pcall(vim.fn.jobpid, select_job)
				if not ok then
					vim.notify("select_running_job.sh is not running", vim.log.levels.WARN)
					return
				end
				killed_by_user = true
				vim.loop.kill(-pid, "sigusr1")
				vim.notify(string.format("Killing select_running_job.sh of group %d", g), vim.log.levels.WARN)
			end, { buffer = select_buf, desc = "Kill select_running_job.sh" })
			local select_done_file = select_log_file .. "_done"
			done_timer:start(
				5000,
				2000,
				batch_timer_cb(done_timer, function()
					if vim.fn.filereadable(select_done_file) ~= 1 then
						return
					end
					local extract_line = nil
					for _, l in ipairs(vim.fn.readfile(select_done_file)) do
						l = vim.trim(l)
						if l ~= "" then
							extract_line = l
							break
						end
					end
					-- file may be created before its content is written, retry next tick
					if not extract_line then
						return
					end
					done_timer:stop()
					done_timer:close()
					local monitor_log = log_dir .. "/" .. extract_line .. "/nohup_monitor.log"
					vim.cmd("tabnew " .. vim.fn.fnameescape(monitor_log))
					ToggleAutoRefresh()
					-- close the select_running_job tab opened at group completion
					-- deleting the buffer closes its windows (and so its tab), and stops its auto-refresh
					if vim.api.nvim_buf_is_valid(select_buf) then
						vim.api.nvim_buf_delete(select_buf, { force = true })
					end
					mark_group_done()
				end)
			)
		end

		-- group end: start its selection now; select_running_job.sh waits for the jobs file and rereads it,
		-- so it picks up the group's jobs as they are recorded
		start_group_selection(group_num, log_dir .. "/remote_job_idgroup" .. group_num .. ".txt")
	end

	local server_name = entry.overrides["PKQ_SERVER_NAME"]
	local is_first_server = server_name == nil or not seen_servers[server_name]
	if server_name then
		seen_servers[server_name] = true
	end
	if index > 1 then
		start_run()
		return
	end

	-- commit the repos once per batch, before its first run: the runs overlap, and concurrent commits in one repo
	-- collide on git's index.lock. sync_and_commit_repo.sh writes zzzpkqoutput/<repo>/git_branch.txt, read by every
	-- meta_script.sh to rsync the repo to its server
	local sync_script = pkqMacHome .. "/project/common_tools/sync_and_commit_repo.sh"
	local sync_log = log_dir .. "/sync_and_commit.log"
	local sync_cmd = {}
	for _, repo in ipairs({ "common_tools", dir_name }) do
		sync_cmd[#sync_cmd + 1] = "bash " .. vim.fn.shellescape(sync_script) .. " " .. vim.fn.shellescape(repo)
	end
	vim.notify("Batch: committing common_tools and " .. dir_name)
	vim.fn.jobstart(
		{ "bash", "-c", table.concat(sync_cmd, " && ") .. " >" .. vim.fn.shellescape(sync_log) .. " 2>&1" },
		{
			on_exit = function(_, code)
				vim.schedule(function()
					if code ~= 0 then
						pkq_batch_fail(
							string.format("sync_and_commit_repo.sh failed (exit %d), see %s", code, sync_log)
						)
						return
					end
					start_run()
				end)
			end,
		}
	)

	-- if not is_first_server then
	-- 	start_run()
	-- 	return
	-- end

	-- 	local cmd_no_date = "bash "
	-- 		.. pkqMacHome
	-- 		.. "/project/common_tools/meta_script.sh "
	-- 		.. vim.fn.shellescape(output_path)
	-- 		.. " "
	-- 		.. tmpdate
	-- 		.. " fileupload"
	-- 	local mark_dir = vim.fn.fnamemodify(log_file, ":h")
	-- 	local markfile = mark_dir .. "/_cmd_done"
	-- 	local markfile_fail = mark_dir .. "/_cmd_fail"
	-- 	local terminal_cmd = cmd_no_date
	-- 		.. " && touch "
	-- 		.. vim.fn.shellescape(markfile)
	-- 		.. " || touch "
	-- 		.. vim.fn.shellescape(markfile_fail)
	-- 	local as_escaped = terminal_cmd:gsub("\\", "\\\\"):gsub('"', '\\"')
	-- 	local as_fmt = as_escaped:gsub("%%", "%%%%")
	-- 	local applescript = string.format(
	-- 		[[tell application "Terminal"
	-- 	set didRun to false
	-- 	if (count of windows) > 0 then
	-- 		repeat with w in windows
	-- 			repeat with t in tabs of w
	-- 				if busy of t is false then
	-- 					do script "%s" in t
	-- 					set didRun to true
	-- 					exit repeat
	-- 				end if
	-- 			end repeat
	-- 			if didRun then exit repeat
	-- 		end repeat
	-- 	end if
	-- 	if not didRun then
	-- 		do script "%s"
	-- 	end if
	-- end tell]],
	-- 		as_fmt,
	-- 		as_fmt
	-- 	)
	-- 	vim.fn.jobstart({ "osascript", "-e", applescript }, { detach = true })
	--
	-- 	local show_prompt = function()
	-- 		local prompt_lines = {
	-- 			"",
	-- 			string.format("  Batch [%d/%d]", index, #batch_entries),
	-- 			"",
	-- 			"  " .. entry.raw,
	-- 			"",
	-- 			"  Command: " .. full_cmd,
	-- 			"",
	-- 			"  Enter = run,  Esc = cancel",
	-- 		}
	--
	-- 		local pbuf = vim.api.nvim_create_buf(false, true)
	-- 		vim.api.nvim_buf_set_lines(pbuf, 0, -1, false, prompt_lines)
	-- 		vim.api.nvim_set_option_value("modifiable", false, { buf = pbuf })
	-- 		vim.api.nvim_set_option_value("bufhidden", "wipe", { buf = pbuf })
	--
	-- 		local width = 0
	-- 		for _, l in ipairs(prompt_lines) do
	-- 			if #l > width then
	-- 				width = #l
	-- 			end
	-- 		end
	-- 		width = math.min(math.max(width + 4, 40), vim.o.columns - 4)
	-- 		local height = math.min(#prompt_lines, vim.o.lines - 6)
	--
	-- 		local pwin = vim.api.nvim_open_win(pbuf, true, {
	-- 			relative = "editor",
	-- 			row = math.floor((vim.o.lines - height) / 2),
	-- 			col = math.floor((vim.o.columns - width) / 2),
	-- 			width = width,
	-- 			height = height,
	-- 			style = "minimal",
	-- 			border = "rounded",
	-- 			title = string.format(" Batch [%d/%d] ", index, #batch_entries),
	-- 			title_pos = "center",
	-- 		})
	--
	-- 		local cancelled = false
	--
	-- 		local function close_prompt()
	-- 			if not cancelled then
	-- 				cancelled = true
	-- 				if vim.api.nvim_win_is_valid(pwin) then
	-- 					vim.api.nvim_win_close(pwin, true)
	-- 				end
	-- 			end
	-- 		end
	--
	-- 		vim.keymap.set("n", "<CR>", function()
	-- 			close_prompt()
	-- 			start_run()
	-- 		end, { buffer = pbuf, nowait = true })
	--
	-- 		vim.keymap.set("n", "<Esc>", function()
	-- 			close_prompt()
	-- 			vim.notify("Batch cancelled")
	-- 		end, { buffer = pbuf, nowait = true })
	-- 	end
	--
	-- 	local poll_timer = vim.uv.new_timer()
	-- 	poll_timer:start(
	-- 		500,
	-- 		500,
	-- 		vim.schedule_wrap(function()
	-- 			if vim.fn.filereadable(markfile) == 1 then
	-- 				poll_timer:stop()
	-- 				poll_timer:close()
	-- 				os.remove(markfile)
	-- 				show_prompt()
	-- 			elseif vim.fn.filereadable(markfile_fail) == 1 then
	-- 				poll_timer:stop()
	-- 				poll_timer:close()
	-- 				os.remove(markfile_fail)
	-- 				vim.notify(
	-- 					string.format("meta_script.sh failed for batch [%d/%d], aborting", index, #batch_entries),
	-- 					vim.log.levels.ERROR
	-- 				)
	-- 			end
	-- 		end)
	-- 	)
end

-- on startup, reopen the output of every select_running_job.sh left running by a previous nvim (it was started
-- detached, so it is the leader of its own process group) and map <leader>k there to kill that group
local function reattach_select_running_jobs()
	local ps = vim.fn.systemlist({ "ps", "-axo", "pid=,pgid=,command=" })
	if vim.v.shell_error ~= 0 then
		return
	end
	local found_select = false
	local function open_in_tab(path)
		local cur = vim.api.nvim_get_current_buf()
		if vim.api.nvim_buf_get_name(cur) == "" and not vim.bo[cur].modified and vim.fn.line("$") == 1 then
			vim.cmd("edit " .. vim.fn.fnameescape(path))
		else
			vim.cmd("tabnew " .. vim.fn.fnameescape(path))
		end
		ToggleAutoRefresh()
	end
	for _, line in ipairs(ps) do
		local pid, pgid, jobs_file, group =
			line:match("^%s*(%d+)%s+(%d+)%s+bash%s+%S*/select_running_job%.sh%s+(%S+)%s+%S+%s+(group%d+)%s*$")
		-- subshells of the script show the same command line; only the group leader is the script itself
		if pid and pid == pgid then
			found_select = true
			pid = tonumber(pid)
			local select_log_file = vim.fn.fnamemodify(jobs_file, ":h") .. "/select_running_job/" .. group
			open_in_tab(select_log_file)
			local select_buf = vim.api.nvim_get_current_buf()
			vim.keymap.set("n", "<leader>k", function()
				if not vim.loop.kill(pid, 0) then
					vim.notify("select_running_job.sh is not running", vim.log.levels.WARN)
					return
				end
				vim.loop.kill(-pid, "sigusr1")
				vim.notify("Killing select_running_job.sh of " .. group, vim.log.levels.WARN)
			end, { buffer = select_buf, desc = "Kill select_running_job.sh" })
			vim.notify("Reattached to running select_running_job.sh of " .. group .. " (" .. jobs_file .. ")")
		end
	end
	if found_select then
		return
	end
	-- no select_running_job.sh left: reopen nohup_monitor.log of every running remote_monitor.sh, whose
	-- second-to-last argument is the run's local log dir
	local monitor_prefix = "bash " .. pkqMacHome .. "/project/common_tools/remote_monitor.sh "
	local opened = {}
	for _, line in ipairs(ps) do
		local command = line:match("^%s*%d+%s+%d+%s+(.*)$")
		if command and vim.startswith(command, monitor_prefix) then
			local args = vim.split(vim.trim(command), "%s+")
			local log_dir = args[#args - 1]
			-- subshells of the script show the same command line
			if log_dir and not opened[log_dir] then
				opened[log_dir] = true
				open_in_tab(log_dir .. "/nohup_monitor.log")
				vim.notify("Reattached to running remote_monitor.sh (" .. log_dir .. ")")
			end
		end
	end
end

vim.api.nvim_create_autocmd("VimEnter", {
	once = true,
	callback = function()
		vim.schedule(reattach_select_running_jobs)
	end,
})

vim.keymap.set("n", "fr", function()
	local filepath = vim.fn.expand("%:p")
	if filepath == "" then
		vim.notify("No file to run", vim.log.levels.WARN)
		return
	end

	local dir = vim.fn.fnamemodify(filepath, ":h")
	local template_path, output_path, batch_file

	if not filepath:match("/pkq_configs/remote[^/]*%/pkqbatch[^/]*%.sh$") then
		vim.notify("must be pressed on a pkqbatch*.sh", vim.log.levels.ERROR)
		return
	end

	template_path = dir .. "/template.sh"
	-- one config per run, local_<tmpdate>.sh: runs of a group overlap, so they must not share one file
	output_path = dir .. "/remote_tmps/local_%s.sh"
	batch_file = filepath

	vim.fn.mkdir(vim.fn.fnamemodify(output_path, ":h"), "p")

	local entries, parse_err, keys_order = parse_batch_file(batch_file)
	if not entries then
		vim.notify(parse_err or "Cannot read batch file", vim.log.levels.ERROR)
		return
	end

	if #entries == 0 then
		vim.notify("Batch file is empty (no valid entries)", vim.log.levels.WARN)
		return
	end

	-- running until a run fails or the last group's monitor log opens
	pkq_batch_start()
	run_batch_sequence(template_path, output_path, entries, 1, keys_order)
end, { noremap = true, silent = true, desc = "Run meta_script from template + .batch file" })

local function f10_run_lines(lines)
	local filepath = vim.fn.expand("%:p")
	local prefix = pkqMacHome .. "/project/"
	local rel = filepath ~= "" and filepath:sub(#prefix + 1) or ""
	local dir_name = rel:match("^([^/]+)") or "misc"

	local log_dir = prefix .. "zzzpkqoutput/" .. dir_name
	local tmp_dir = log_dir .. "/pkqtmptmp"
	vim.fn.mkdir(tmp_dir, "p")
	local timestamp = os.date("%Y%m%d%H%M%S")

	local tmp_file = tmp_dir .. "/" .. timestamp .. "_sel.sh"
	local f = io.open(tmp_file, "w")
	if f then
		f:write(table.concat(lines, "\n") .. "\n")
		f:close()
	end

	local log_file = tmp_dir .. "/" .. timestamp .. "_sel.log"
	local lf = io.open(log_file, "w")
	if lf then
		lf:close()
	end

	local bg_cmd = "bash "
		.. vim.fn.shellescape(tmp_file)
		.. " > "
		.. vim.fn.shellescape(log_file)
		.. " 2>&1 && echo 'done'"
	vim.fn.setreg("+", "bash " .. tmp_file)
	vim.cmd("tabnew " .. vim.fn.fnameescape(log_file))
	ToggleAutoRefresh()
	local log_buf = vim.api.nvim_get_current_buf()
	vim.fn.jobstart({ "bash", "-c", bg_cmd }, {
		on_exit = function(_, code)
			vim.schedule(function()
				if vim.api.nvim_buf_is_valid(log_buf) then
					vim.api.nvim_buf_call(log_buf, function()
						vim.cmd("edit")
					end)
				end
				if code == 0 then
					vim.notify("Selection script finished (exit 0)")
				else
					vim.notify("Selection script exited with code " .. code, vim.log.levels.ERROR)
				end
			end)
		end,
	})
	vim.notify("Running selection in background: " .. tmp_file)
end

vim.keymap.set("n", "<F10>", function()
	local lines = { vim.fn.getline(".") }
	f10_run_lines(lines)
end, { noremap = true, silent = true, desc = "Run current line as bash script in background" })

vim.keymap.set("v", "<F10>", function()
	local start_line = vim.fn.line("v")
	local end_line = vim.fn.line(".")
	if start_line > end_line then
		start_line, end_line = end_line, start_line
	end
	local lines = vim.fn.getline(start_line, end_line)
	f10_run_lines(lines)
end, { noremap = true, silent = true, desc = "Run visual selection as bash script in background" })

-- vim.defer_fn(function()
-- 	vim.fn.system({ "/Applications/Hammerspoon.app/Contents/Frameworks/hs/hs", "-c", "hs.reload()" })
-- end, 500)

local function get_or_create_terminal()
	for _, buf in ipairs(vim.api.nvim_list_bufs()) do
		if vim.api.nvim_buf_is_loaded(buf) and vim.bo[buf].buftype == "terminal" then
			local chan = vim.bo[buf].channel
			if chan and chan > 0 then
				return buf, chan
			end
		end
	end
	local cur_tab = vim.api.nvim_get_current_tabpage()
	vim.cmd("tabnew | terminal")
	local buf = vim.api.nvim_get_current_buf()
	local chan = vim.bo[buf].channel
	return buf, chan
end

local function send_to_terminal(text)
	local buf, chan = get_or_create_terminal()
	if not chan or chan <= 0 then
		vim.notify("No terminal channel", vim.log.levels.ERROR)
		return
	end
	vim.fn.chansend(chan, text .. "\n")
	for _, tab in ipairs(vim.api.nvim_list_tabpages()) do
		for _, win in ipairs(vim.api.nvim_tabpage_list_wins(tab)) do
			if vim.api.nvim_win_get_buf(win) == buf then
				vim.api.nvim_set_current_tabpage(tab)
				vim.api.nvim_set_current_win(win)
				return
			end
		end
	end
	vim.cmd("tabnew")
	vim.api.nvim_win_set_buf(0, buf)
end

vim.keymap.set("n", "<leader>r", function()
	send_to_terminal(vim.fn.getline("."))
end, { noremap = true, silent = true, desc = "Run current line in terminal" })

vim.keymap.set("v", "<leader>r", function()
	vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes("<Esc>", true, false, true), "n", true)
	vim.schedule(function()
		local start_line = vim.fn.line("'<")
		local end_line = vim.fn.line("'>")
		local lines = vim.fn.getline(start_line, end_line)
		send_to_terminal(table.concat(lines, "\n"))
	end)
end, { noremap = true, silent = true, desc = "Run selected lines in terminal" })

vim.keymap.set({ "n", "v" }, "<F12>", function()
	local mode = vim.fn.mode()
	if mode == "v" or mode == "V" or mode == "\22" then
		vim.cmd([[execute "normal! Vy"]])
		local text = vim.fn.getreg('"'):match("^%s*(.-)%s*$")
		if text == "" then
			vim.notify("Empty selection", vim.log.levels.WARN)
			return
		end
		run_in_terminal_app(text, "terminal")
	else
		vim.cmd("normal! yy")
		local line = vim.api.nvim_get_current_line():match("^%s*(.-)%s*$")
		if line == "" then
			vim.notify("Empty line", vim.log.levels.WARN)
			return
		end
		run_in_terminal_app(line, "terminal")
	end
end, { noremap = true, silent = true, desc = "Run current/selected lines in Terminal.app" })

-- brew install --cask font-jetbrains-mono-nerd-font
-- terminal should also use JetBrainsMono Nerd Font (or JetBrainsMono NF)
