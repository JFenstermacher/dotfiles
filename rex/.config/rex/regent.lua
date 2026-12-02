-- Regent for Rex actions: environment repair and the transport for the
-- generated client (regent_v1_client.lua, installed by `regent rex-plugin install`).
--
-- The client is generated on each machine and not committed. When it is missing,
-- this module still loads (block_cwd keeps working for other actions), M.missing
-- explains what to do, and the Regent actions raise that message when run.
local has_client, regent_v1 = pcall(require, "regent_v1_client")

local M = {}
if has_client then
	M.v1 = regent_v1
else
	M.missing = "Regent's Rex client is not installed (regent_v1_client.lua could not be loaded). "
		.. "Run `regent rex-plugin install`, then `rex config reload`."
	rex.log("regent: " .. M.missing .. " Load error: " .. tostring(regent_v1):match("[^\n]*"))
end

-- Unchanged from the previous regent.lua: the cwd of the focused block.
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
	local path = data_home .. "/shims:" .. (os.getenv("PATH") or "/usr/bin:/bin")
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

-- Normalizes a finished command to what the client expects: { ok, stdout, stderr }.
-- h:wait() returns { ok, code, stdout, stderr } (checked with `rex do`).
local function exec_result(res, err)
	if type(res) ~= "table" then
		return nil, tostring(err or "regent did not run")
	end
	local ok = res.ok
	if ok == nil then
		local code = res.code or res.exit_code or res.status
		ok = code == 0
	end
	return { ok = ok == true, stdout = res.stdout or "", stderr = res.stderr or "" }
end

-- The client's transport: runs `regent <argv>` with the request JSON on stdin,
-- with the variables in `unset` removed from its environment.
local function exec(argv, stdin, unset)
	local args = { "env" }
	for _, name in ipairs(unset or {}) do
		args[#args + 1] = "-u"
		args[#args + 1] = name
	end
	args[#args + 1] = "PATH=" .. regent_path()
	args[#args + 1] = "regent"
	for _, arg in ipairs(argv) do
		args[#args + 1] = arg
	end
	-- rex.exec has no stdin; rex.exec.start does, with stdin = true.
	local h, err = rex.exec.start(args, { stdin = true })
	if not h then
		return nil, tostring(err)
	end
	local written, write_err = pcall(function()
		local ok, e = h:write(stdin)
		if ok == nil and e ~= nil then
			error(e, 0)
		end
		h:close_stdin()
	end)
	if not written then
		return nil, "cannot send the request to regent: " .. tostring(write_err)
	end
	return exec_result(h:wait())
end

local function on_warning(warning, method)
	print("regent: " .. method .. ": " .. tostring(warning.message))
end

if has_client then
	M.client = regent_v1.new({ exec = exec, on_warning = on_warning })
	-- Calls made as the owner rather than as the session the action runs in:
	-- without REX_SESSION and REX_BLOCK (and with no currentSessionId in the
	-- request), Regent sees a sender in neither a project nor a branch session,
	-- so a project request is labelled from=owner.
	M.owner_client = regent_v1.new({
		exec = function(argv, stdin)
			return exec(argv, stdin, { "REX_SESSION", "REX_BLOCK" })
		end,
		on_warning = on_warning,
	})
end

-- The RexTarget of an action: its app client and the session it shows.
function M.target(ctx)
	if not ctx.client_id then
		error("Regent actions require a client", 0)
	end
	return { clientId = ctx.client_id, currentSessionId = ctx.session_id }
end

return M
