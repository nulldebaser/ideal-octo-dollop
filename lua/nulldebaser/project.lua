local M = {}

--- Top-level CMake project for a buffer: the nearest CMakeLists.txt, then keep
--- climbing while the parent directory also has one (src/CMakeLists.txt is a
--- subdirectory of the real project, not a project of its own).
function M.cmake_root(bufnr)
	local dir = vim.fs.root(bufnr or 0, "CMakeLists.txt")
	while dir do
		local parent = vim.fs.dirname(dir)
		if parent == dir or vim.fn.filereadable(parent .. "/CMakeLists.txt") == 0 then
			break
		end
		dir = parent
	end
	return dir
end

--- Project root for the current buffer (CMake, git, Rust, Python).
function M.root(bufnr)
	bufnr = bufnr or 0
	local cmake = M.cmake_root(bufnr)
	if cmake then
		return cmake
	end
	local name = vim.api.nvim_buf_get_name(bufnr)
	local start = name ~= "" and vim.fs.dirname(name) or nil
	return vim.fs.root(start or 0, {
		".git",
		"Cargo.toml",
		"pyproject.toml",
		"package.json",
	}) or vim.fn.getcwd()
end

--- Default projects directory for telescope (<leader>p).
function M.dev_dir()
	local dir = vim.g.nulldebaser_dev_dir
	if dir and dir ~= "" then
		return vim.fn.expand(dir)
	end
	return vim.fn.expand("~/dev")
end

