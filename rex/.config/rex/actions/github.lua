local regent = require("regent")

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
	local result, err = rex.exec(cmd, cwd and { cwd = cwd } or nil)
	if not result then
		error(err, 0)
	end
	if not result.ok then
		error(result.stderr ~= "" and result.stderr or "gh command failed", 0)
	end
	return result.stdout
end

rex.action({
	name = "gh_pr_view",
	title = "GitHub: Open Pull Request in Browser",
	run = function(ctx)
		gh(ctx, { "pr", "view", "--web" })
	end,
})

rex.action({
	name = "gh_repo_view",
	title = "GitHub: Open Repository in Browser",
	run = function(ctx)
		gh(ctx, { "repo", "view", "--web" })
	end,
})
