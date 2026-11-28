-- Go to the Nth window (tab) of the current session only. client.tab.goto
-- counts tabs across every session shown in the sidebar.
rex.action({
	name = "goto_window",
	title = "Go to Window in Session",
	run = function(ctx, args)
		local index = args and tonumber(args.index)
		if not index then
			error("goto_window requires an index", 0)
		end
		if not ctx.session_id then
			error("goto_window requires a session", 0)
		end

		local view, err = rex.session.view({ session_id = ctx.session_id })
		if not view then
			error(err or "Failed to read session", 0)
		end
		local window = (view.windows or {})[index]
		if not window then
			return
		end

		-- The app keeps its own tab selection, so ask the client to show the tab
		-- rather than changing the session's active window on the server.
		rex.client.queue("session.select", { session_id = ctx.session_id, window_id = window.window_id })
	end,
})
