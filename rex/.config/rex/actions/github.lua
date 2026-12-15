local regent = require("regent")

-- Runs `gh <args>` in the focused block's directory on this Rex server's
-- machine. Returns its stdout, or nil and gh's stderr when it fails.
local function gh(ctx, args)
	local data_home = os.getenv("MISE_DATA_DIR")
	if not data_home or data_home == "" then
		data_home = (os.getenv("XDG_DATA_HOME") or (os.getenv("HOME") .. "/.local/share")) .. "/mise"
	end
	local path = data_home .. "/shims:/opt/homebrew/bin:" .. (os.getenv("PATH") or "/usr/bin:/bin")

	local cmd = { "env", "PATH=" .. path, "gh" }
	for _, arg in ipairs(args) do
		cmd[#cmd + 1] = arg
	end

	local cwd = regent.block_cwd(ctx)
	if not cwd then
		return nil, "can't tell this block's directory"
	end
	local result, err = rex.exec(cmd, { cwd = cwd })
	if not result then
		return nil, tostring(err)
	end
	if not result.ok then
		return nil, result.stderr or ""
	end
	return result.stdout
end

-- gh's own --web needs a browser on the server's machine, which a remote node
-- (such as a Linux hub with no display) doesn't have. Ask the Rex app the key
-- was pressed in to open the URL instead, on the computer the owner is at.
local function open_on_client(ctx, url)
	if not (ctx and ctx.client_id) then
		error("No Rex app to open " .. url .. " in", 0)
	end
	local ok, res, err = pcall(rex.call, "client.perform", {
		client_id = ctx.client_id,
		action = "client.url.open",
		args = { url = url },
	})
	if not ok or (res == nil and err) then
		error("Could not open " .. url .. ": " .. tostring(ok and err or res), 0)
	end
end

-- Turns gh's failure into a short message.
local function explain(stderr, what)
	if stderr:find("not a git repository", 1, true) or stderr:find("can't tell this block's directory", 1, true) then
		return "This block is not in a git repository"
	end
	if stderr:find("no pull requests found", 1, true) then
		return "No pull request for this branch"
	end
	if stderr:find("none of the git remotes", 1, true) or stderr:find("no git remotes", 1, true) then
		return "This repository has no GitHub remote"
	end
	local first = stderr:match("^%s*([^\n]-)%s*\n") or stderr:match("^%s*(.-)%s*$")
	return "Could not find the " .. what .. (first ~= "" and (": " .. first) or "")
end

local function open_url(ctx, args, what)
	local out, stderr = gh(ctx, args)
	local url = out and out:match("^%s*(%S+)%s*$")
	if not url then
		error(explain(stderr or "", what), 0)
	end
	open_on_client(ctx, url)
end

rex.action({
	name = "gh_pr_view",
	title = "GitHub: Open Pull Request in Browser",
	run = function(ctx)
		open_url(ctx, { "pr", "view", "--json", "url", "--jq", ".url" }, "pull request")
	end,
})

rex.action({
	name = "gh_repo_view",
	title = "GitHub: Open Repository in Browser",
	run = function(ctx)
		open_url(ctx, { "repo", "view", "--json", "url", "--jq", ".url" }, "repository")
	end,
})
