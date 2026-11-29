local regent = require("regent")
local client, v1 = regent.client, regent.v1

-- Runs an action body, turning Regent's error tables into messages Rex can show.
-- Without the generated client the actions stay defined, so their key bindings
-- still resolve, and each one tells the user how to install the client.
local function action(spec)
	local run = spec.run
	if regent.missing then
		spec.run = function()
			error(regent.missing, 0)
		end
		rex.action(spec)
		return
	end
	spec.run = function(ctx)
		local ok, e = pcall(run, ctx)
		if not ok then
			error(v1.is_error(e) and tostring(e) or e, 0)
		end
	end
	rex.action(spec)
end

-- Shows a picker; calls on_select with the picked ID (or the list of IDs when multiple).
local function pick(title, placeholder, items, on_select, multiple)
	local picked, err = rex.ui.pick({ title = title, placeholder = placeholder, items = items, multiple = multiple == true })
	if err then
		if err == "cancelled" then
			return
		end
		error(err, 0)
	end
	local ids = {}
	local list = type(picked) == "table" and (picked.ids or (picked.id and { picked.id }) or picked) or { picked }
	for _, item in ipairs(list) do
		local id = type(item) == "table" and item.id or item
		if type(id) == "string" and id ~= "" then
			ids[#ids + 1] = id
		end
	end
	if #ids == 0 then
		return
	end
	on_select(multiple and ids or ids[1])
end

local function session_items()
	local result = client:list_sessions({})
	local items = {}
	for _, s in ipairs(result.sessions) do
		items[#items + 1] = { id = s.id, title = s.label ~= "" and s.label or s.id, icon = "terminal" }
	end
	return items
end

local function repository_emoji(r)
	if r.status ~= v1.RepositoryStatus.CHECKED_OUT then
		return "⚪"
	end
	return r.activeSession and "🟢" or "🟡"
end

local function branch_emoji(b)
	if b.status ~= v1.BranchStatus.CHECKED_OUT then
		return "⚪"
	end
	if b.prNumber == nil then
		return "🟢"
	end
	return b.prMerged and "🟣" or "🟡"
end

action({
	name = "switch_session",
	title = "Switch Session…",
	run = function(ctx)
		local rex_target = regent.target(ctx)
		pick("Switch Session", "Filter sessions…", session_items(), function(id)
			client:switch_session({ rex = rex_target, name = id })
		end)
	end,
})

action({
	name = "kill_session",
	title = "Kill Session…",
	run = function(ctx)
		pick("Kill Sessions", "Filter sessions…", session_items(), function(ids)
			client:remove_sessions({ names = ids })
		end, true)
	end,
})

action({
	name = "branch_picker",
	title = "Switch Branch…",
	run = function(ctx)
		local rex_target, cwd = regent.target(ctx), regent.block_cwd(ctx)
		local result = client:list_branches({ cwd = cwd })
		local items = {}
		for _, b in ipairs(result.branches) do
			local detail = branch_emoji(b)
			if b.prNumber ~= nil then
				detail = detail .. " #" .. tostring(b.prNumber)
			end
			items[#items + 1] = { id = b.name, title = b.name, detail = detail, icon = "branch" }
		end
		pick("Switch Branch", "Filter branches…", items, function(name)
			client:switch_branch({ rex = rex_target, cwd = cwd, name = name })
		end)
	end,
})

action({
	name = "branch_home",
	title = "Go to Branch Home Session",
	run = function(ctx)
		client:switch_branch_home({ rex = regent.target(ctx), cwd = regent.block_cwd(ctx) })
	end,
})

action({
	name = "branch_add",
	title = "New Branch…",
	run = function(ctx)
		local rex_target = regent.target(ctx)
		local value, err = rex.ui.input({ title = "New Branch", placeholder = "Branch name…" })
		if err then
			if err == "cancelled" then
				return
			end
			error(err, 0)
		end
		local name = type(value) == "table" and value.value or value
		name = type(name) == "string" and name:match("^%s*(.-)%s*$") or ""
		if name == "" then
			return
		end
		local cwd = regent.block_cwd(ctx)
		client:add_branch({ cwd = cwd, name = name })
		client:switch_branch({ rex = rex_target, cwd = cwd, name = name })
	end,
})

action({
	name = "last_session",
	title = "Go to Last Session",
	run = function(ctx)
		client:last_session({ rex = regent.target(ctx) })
	end,
})

action({
	name = "home_session",
	title = "Go to Home Session",
	run = function(ctx)
		client:switch_named_session({ rex = regent.target(ctx), kind = v1.NamedSessionKind.HOME })
	end,
})

action({
	name = "dotfiles_session",
	title = "Go to Dotfiles Session",
	run = function(ctx)
		client:switch_named_session({ rex = regent.target(ctx), kind = v1.NamedSessionKind.DOTFILES })
	end,
})

action({
	name = "repository_picker",
	title = "Switch Repository…",
	run = function(ctx)
		local rex_target = regent.target(ctx)
		local result = client:list_repositories({})
		local items, refs = {}, {}
		for _, r in ipairs(result.repositories) do
			local id = r.owner .. "/" .. r.repo
			refs[id] = { forge = r.forge, owner = r.owner, repo = r.repo }
			items[#items + 1] = { id = id, title = id, subtitle = r.forge, detail = repository_emoji(r), icon = "folder" }
		end
		pick("Switch Repository", "Filter repositories…", items, function(id)
			client:switch_repository({ rex = rex_target, repository = refs[id] })
		end)
	end,
})

action({
	name = "toggle_terminal",
	title = "Toggle Terminal Split",
	run = function(ctx)
		if not ctx.session_id then
			error("Toggle terminal requires a session", 0)
		end
		client:toggle_terminal({ rex = { currentSessionId = ctx.session_id } })
	end,
})
