local M = {}

--- Project root for the current buffer (CMake, git, Rust, Python).
function M.root(bufnr)
	bufnr = bufnr or 0
	local name = vim.api.nvim_buf_get_name(bufnr)
	local start = name ~= "" and vim.fs.dirname(name) or nil
	return vim.fs.root(start or 0, {
		"CMakeLists.txt",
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

--- Resolve a Python interpreter (venv-aware).
function M.python()
	local venv = os.getenv("VIRTUAL_ENV")
	if venv and venv ~= "" then
		local py = venv .. "/bin/python"
		if vim.fn.executable(py) == 1 then
			return py
		end
	end

	local function from_dir(dir)
		if not dir then
			return nil
		end
		local found = vim.fs.find(".venv", { path = dir, upward = true, type = "directory" })
		if found[1] then
			local py = found[1] .. "/bin/python"
			if vim.fn.executable(py) == 1 then
				return py
			end
		end
	end

	local buf = vim.api.nvim_buf_get_name(0)
	if buf ~= "" then
		local py = from_dir(vim.fs.dirname(buf))
		if py then
			return py
		end
	end

	return from_dir(vim.fn.getcwd()) or "python3"
end

--- Put compiler output in the quickfix list (parsed with 'errorformat').
local function to_quickfix(title, output)
	local lines = vim.split(output, "\n", { trimempty = true })
	vim.fn.setqflist({}, " ", { title = title, lines = lines, efm = vim.o.errorformat })
end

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
		to_quickfix("CMake " .. step, (res.stdout or "") .. (res.stderr or ""))
		vim.notify("CMake " .. step .. " failed (see quickfix)", vim.log.levels.ERROR)
		vim.cmd("copen")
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
			to_quickfix("CMake build", (res.stdout or "") .. (res.stderr or ""))
			vim.notify("CMake: build OK")
			if on_success then
				on_success()
			end
		end))
	end))
	return true
end

local last_program

--- Pick the program to debug: last choice, the current file's binary
--- (main.c -> ./main), build/<project>, build/{app,main,a.out}; else ask.
function M.debug_program(root)
	root = root or M.root()
	local candidates = {}
	if last_program and vim.startswith(last_program, root) then
		table.insert(candidates, last_program)
	end
	local file = vim.api.nvim_buf_get_name(0)
	if file ~= "" then
		table.insert(candidates, vim.fn.fnamemodify(file, ":p:r"))
	end
	for _, name in ipairs({ vim.fs.basename(root), "app", "main", "a.out" }) do
		table.insert(candidates, root .. "/build/" .. name)
	end
	table.insert(candidates, root .. "/a.out")

	for _, path in ipairs(candidates) do
		if vim.fn.executable(path) == 1 and vim.fn.isdirectory(path) == 0 then
			last_program = path
			return path
		end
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
