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

-- `regent project ls` prints NAME<TAB>TITLE<TAB>REPOSITORIES<TAB>TRACKER PROJECT KEYS.
rex.action({
	name = "project_picker",
	title = "Switch Project…",
	run = function(ctx)
		local items = {}
		for line in regent.run({ "project", "ls" }):gmatch("[^\n]+") do
			local name, title, repos = line:match("^([^\t]*)\t([^\t]*)\t?([^\t]*)")
			if name and name ~= "" then
				items[#items + 1] = { id = name, title = title ~= "" and title or name, subtitle = name, detail = repos, icon = "package" }
			end
		end
		local picked, err = rex.ui.pick({ title = "Switch Project", placeholder = "Filter projects…", items = items })
		if err then
			if err == "cancelled" then
				return
			end
			error(err, 0)
		end
		local name = type(picked) == "table" and (picked.id or (picked.ids and picked.ids[1])) or picked
		if type(name) ~= "string" or name == "" then
			return
		end
		regent.run(with_client(ctx, { "project", "switch", name }))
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

rex.action({
	name = "architect_session",
	title = "Go to Architect Session",
	run = function(ctx)
		regent.run(with_client(ctx, { "architect" }))
	end,
})
