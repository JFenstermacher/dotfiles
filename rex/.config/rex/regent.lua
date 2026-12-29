-- Regent for Rex actions: runs the Go `regent` CLI, which talks to the Regent
-- daemon. There is no generated Lua client any more.
local M = {}

-- The cwd of the focused block.
function M.block_cwd(ctx)
	local block_id = ctx.block_id
	if not block_id and ctx.session_id then
		local view = rex.session.view()
		if view and view.active_window_id then
			for _, win in ipairs(view.windows or {}) do
				if win.window_id == view.active_window_id then
					block_id = win.focused_block_id
					break
				end
			end
		end
	end
	if not block_id then
		return nil
	end

	local proc = rex.block.call("com.superlogical.terminal", "process", { block_id = block_id })
	if not proc then
		return nil
	end
	if proc.foreground and proc.foreground.cwd and proc.foreground.cwd ~= "" then
		return proc.foreground.cwd
	end
	for _, ancestor in ipairs(proc.ancestors or {}) do
		if ancestor.cwd and ancestor.cwd ~= "" then
			return ancestor.cwd
		end
	end
	if proc.child and proc.child.cwd and proc.child.cwd ~= "" then
		return proc.child.cwd
	end
	return nil
end

function M.login_path()
	if rex.exec and type(rex.exec.login_path) == "function" then
		local ok, path = pcall(rex.exec.login_path)
		if ok and type(path) == "string" and path ~= "" then
			return path
		end
	end
	return os.getenv("PATH") or "/usr/bin:/bin"
end

-- Rex actions inherit neither the shell's mise shims nor the Rex CLI directory.
local function regent_path()
	local data_home = os.getenv("MISE_DATA_DIR")
	if not data_home or data_home == "" then
		local xdg = os.getenv("XDG_DATA_HOME")
		if not xdg or xdg == "" then
			xdg = os.getenv("HOME") .. "/.local/share"
		end
		data_home = xdg .. "/mise"
	end
	local path = data_home .. "/shims:" .. M.login_path()
	local rex_bin = os.getenv("REX_BIN_DIR")
	if not rex_bin or rex_bin == "" then
		local bundled = os.getenv("HOME")
			.. "/Library/Application Support/com.superlogical.rex/RexServer/Versions/Current/Rex Server.app/Contents/MacOS"
		local cli = io.open(bundled .. "/rex", "r")
		if cli then
			cli:close()
			rex_bin = bundled
		end
	end
	if rex_bin and rex_bin ~= "" then
		path = rex_bin .. ":" .. path
	end
	return path
end

-- The first regent command starts the daemon, which keeps that command's
-- environment; the hub's daemon needs the tracker token from it. Rex's server
-- (a launchd or systemd service) never reads the shell's startup files, so when
-- the token is missing here, load the machine-local files that .zshrc sources
-- ($HOME/.personal/zsh, where the token is exported) before running regent.
local PERSONAL_ENV = [[for f in "$HOME"/.personal/zsh/*(N.); do source "$f"; done >/dev/null 2>&1; exec "$@"]]

local function env_prefix()
	local token = os.getenv("REGENT_TRACKER_SKULD_TOKEN")
	if token and token ~= "" then
		return {}
	end
	return { "zsh", "-c", PERSONAL_ENV, "regent-env" }
end

-- Runs `regent <argv>` with `stdin` (a string, or nil for none) and returns its
-- stdout. Raises regent's stderr when it fails. REX_SESSION and REX_BLOCK are
-- removed so a message is sent as the owner, not as the focused session.
-- `opts` may supply `cwd` (runs it there, for commands whose default is "the
-- checkout you run in") and/or `session` (sets REX_SESSION for context-aware
-- commands like `regent architect`).
function M.run(argv, stdin, opts)
	local args = env_prefix()
	local cwd = opts and opts.cwd
	if cwd and cwd ~= "" then
		for _, arg in ipairs({ "/bin/sh", "-c", 'cd "$1" && shift && exec "$@"', "regent-cwd", cwd }) do
			args[#args + 1] = arg
		end
	end
	for _, arg in ipairs({ "env", "-u", "REX_SESSION", "-u", "REX_BLOCK", "PATH=" .. regent_path() }) do
		args[#args + 1] = arg
	end
	if opts and opts.session and opts.session ~= "" then
		args[#args + 1] = "REX_SESSION=" .. opts.session
	end
	args[#args + 1] = "regent"
	for _, arg in ipairs(argv) do
		args[#args + 1] = arg
	end
	local h, err = rex.exec.start(args, { stdin = true })
	if not h then
		error(tostring(err), 0)
	end
	if stdin and stdin ~= "" then
		h:write(stdin)
	end
	h:close_stdin()
	local res, wait_err = h:wait()
	if type(res) ~= "table" then
		error(tostring(wait_err or "regent did not run"), 0)
	end
	local ok = res.ok
	if ok == nil then
		ok = (res.code or res.exit_code or res.status) == 0
	end
	if not ok then
		local message = (res.stderr or ""):match("^%s*(.-)%s*$")
		error(message ~= "" and message or "regent failed", 0)
	end
	return res.stdout or ""
end

-- `--client <id>` for the app client an action runs in, so Regent switches that one.
function M.client_args(ctx)
	if ctx and ctx.client_id then
		return { "--client", ctx.client_id }
	end
	return {}
end

return M
