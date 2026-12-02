--- Build in the background (errors -> quickfix) and run in the tmux pane next
--- to Neovim, so interactive programs (scanf/cin/stdin) get a real terminal.
---
---   <leader>m   build only
---   <leader>rr  build, then run in the tmux pane
---   <leader>ra  same, but ask for program arguments (remembered)
---   <leader>rt  run the tests for this project/file in the tmux pane
---   :RunPane [target]  pick the pane to run in (e.g. :RunPane 2.1); no arg = show
---   :Sanitize          toggle -fsanitize=address,undefined for single-file C/C++
local project = require("nulldebaser.project")

local M = {}

if vim.g.nulldebaser_sanitize == nil then
	vim.g.nulldebaser_sanitize = true
end

local function notify(msg, level)
	vim.notify(msg, level, { title = "runner" })
end

--------------------------------------------------
-- What to build / run for the current buffer
--------------------------------------------------

--- Flags for a single C/C++ file: nearest compile_flags.txt (the same file
--- clangd reads, see :CFlags), else sensible learning defaults.
local function single_file_flags(file, ft)
	local found = vim.fs.find("compile_flags.txt", {
		path = vim.fs.dirname(file),
		upward = true,
		stop = vim.uv.os_homedir(),
	})[1]
	local flags
	if found then
		flags = vim.tbl_filter(function(l)
			return vim.trim(l) ~= ""
		end, vim.fn.readfile(found))
	else
		flags = { ft == "c" and "-std=c17" or "-std=c++20", "-Wall", "-Wextra", "-Wpedantic", "-g" }
	end
	if vim.g.nulldebaser_sanitize then
		vim.list_extend(flags, { "-fsanitize=address,undefined", "-fno-omit-frame-pointer" })
	end
	return flags
end

--- Describe how to build and run the current buffer:
--- { name, cwd, build = argv|nil, cmake = root|nil, run = shell string|fn->string|nil }
local function target()
	local ft = vim.bo.filetype
	local file = vim.api.nvim_buf_get_name(0)
	if file == "" then
		return nil, "buffer has no file"
	end
	local dir = vim.fs.dirname(file)
	local stem = vim.fn.fnamemodify(file, ":t:r")

	if ft == "rust" then
		local root = vim.fs.root(0, "Cargo.toml")
		if root then
			return {
				name = "cargo",
				cwd = root,
				build = { "cargo", "build", "--message-format=short" },
				run = "cargo run -q",
				test = "cargo test",
			}
		end
		return {
			name = "rustc",
			cwd = dir,
			build = { "rustc", "--error-format=short", "-g", file, "-o", dir .. "/" .. stem },
			run = "./" .. stem,
		}
	end

	if ft == "c" or ft == "cpp" then
		local cmake_root = project.cmake_root(0)
		if cmake_root then
			return {
				name = "cmake",
				cwd = cmake_root,
				cmake = cmake_root,
				test = "ctest --test-dir build --output-on-failure",
				run = function()
					return project.find_program(cmake_root)
				end,
			}
		end
		local make_root = vim.fs.root(0, { "Makefile", "makefile", "GNUmakefile" })
		if make_root then
			return {
				name = "make",
				cwd = make_root,
				build = { "make", "-j" },
				test = "make test",
				run = function()
					return project.find_program(make_root)
				end,
			}
		end
		local cc = ft == "c" and "gcc" or "g++"
		local argv = { cc }
		vim.list_extend(argv, single_file_flags(file, ft))
		vim.list_extend(argv, { file, "-o", dir .. "/" .. stem })
		if ft == "c" then
			table.insert(argv, "-lm") -- math.h needs libm
		end
		return { name = cc, cwd = dir, build = argv, run = "./" .. stem }
	end

	local qfile = vim.fn.shellescape(file)

	if ft == "python" then
		return {
			name = "python",
			cwd = dir,
			run = project.python() .. " " .. qfile,
			-- pytest from the project root (needs `pip install pytest` in the venv)
			test_cwd = project.root(),
			test = project.python() .. " -m pytest " .. qfile,
		}
	end

	if ft == "javascript" or ft == "typescript" then
		-- Node 22.18+ runs .ts directly (type stripping), so both use node.
		local pkg = vim.fs.root(0, "package.json")
		return {
			name = "node",
			cwd = dir,
			run = "node " .. qfile,
			test_cwd = pkg or dir,
			test = pkg and "npm test" or ("node --test " .. qfile),
		}
	end

	if ft == "sh" or ft == "bash" or ft == "zsh" then
		return { name = ft, cwd = dir, run = (ft == "zsh" and "zsh " or "bash ") .. qfile }
	end

	if ft == "lua" then
		-- nvim -l runs plain Lua with the vim.* API available.
		return { name = "lua", cwd = dir, run = "nvim -l " .. qfile }
	end

	if ft == "html" then
		return { name = "html", cwd = dir, run = "xdg-open " .. qfile .. " >/dev/null 2>&1" }
	end

	if ft == "tex" then
		return { name = "vimtex", cwd = dir, vimcmd = "VimtexCompile" }
	end

	return nil, "no runner for filetype '" .. ft .. "'"
