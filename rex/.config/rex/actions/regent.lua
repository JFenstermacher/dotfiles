local regent = require("regent")

local function with_client(ctx, argv)
	for _, arg in ipairs(regent.client_args(ctx)) do
		argv[#argv + 1] = arg
	end
	return argv
end

local function trim(s)
	return (s or ""):match("^%s*(.-)%s*$")
end

local function split_tabs(line)
	local fields = {}
	for field in (line .. "\t"):gmatch("([^\t]*)\t") do
		fields[#fields + 1] = field
	end
	return fields
end

-- Picks one item with rex.ui.pick and returns its id, or nil when cancelled.
local function pick_id(opts)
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
	text = trim(type(text) == "string" and text or "")
	if text == "" then
		return nil
	end
	return text
end

local function session_label(ctx)
	if not (ctx and ctx.session_id) then
		return nil
	end
	local view = rex.session.view({ session_id = ctx.session_id })
	if view and type(view.label) == "string" and view.label ~= "" then
		return view.label
	end
	return nil
end

local function current_node()
	return trim(regent.run({ "node", "current" }))
end

local function is_local_node(node)
	local wanted = node:lower()
	for line in regent.run({ "node", "ls" }):gmatch("[^\n]+") do
		local fields = split_tabs(line)
		local name, state = fields[1], fields[2] or ""
		if name and name:lower() == wanted then
			for flag in state:gmatch("[^,]+") do
				if flag == "local" then
					return true
				end
			end
			return false
		end
	end
	return false
end

local function find_session(label)
	local listed, err = rex.call("session.list", {})
	if not listed then
		error(tostring(err or "could not list Rex sessions"), 0)
	end
	for _, s in ipairs(listed.sessions or {}) do
		if s.label == label then
			return s.session_id
		end
	end
	return nil
end

local function resolve_home_target(node)
	if node == "" or is_local_node(node) then
		return "home", nil
	end
	local status = rex.call("server.status", {})
	local local_host_id = status and status.host_id
	local listed, err = rex.call("hosts.list", {})
	if err then
		error("could not list Rex hosts: " .. tostring(err), 0)
	end
	local wanted = node:lower()
	for _, h in ipairs((listed and listed.hosts) or {}) do
		if h.label and h.label:lower() == wanted then
			if local_host_id and h.host_id and h.host_id == local_host_id then
				return "home", nil
			end
			return "home @ " .. node, h.id
		end
	end
	error("no Rex host found for node " .. node, 0)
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

retired("toggle_terminal", "Toggle Terminal Split")
retired("toggle_code_pane", "Toggle Code Pane")

rex.action({
	name = "home_session",
	title = "Go to Home Session",
	run = function()
		local node = current_node()
		local label, host_id = resolve_home_target(node)
		local session_id = find_session(label)
		if not session_id then
			local block = { flavor = "com.superlogical.terminal.shell" }
			if host_id then
				block.host = host_id
			else
				local home = os.getenv("HOME")
				if home and home ~= "" then
					block.options = { cwd = home }
				end
			end
			local created, err = rex.call("session.create", {
				label = label,
				initial_windows = {
					{
						window_label = "home",
						layout = { block = block },
					},
				},
			})
			if not created or not created.session_id then
				error(tostring(err or "could not create home session"), 0)
			end
			session_id = created.session_id
		end
		rex.client.queue("session.select", { session_id = session_id })
	end,
})

rex.action({
	name = "node_picker",
	title = "Switch Node…",
	run = function()
		local current = current_node()
		local items = {}
		for line in regent.run({ "node", "ls" }):gmatch("[^\n]+") do
			local fields = split_tabs(line)
			local name, state, platform = fields[1], fields[2] or "", fields[3] or ""
			if name and name ~= "" then
				local detail = state
				if name:lower() == current:lower() then
					detail = "● current · " .. state
				end
				items[#items + 1] = {
					id = name,
					title = name,
					subtitle = platform ~= "-" and platform or "",
					detail = detail,
					icon = "server",
				}
			end
		end
		local node = pick_id({ title = "Switch Node", placeholder = "Filter nodes…", items = items })
		if not node then
			return
		end
		regent.run({ "node", "current", "set", node })
		return "Current node: " .. node
	end,
})

-- `regent repo checkouts` prints FORGE:OWNER/REPO<TAB>PATH<TAB>view|in-place:PATH
-- for the current node's checkouts; `regent repo switch` opens one there in the
-- session FORGE:OWNER/REPO, shown to this client.
rex.action({
	name = "repository_picker",
	title = "Switch Repository…",
	run = function(ctx)
		local node = current_node()
		local items = {}
		for line in regent.run({ "repo", "checkouts" }):gmatch("[^\n]+") do
			local fields = split_tabs(line)
			local repo, path, kind = fields[1], fields[2] or "", fields[3] or ""
			if repo and repo ~= "" then
				local name = repo:gsub("^github:", "")
				items[#items + 1] = { id = repo, title = name, subtitle = path, detail = kind, icon = "folder" }
			end
		end
		local title = node ~= "" and ("Switch Repository (" .. node .. ")") or "Switch Repository"
		local repo = pick_id({ title = title, placeholder = "Filter repositories…", items = items })
		if not repo then
			return
		end
		regent.run(with_client(ctx, { "repo", "switch", repo }))
	end,
})

rex.action({
	name = "project_picker",
	title = "Switch Project…",
	run = function(ctx)
		local running_items = {}
		local other_items = {}
		for line in regent.run({ "project", "ls" }):gmatch("[^\n]+") do
			local fields = split_tabs(line)
			local key = fields[1] or ""
			local status = fields[2] or ""
			local label = fields[3] or ""
			local title = fields[4] or ""
			local running = fields[7] or ""
			if key ~= "" then
				local display = (title ~= "" and title ~= "-") and title or key
				local subtitle = (label ~= "" and label ~= "-") and (key .. " · " .. label) or key
				local detail = (status ~= "" and status ~= "-") and status or ""
				if running == "running" then
					detail = detail ~= "" and ("● " .. detail) or "● running"
				end
				local item = { id = key, title = display, subtitle = subtitle, detail = detail, icon = "package" }
				if running == "running" then
					running_items[#running_items + 1] = item
				else
					other_items[#other_items + 1] = item
				end
			end
		end
		local items = {}
		for _, item in ipairs(running_items) do
			items[#items + 1] = item
		end
		for _, item in ipairs(other_items) do
			items[#items + 1] = item
		end
		local project = pick_id({ title = "Switch Project", placeholder = "Filter projects…", items = items })
		if not project then
			return
		end
		regent.run(with_client(ctx, { "project", "switch", project }))
	end,
})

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
		local id = pick_id({ title = "Kill Session", placeholder = "Filter sessions…", items = items })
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
		local session = pick_id({ title = "Switch Branch", placeholder = "Filter workers…", items = items })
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
		regent.run(with_client(ctx, { "repo", "switch" }), nil, { cwd = cwd })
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
		local out = regent.run({ "branch", "add", branch }, nil, { cwd = cwd })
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
-- Enter to start or switch to its orchestrator, beside the director's pane.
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
		text = trim(type(text) == "string" and text or "")
		if text == "" then
			return
		end
		regent.run({ "message", "send", "--all", "--kind", "request" }, text)
		return "Sent to every project"
	end,
})

-- Context-aware architect: passes the focused session's label as REX_SESSION
-- so `regent architect` opens the project's architect window when inside a
-- project session, or the top-level architect window otherwise.
rex.action({
	name = "architect_session",
	title = "Go to Architect",
	run = function(ctx)
		local label = session_label(ctx)
		regent.run(with_client(ctx, { "architect" }), nil, label and { session = label } or nil)
	end,
})

rex.action({
	name = "architect_toggle",
	title = "Show or Hide Architect",
	run = function()
		regent.run({ "architect", "--toggle" })
	end,
})
