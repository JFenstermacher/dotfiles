-- Go to the Nth window (tab) of the current session only. client.tab.goto
-- counts tabs across every session shown in the sidebar.

-- True if `block_id` appears anywhere in the window (its focused block, or a
-- block of its layers' layouts).
local function holds_block(node, block_id)
	if type(node) ~= "table" then
		return node == block_id
	end
	for _, value in pairs(node) do
		if holds_block(value, block_id) then
			return true
		end
	end
	return false
end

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
		local windows = view.windows or {}
		local window = windows[index]
		if not window then
			return
		end

		-- A session on another server (ctx.server, e.g. the dev box): the app looks
		-- a queued session.select up on this server and fails, and no client tab
		-- action names a server. A session's tabs sit together in the sidebar, so
		-- step from the tab holding the focused pane to the target with next/previous.
		if ctx.server then
			local current
			for i, w in ipairs(windows) do
				if ctx.block_id and holds_block(w, ctx.block_id) then
					current = i
					break
				end
			end
			if not current then
				error("goto_window: can't tell which tab of this session is shown", 0)
			end
			local step = index > current and "client.tab.next" or "client.tab.previous"
			for _ = 1, math.abs(index - current) do
				rex.client.queue(step)
			end
			return
		end

		-- The app keeps its own tab selection, so ask the client to show the tab
		-- rather than changing the session's active window on the server.
		rex.client.queue("session.select", { session_id = ctx.session_id, window_id = window.window_id })
	end,
})
