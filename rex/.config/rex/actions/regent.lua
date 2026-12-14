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
retired("dotfiles_session", "Go to Dotfiles Session")
retired("repository_picker", "Switch Repository…")
retired("toggle_terminal", "Toggle Terminal Split")
retired("toggle_code_pane", "Toggle Code Pane")

-- The overview window of the `projects` session: every tracker project, with
-- Enter to start or switch to its orchestrator, beside the architect's pane.
rex.action({
	name = "project_overview",
	title = "Projects Overview",
	run = function(ctx)
		regent.run(with_client(ctx, { "project", "overview" }))
	end,
})

-- `regent project ls` prints the open tracker projects, one per line:
-- KEY<TAB>STATUS<TAB>LABEL<TAB>TITLE<TAB>REPOSITORIES<TAB>local<TAB>running.
local function fields(line)
	local out = {}
	for field in (line .. "\t"):gmatch("([^\t]*)\t") do
		out[#out + 1] = field
	end
	return out
end

rex.action({
	name = "project_switch",
	title = "Switch Project…",
	run = function(ctx)
		local items = {}
		for line in regent.run({ "project", "ls" }):gmatch("[^\n]+") do
			local f = fields(line)
			local key, status, label, title, repos = f[1], f[2] or "", f[3] or "", f[4] or "", f[5] or ""
			if key and key ~= "" then
				local detail = status
				if repos ~= "" then
					detail = detail ~= "" and (detail .. " · " .. repos) or repos
				end
				items[#items + 1] = {
					id = key,
					title = title ~= "" and title or key,
					subtitle = label ~= "" and (key .. " · " .. label) or key,
					detail = detail,
					icon = "package",
				}
			end
		end
		local picked, err = rex.ui.pick({ title = "Switch Project", placeholder = "Filter projects…", items = items })
		if err then
			if err == "cancelled" then
				return
			end
			error(err, 0)
		end
		local key = type(picked) == "table" and (picked.id or (picked.ids and picked.ids[1])) or picked
		if type(key) ~= "string" or key == "" then
			return
		end
		regent.run(with_client(ctx, { "project", "switch", key }))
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
-- open, or hide and show the pane without leaving the conversation.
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
