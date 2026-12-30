-- pi.nvim - Cmd-K style scoped edits through the pi RPC daemon
--
-- A neovim bridge for pi (terminal coding agent) speaking its documented
-- JSONL RPC protocol. No external plugins required.
--
-- Usage:
--   require("pi").setup({})          -- defaults; call once from init.lua
--
-- Options (all optional):
--   command          - pi binary                (default "pi")
--   args             - pi RPC arguments         (default {"--mode","rpc","--no-session"})
--   timeout_ms       - deadline per run         (default 180000)
--   tools            - daemon tool allowlist    (default {"read"}; scoped edits
--                       only need read, so the daemon cannot modify files;
--                       empty table disables the --tools flag)
--   keymap           - visual-mode Cmd-K key    (default "<leader>pk"; false disables)
--   split_direction  - diff split command       (default "rightbelow vsplit")
--
-- Keymap:
--   <leader>pk  visual mode: prompt for an instruction and send the current
--               file + line range + selection to pi; the proposed
--               replacement is shown in a native diff split:
--                 <CR>  accept  (apply replacement, close diff)
--                 q/Esc reject  (close diff, keep original)
--
-- Commands:
--   :PiStart   spawn (or reuse) the pi RPC daemon for the current cwd
--   :PiStop    orderly shutdown of the daemon
--   :PiStatus  show daemon state

local rpc = require("pi.rpc")
local inline = require("pi.inline")

local M = {}

function M.setup(opts)
	opts = opts or {}

	local rpc_opts = {
		command = opts.command,
		args = opts.args,
		timeout_ms = opts.timeout_ms,
		tools = opts.tools,
	}
	rpc.setup(rpc_opts)
	inline.setup({
		split_direction = opts.split_direction,
		timeout_ms = opts.timeout_ms,
	})

	if opts.keymap ~= false then
		vim.keymap.set("v", opts.keymap or "<leader>pk", inline.cmdk, {
			desc = "pi: Cmd-K scoped edit",
			silent = true,
		})
	end

	vim.api.nvim_create_user_command("PiStart", function()
		rpc.ensure(function(client, err)
			if err then
				vim.notify("[pi] " .. err, vim.log.levels.ERROR, { title = "pi" })
				return
			end
			vim.notify("[pi] " .. rpc.status(), vim.log.levels.INFO, { title = "pi" })
		end)
	end, { desc = "pi: start RPC daemon for current cwd" })

	vim.api.nvim_create_user_command("PiStop", function()
		rpc.stop()
		vim.notify("[pi] daemon stopped", vim.log.levels.INFO, { title = "pi" })
	end, { desc = "pi: stop RPC daemon" })

	vim.api.nvim_create_user_command("PiStatus", function()
		vim.notify("[pi] " .. rpc.status(), vim.log.levels.INFO, { title = "pi" })
	end, { desc = "pi: show RPC daemon status" })
end

return M