end

--------------------------------------------------
-- Build (async, quickfix)
--------------------------------------------------

local function build(t, on_success)
	vim.cmd("silent! wall")
	if t.cmake then
		return project.cmake_build(t.cmake, on_success)
	end
	if not t.build then
		return on_success and on_success()
	end
	notify(t.name .. ": building…")
	vim.system(t.build, { cwd = t.cwd, text = true }, vim.schedule_wrap(function(res)
		local n = project.to_quickfix(t.name, (res.stdout or "") .. (res.stderr or ""), t.cwd)
		if res.code ~= 0 then
			notify(t.name .. ": build failed (see quickfix)", vim.log.levels.ERROR)
			vim.cmd("copen | wincmd p") -- keep cursor in code; <C-k>/<C-j> walk errors
			return
		end
		notify(t.name .. ": build OK" .. (n > 0 and (" (" .. n .. " warnings, see quickfix)") or ""))
		if on_success then
			on_success()
		end
	end))
end

--------------------------------------------------
-- tmux pane
--------------------------------------------------

local pane -- tmux pane id (%N) we run in; stable even if panes move

local function tmux(args)
	local res = vim.system(vim.list_extend({ "tmux" }, args), { text = true }):wait()
	return res.code == 0, vim.trim(res.stdout or "")
end

local function pane_exists(id)
	local ok, out = tmux({ "display-message", "-p", "-t", id, "#{pane_id}" })
	return ok and out ~= "" and out
end

--- The pane to run in: the one chosen before, else the previously active
--- pane in this window, else any other pane here, else a new split on the right.
local function run_pane(cwd)
	if pane and pane_exists(pane) then
		return pane
	end
	local me = os.getenv("TMUX_PANE")
	local _, list = tmux({ "list-panes", "-t", me, "-F", "#{pane_id}" })
	local others = vim.tbl_filter(function(id)
		return id ~= me
	end, vim.split(list, "\n", { trimempty = true }))
	if #others > 0 then
		local last = pane_exists("{last}")
		pane = (last and last ~= me and vim.tbl_contains(others, last)) and last or others[1]
		return pane
	end
	local ok, id = tmux({ "split-window", "-h", "-d", "-l", "40%", "-c", cwd, "-t", me, "-P", "-F", "#{pane_id}" })
	if ok then
		pane = id
		return pane
	end
end

