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

retired("switch_session", "Switch Session…")
retired("kill_session", "Kill Session…")
retired("branch_picker", "Switch Branch…")
retired("branch_home", "Go to Branch Home Session")
retired("branch_add", "New Branch…")
retired("last_session", "Go to Last Session")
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
