rex.action({
	name = "copy_mode",
	title = "Open Neovim Copy Mode",
	run = function(ctx)
		if not ctx.block_id then
			error("Copy mode requires a terminal pane", 0)
		end

		local source, err = rex.session.describe_block({ block_id = ctx.block_id })
		if err then
			error(err, 0)
		end
		local block = source.block
		if block.creator_name ~= "com.superlogical.terminal" or not block.window_id then
			error("Copy mode requires a terminal pane", 0)
		end

		local viewer
		viewer, err = rex.session.new_layer({
			window_id = block.window_id,
			bounds = { 0, 0, 1, 1 },
			focus = true,
			layout = rex.layout.block({
				flavor = "com.superlogical.terminal.shell",
				label = "Copy Mode",
				options = {
					interactive = true, -- Put mise's Neovim and Rex on PATH.
					-- Resolve the config path in the pane's own shell, not here:
					-- this Lua may be evaluated where $HOME differs from the
					-- machine Neovim runs on.
					command = {
						"env",
						"REX_COPY_SESSION=" .. ctx.session_id,
						"REX_COPY_BLOCK=" .. ctx.block_id,
						"sh",
						"-c",
						'exec nvim -u "${XDG_CONFIG_HOME:-$HOME/.config}/rex/copy-mode.nvim.lua" -i NONE -n --noplugin',
					},
				},
			}),
		})
		if err then
			error(err, 0)
		end
		return viewer
	end,
})