local function send(cwd, cmd)
	local line = "clear; cd " .. vim.fn.shellescape(cwd) .. " && " .. cmd
	if not os.getenv("TMUX") then
		-- Not inside tmux: fall back to a terminal split.
		vim.cmd("botright 15split")
		vim.cmd.terminal(line)
		return
	end
	local id = run_pane(cwd)
	if not id then
		return notify("could not find or create a tmux pane", vim.log.levels.ERROR)
	end
	local _, in_mode = tmux({ "display-message", "-p", "-t", id, "#{pane_in_mode}" })
	if in_mode == "1" then
		tmux({ "send-keys", "-t", id, "-X", "cancel" }) -- leave copy mode
	end
	tmux({ "send-keys", "-t", id, "-l", line })
	tmux({ "send-keys", "-t", id, "Enter" })
end

--------------------------------------------------
-- Public API
--------------------------------------------------

--- Send a shell command to the run pane (used by rustaceanvim's executor too).
M.send = send

function M.build()
	local t, err = target()
	if not t then
		return notify(err, vim.log.levels.WARN)
	end
	if t.vimcmd then
		return vim.cmd(t.vimcmd)
	end
	build(t)
end

function M.test()
	local t, err = target()
	if not t then
		return notify(err, vim.log.levels.WARN)
	end
	if not t.test then
		return notify("no test command for " .. t.name, vim.log.levels.WARN)
	end
	vim.cmd("silent! wall")
	send(t.test_cwd or t.cwd, t.test)
end

local run_args = ""

function M.run(ask_args)
	local t, err = target()
	if not t then
		return notify(err, vim.log.levels.WARN)
	end
	if ask_args then
		local ok, input = pcall(vim.fn.input, "Args: ", run_args)
		if not ok then
			return
		end
		run_args = input
	end
	if t.vimcmd then
		return vim.cmd(t.vimcmd)
	end
	build(t, function()
		-- not `type(t.run) == "function" and t.run() or t.run`: when t.run() returns
		-- nil, that idiom falls through and hands back the function itself.
		local cmd = t.run
		if type(cmd) == "function" then
			cmd = cmd()
		end
		if not cmd then
			return notify(t.name .. ": built, but no program found to run", vim.log.levels.WARN)
		end
		if vim.startswith(cmd, t.cwd .. "/") then
			cmd = "./" .. cmd:sub(#t.cwd + 2)
		end
		if ask_args and run_args ~= "" then
			cmd = cmd .. (t.name == "cargo" and " -- " or " ") .. run_args
		end
		send(t.cwd, cmd)
	end)
end

function M.set_pane(target_spec)
	if not os.getenv("TMUX") then
		return notify("not inside tmux", vim.log.levels.WARN)
	end
	if not target_spec or target_spec == "" then
		return notify("running in pane: " .. (pane or "(auto: other pane in this window)"))
	end
	local id = pane_exists(target_spec)
	if not id then
		return notify("no tmux pane '" .. target_spec .. "'", vim.log.levels.ERROR)
	end
	pane = id
	notify("running in pane " .. id)
end

function M.setup()
	vim.keymap.set("n", "<leader>m", M.build, { desc = "Build (errors -> quickfix)" })
	vim.keymap.set("n", "<leader>rr", function()
		M.run(false)
	end, { desc = "Build + run in tmux pane" })
	vim.keymap.set("n", "<leader>ra", function()
		M.run(true)
	end, { desc = "Build + run with args in tmux pane" })
	vim.keymap.set("n", "<leader>rt", M.test, { desc = "Run tests in tmux pane" })

	vim.api.nvim_create_user_command("RunPane", function(o)
		M.set_pane(o.args)
	end, { nargs = "?", desc = "Set tmux pane to run in (e.g. 2.1, %5); no arg shows it" })
	vim.api.nvim_create_user_command("Sanitize", function()
		vim.g.nulldebaser_sanitize = not vim.g.nulldebaser_sanitize
		notify("single-file sanitizers " .. (vim.g.nulldebaser_sanitize and "ON" or "OFF"))
	end, { desc = "Toggle ASan/UBSan for single-file C/C++ builds" })
end

return M
