-- Every binding sits under the ctrl+a prefix so it works the same on every OS
-- and client; Rex's own cmd shortcuts are left as they ship.
rex.bind("ctrl+a>ctrl+a", "pane.send_key", { key = "ctrl+a" })
rex.bind("ctrl+a>[", "pane.copy_mode.enter")

-- Tabs, windows and panes
rex.bind("ctrl+a>c", "client.tab.new")
rex.bind("ctrl+a>t>c", "toggle_code_pane")
rex.bind("ctrl+a>v", "pane.split", { direction = "right" })
rex.bind("ctrl+a>s", "pane.split", { direction = "down" })
rex.bind("ctrl+a>o", "toggle_terminal")
rex.bind("ctrl+a>shift+b", "client.tab_style.toggle")
for index = 1, 9 do
	rex.bind("ctrl+a>" .. index, "goto_window", { index = index })
end

-- Sessions
rex.bind("ctrl+a>j", "session.switch")
rex.bind("ctrl+a>k", "kill_session")
rex.bind("ctrl+a>shift+l", "last_session")
rex.bind("ctrl+a>shift+h", "home_session")
rex.bind("ctrl+a>shift+d", "dotfiles_session")
rex.bind("ctrl+a>d", "dotfiles_session")
rex.bind("ctrl+a>n", "node_picker")
rex.bind("ctrl+a>a", "architect_session")
rex.bind("ctrl+a>shift+a", "architect_toggle")
rex.bind("ctrl+a>r", "repository_picker")

-- Branches
rex.bind("ctrl+a>h", "branch_home")
rex.bind("ctrl+-", "branch_picker")

for key, direction in pairs({ h = "left", j = "down", k = "up", l = "right" }) do
	rex.bind("ctrl+" .. key, function(ctx)
		local process = rex.block.call("com.superlogical.terminal", "process", { block_id = ctx.block_id })
		if process and process.foreground and process.foreground.name == "nvim" then
			return false
		end

		local _, err = rex.session.focus_direction({ direction = direction })
		if err then
			error(err, 0)
		end
		return true
	end)
end

-- GitHub: ctrl+a>g>…
rex.bind("ctrl+a>g>p", "gh_pr_view")
rex.bind("ctrl+a>g>r", "gh_repo_view")

-- Projects: ctrl+a>p>…
rex.bind("ctrl+a>p>p", "project_picker")
rex.bind("ctrl+a>p>s", "project_overview")
rex.bind("ctrl+a>p>m", "project_message_all")