--- Python inside a virtualenv for `dir`, or nil:
--- 1. the nearest `.venv/` folder from dir upward (the project's own venv), else
--- 2. an activated venv ($VIRTUAL_ENV), for venvs that live elsewhere.
--- Shared by pyright (plugins/lsp.lua) and the runner, so they always agree.
function M.venv_python(dir)
	if dir then
		local found = vim.fs.find(".venv", { path = dir, upward = true, type = "directory" })[1]
		if found and vim.fn.executable(found .. "/bin/python") == 1 then
			return found .. "/bin/python"
		end
	end
	local venv = os.getenv("VIRTUAL_ENV")
	if venv and venv ~= "" and vim.fn.executable(venv .. "/bin/python") == 1 then
		return venv .. "/bin/python"
	end
end

--- Python interpreter for the current buffer (venv-aware, else python3).
function M.python()
	local buf = vim.api.nvim_buf_get_name(0)
	local dir = buf ~= "" and vim.fs.dirname(buf) or vim.fn.getcwd()
	return M.venv_python(dir) or "python3"
end

--- Put compiler output in the quickfix list (parsed with 'errorformat').
--- cwd: directory the compiler ran in, so relative paths (cargo, make) resolve.
--- Returns the number of valid entries (errors/warnings with a location).
function M.to_quickfix(title, output, cwd)
	local lines = vim.split(output, "\n", { trimempty = true })
	if cwd then
		-- The global (default, gcc-style) 'errorformat' tracks directories via
		-- make-style messages. Buffer-local ones (e.g. rust's :compiler cargo) do not.
		table.insert(lines, 1, "nvim: Entering directory '" .. cwd .. "'")
	end
	vim.fn.setqflist({}, " ", { title = title, lines = lines, efm = vim.go.errorformat })
	local n = 0
	for _, item in ipairs(vim.fn.getqflist()) do
		n = n + item.valid
	end
	return n
end
local to_quickfix = M.to_quickfix

--- Configure (Debug + compile_commands.json) and build a CMake project, async.
--- Errors land in the quickfix list. on_success runs after a good build.
function M.cmake_build(root, on_success)
	root = root or M.root()
	if vim.fn.filereadable(root .. "/CMakeLists.txt") == 0 then
		vim.notify("No CMakeLists.txt found", vim.log.levels.WARN)
		return false
	end

	local build = root .. "/build"
	local configure = { "cmake", "-S", root, "-B", build, "-DCMAKE_EXPORT_COMPILE_COMMANDS=ON" }
	-- Only pick the build type on first configure, so a manual Release choice sticks.
	if vim.fn.filereadable(build .. "/CMakeCache.txt") == 0 then
		table.insert(configure, "-DCMAKE_BUILD_TYPE=Debug")
	end

	local function fail(step, res)
		to_quickfix("CMake " .. step, (res.stdout or "") .. (res.stderr or ""), root)
		vim.notify("CMake " .. step .. " failed (see quickfix)", vim.log.levels.ERROR)
		vim.cmd("copen | wincmd p") -- keep cursor in code; <C-k>/<C-j> walk errors
	end

	vim.notify("CMake: building " .. vim.fs.basename(root) .. "…")
	vim.system(configure, { text = true }, vim.schedule_wrap(function(cfg)
		if cfg.code ~= 0 then
			return fail("configure", cfg)
		end
		vim.system({ "cmake", "--build", build, "-j" }, { text = true }, vim.schedule_wrap(function(res)
			if res.code ~= 0 then
				return fail("build", res)
			end
			local n = to_quickfix("CMake build", (res.stdout or "") .. (res.stderr or ""), root)
			vim.notify("CMake: build OK" .. (n > 0 and (" (" .. n .. " warnings, see quickfix)") or ""))
			if on_success then
				on_success()
			end
		end))
	end))
	return true
end

local last_program

local function is_program(path)
	return vim.fn.executable(path) == 1 and vim.fn.isdirectory(path) == 0
end

--- True if path is a compiled program (ELF), not a script or a folder.
local function is_elf(path)
	if not is_program(path) then
		return false
	end
	local f = io.open(path, "rb")
	if not f then
		return false
	end
	local magic = f:read(4)
	f:close()
	return magic == "\127ELF"
end

--- Find a built program without prompting: the current file's binary
--- (main.c -> ./main), then build/<project>, build/{app,main,a.out},
--- then the same names in root, and finally the most recently built
--- program in build/ or root (any name, e.g. a Makefile's TARGET = program).
--- Returns nil if none exists.
function M.find_program(root)
	root = root or M.root()
	local file = vim.api.nvim_buf_get_name(0)
	if file ~= "" and is_program(vim.fn.fnamemodify(file, ":p:r")) then
		return vim.fn.fnamemodify(file, ":p:r")
	end
	local dirs = { root .. "/build", root }
	for _, dir in ipairs(dirs) do
		for _, name in ipairs({ vim.fs.basename(root), "app", "main", "a.out" }) do
			if is_program(dir .. "/" .. name) then
				return dir .. "/" .. name
			end
		end
	end
	local newest, newest_time
	for _, dir in ipairs(dirs) do
		for name, kind in vim.fs.dir(dir) do
			local path = dir .. "/" .. name
			if kind == "file" and is_elf(path) then
				local mtime = vim.uv.fs_stat(path).mtime.sec
				if not newest_time or mtime > newest_time then
					newest, newest_time = path, mtime
				end
			end
		end
	end
	return newest
end

--- Pick the program to debug: last choice, else find_program, else ask.
function M.debug_program(root)
	root = root or M.root()
	if last_program and vim.startswith(last_program, root) and is_program(last_program) then
		return last_program
	end
	local found = M.find_program(root)
	if found then
		last_program = found
		return found
	end

	local path = vim.fn.input("Path to executable: ", last_program or (root .. "/build/"), "file")
	if path == "" then
		return require("dap").ABORT
	end
	last_program = vim.fn.fnamemodify(path, ":p")
	return last_program
end

--- Write a compile_flags.txt next to the current file so clangd (and the
--- Phase 3 single-file build) use a fixed standard plus warnings and -g.
function M.write_compile_flags(std)
	local ft = vim.bo.filetype
	if ft ~= "c" and ft ~= "cpp" then
		vim.notify("CFlags: open a C or C++ file first", vim.log.levels.WARN)
		return
	end
	std = (std and std ~= "") and std or (ft == "c" and "c17" or "c++20")
	local dir = vim.fn.expand("%:p:h")
	local path = dir .. "/compile_flags.txt"
	if vim.fn.filereadable(path) == 1 then
		vim.notify("CFlags: " .. path .. " already exists", vim.log.levels.WARN)
		return
	end
	vim.fn.writefile({ "-std=" .. std, "-Wall", "-Wextra", "-Wpedantic", "-g" }, path)
	vim.notify("CFlags: wrote " .. path .. " (-std=" .. std .. ")")
	vim.cmd("lsp restart clangd")
end

return M
