local regent = require("regent")

local function with_client(ctx, argv)
	for _, arg in ipairs(regent.client_args(ctx)) do
		argv[#argv + 1] = arg
	end
	return argv
end

-- The Go Regent has no command for these; the actions stay defined so their key
-- bindings resolve and say so instead of failing to load.
local function retired(name, title)
	rex.action({
		name = name,
		title = title,
		run = function()
			error(title .. ": the Go Regent has no command for this (it was part of the TypeScript Regent)", 0)
		end,
	})
end

retired("home_session", "Go to Home Session")
retired("toggle_terminal", "Toggle Terminal Split")
retired("toggle_code_pane", "Toggle Code Pane")

-- `regent repo checkouts` prints FORGE:OWNER/REPO<TAB>PATH<TAB>view|in-place:PATH
-- for this machine's checkouts; `regent repo switch` opens one here in the
-- session FORGE:OWNER/REPO, shown to this client.
rex.action({
	name = "repository_picker",
	title = "Switch Repository…",
	run = function(ctx)
		local items = {}
		for line in regent.run({ "repo", "checkouts" }):gmatch("[^\n]+") do
			local repo, path, kind = line:match("^([^\t]*)\t([^\t]*)\t?([^\t]*)")
			if repo and repo ~= "" then
				local name = repo:gsub("^github:", "")
				items[#items + 1] = { id = repo, title = name, subtitle = path, detail = kind, icon = "folder" }
			end
		end
		local picked, err = rex.ui.pick({ title = "Switch Repository", placeholder = "Filter repositories…", items = items })
		if err then
			if err == "cancelled" then
				return
			end
			error(err, 0)
		end
		local repo = type(picked) == "table" and (picked.id or (picked.ids and picked.ids[1])) or picked
		if type(repo) ~= "string" or repo == "" then
			return
		end
		regent.run(with_client(ctx, { "repo", "switch", repo }))
	end,
})

-- Picks one item with rex.ui.pick and returns its id, or nil when cancelled.
local function pick(opts)
	local picked, err = rex.ui.pick(opts)
	if err then
		if err == "cancelled" then
			return nil
		end
		error(err, 0)
	end
	local id = type(picked) == "table" and (picked.id or (picked.ids and picked.ids[1])) or picked
	if type(id) ~= "string" or id == "" then
		return nil
	end
	return id
end

-- Asks for one line of text with rex.ui.input and returns it trimmed, or nil.
local function input(opts)
	local value, err = rex.ui.input(opts)
	if err then
		if err == "cancelled" then
			return nil
		end
		error(err, 0)
	end
	local text = type(value) == "table" and value.value or value
	text = type(text) == "string" and text:match("^%s*(.-)%s*$") or ""
	if text == "" then
		return nil
	end
	return text
end

-- Rex keeps a focus history; stepping back with not_session_id lands in the
-- last other session, which the client is then asked to show.
rex.action({
	name = "last_session",
	title = "Go to Last Session",
	run = function(ctx)
		local req = {}
		if ctx.session_id then
			req.not_session_id = ctx.session_id
		end
		local res, err = rex.call("focus_history.reverse", req)
		if not res then
			error(tostring(err), 0)
		end
		if res.reversed == false or not res.session_id then
			return "No earlier session"
		end
		rex.client.queue("session.select", { session_id = res.session_id, window_id = res.window_id })
	end,
})

-- Ends a session picked from this server's sessions; Rex can undo it for a minute.
rex.action({
	name = "kill_session",
	title = "Kill Session…",
	run = function(ctx)
		local list, err = rex.call("session.list")
		if not list then
			error(tostring(err), 0)
		end
		local items = {}
		for _, s in ipairs(list.sessions or {}) do
			local current = s.session_id == ctx.session_id and "current" or nil
			items[#items + 1] = { id = s.session_id, title = s.label or s.session_id, detail = current }
		end
		local id = pick({ title = "Kill Session", placeholder = "Filter sessions…", items = items })
		if not id then
			return
		end
		local _, destroy_err = rex.call("session.destroy", { session_id = id, undoable = true })
		if destroy_err then
			error(tostring(destroy_err), 0)
		end
	end,
})

-- `regent worker ls` prints REPO@BRANCH<TAB>NODE<TAB>STATUS<TAB>STATE<TAB>SESSION;
-- `regent worker switch` shows the picked worker's session in this client.
rex.action({
	name = "branch_picker",
	title = "Switch Branch…",
	run = function(ctx)
		local items, nodes = {}, {}
		for line in regent.run({ "worker", "ls" }):gmatch("[^\n]+") do
			local branch, node, status, state, session = line:match("^([^\t]*)\t([^\t]*)\t([^\t]*)\t([^\t]*)\t([^\t]*)")
			if session and session ~= "" then
				nodes[session] = node
				local title = branch:gsub("^github:", "")
				items[#items + 1] = { id = session, title = title, subtitle = node, detail = status .. " " .. state }
			end
		end
		local session = pick({ title = "Switch Branch", placeholder = "Filter workers…", items = items })
		if not session then
			return
		end
		local argv = { "worker", "switch", session }
		if nodes[session] and nodes[session] ~= "" then
			argv[#argv + 1] = "--node"
			argv[#argv + 1] = nodes[session]
		end
		regent.run(with_client(ctx, argv))
	end,
})

-- From a branch worktree, show this machine's checkout of the same repository:
-- `regent repo switch` with no REPO takes the checkout it runs in.
rex.action({
	name = "branch_home",
	title = "Go to Branch Home Session",
	run = function(ctx)
		local cwd = regent.block_cwd(ctx)
		if not cwd then
			error("Go to Branch Home Session: the focused pane has no directory", 0)
		end
		regent.run(with_client(ctx, { "repo", "switch" }), nil, cwd)
	end,
})

-- `regent branch add` makes the branch and its worktree (on whichever node
-- Regent places it) for the repository of the focused pane, and prints
-- NODE<TAB>PATH<TAB>created|existing. It opens no session.
rex.action({
	name = "branch_add",
	title = "New Branch…",
	run = function(ctx)
		local cwd = regent.block_cwd(ctx)
		if not cwd then
			error("New Branch: the focused pane has no directory", 0)
		end
		local branch = input({ title = "New Branch", placeholder = "Branch name…" })
		if not branch then
			return
		end
		local out = regent.run({ "branch", "add", branch }, nil, cwd)
		local node, path, outcome = out:match("^([^\t]*)\t([^\t]*)\t([^\t\n]*)")
		if not node then
			return out
		end
		return string.format("%s %s on %s at %s", branch, outcome, node, path)
	end,
})

-- The dotfiles are an in-place repository checked out at ~/.dotfiles: find it
-- among this machine's checkouts and open it like the repository picker does.
rex.action({
	name = "dotfiles_session",
	title = "Go to Dotfiles Session",
	run = function(ctx)
		for line in regent.run({ "repo", "checkouts" }):gmatch("[^\n]+") do
			local repo, kind = line:match("^([^\t]*)\t[^\t]*\t?([^\t]*)")
			if repo and repo:match("/dotfiles$") and kind == "in-place:~/.dotfiles" then
				regent.run(with_client(ctx, { "repo", "switch", repo }))
				return
			end
		end
		error("Go to Dotfiles Session: no in-place ~/.dotfiles checkout in `regent repo checkouts`", 0)
	end,
})

-- The overview window of the `projects` session: every tracker project, with
-- Enter to start or switch to its orchestrator, beside the architect's pane.
-- The list does its own filtering and switching, so there is no Rex picker.
rex.action({
	name = "project_overview",
	title = "Projects Overview",
	run = function(ctx)
		regent.run(with_client(ctx, { "project", "overview" }))
	end,
})

rex.action({
	name = "project_message_all",
	title = "Message All Projects…",
	run = function()
		local value, err = rex.ui.input({ title = "Message All Projects", placeholder = "Message…" })
		if err then
			if err == "cancelled" then
				return
			end
			error(err, 0)
		end
		local text = type(value) == "table" and value.value or value
		text = type(text) == "string" and text:match("^%s*(.-)%s*$") or ""
		if text == "" then
			return
		end
		regent.run({ "message", "send", "--all", "--kind", "request" }, text)
		return "Sent to every project"
	end,
})

-- The architect is a pane of the overview window: show the window with the pane
-- open, or hide and show the pane without leaving the conversation. The list's
-- own `a` does the same, but only with the list focused, not from the
-- architect's pane or another window.
rex.action({
	name = "architect_session",
	title = "Go to Architect",
	run = function(ctx)
		regent.run(with_client(ctx, { "architect" }))
	end,
})

rex.action({
	name = "architect_toggle",
	title = "Show or Hide Architect",
	run = function()
		regent.run({ "architect", "--toggle" })
	end,
})
