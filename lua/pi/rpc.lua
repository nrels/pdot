-- pi RPC client / daemon manager
--
-- Speaks the documented pi JSONL protocol:
--   * one complete JSON object per record, terminated with LF ("\n")
--   * split stdout records ONLY on LF (never a generic line reader that also
--     breaks on U+2028/U+2029, which are valid inside JSON strings); strip an
--     optional preceding CR to tolerate CRLF
--   * every command carries a string `id`; the matching `response` repeats it,
--     so requests are correlated by id, never by arrival order
--   * subscribe to events BEFORE sending a `prompt`, then wait for
--     `agent_settled` (not just `agent_end`) before reading results; a
--     `disposition` of "handled" means no run started, so there is nothing
--     to wait for
-- The daemon is spawned with a tool allowlist (default {"read"}) so scoped
-- edits are enforced by the runtime, not just by prompt instructions.
-- Docs: docs/rpc.md, docs/rpc-commands.md, docs/json.md

local M = {}

-- configuration (set by setup())
local config = {
	command = "pi",
	args = { "--mode", "rpc", "--no-session" },
	timeout_ms = 180000, -- safety deadline for promptAndWait
	tools = { "read" }, -- --tools allowlist; empty table disables the flag
}

-- one client per cwd; reused while neovim stays in that cwd
local client = nil
local counter = 0

local function next_id()
	counter = counter + 1
	return "pi-nvim-" .. tostring(counter)
end

local function notify(msg, level)
	vim.schedule(function()
		vim.notify(msg, level or vim.log.levels.INFO, { title = "pi" })
	end)
end

local function make_client(cwd)
	local c = {
		cwd = cwd,
		job_id = nil,
		rest = "", -- unconsumed partial line (split only on LF)
		pending = {}, -- request id -> { on_response = fn }
		listeners = {}, -- event subscriptions (installed before prompting)
		active_prompt = false, -- single-flight guard: one run at a time
	}

	-- decode one protocol record and route it
	local function handle_record(line)
		line = line:gsub("\r$", "") -- tolerate CRLF
		if line == "" then
			return
		end
		local ok, record = pcall(vim.json.decode, line)
		if not ok or type(record) ~= "table" then
			notify("[pi] unparseable RPC record: " .. line:sub(1, 160), vim.log.levels.WARN)
			return
		end
		if record.type == "response" and record.id ~= nil then
			-- correlate by request id
			local p = c.pending[record.id]
			if p then
				c.pending[record.id] = nil
				if p.on_response then
					pcall(p.on_response, record)
				end
			end
		else
			-- session events have no request id
			for _, fn in ipairs(c.listeners) do
				pcall(fn, record)
			end
		end
	end

	local function on_stdout(_, data, _)
		if not data or not c.job_id then
			return
		end
		data[1] = c.rest .. (data[1] or "")
		c.rest = table.remove(data) -- last element is the (often empty) remainder
		for _, line in ipairs(data) do
			handle_record(line)
		end
	end

	local function on_stderr(_, data, _)
		-- stderr is diagnostics, never protocol data
		if data and #data > 0 and data[1] ~= "" then
			-- keep quiet unless something looks fatal
		end
	end

	local function fail_pending(reason)
		for id, p in pairs(c.pending) do
			c.pending[id] = nil
			if p.on_response then
				pcall(p.on_response, { type = "response", success = false, error = reason })
			end
		end
	end

	local function on_exit(_, code, _)
		c.job_id = nil
		c.active_prompt = false
		c.rest = ""
		fail_pending("pi daemon exited (code " .. tostring(code) .. ")")
		-- client stays registered; next ensure() lazily respawns it
		notify("[pi] daemon for " .. cwd .. " exited (code " .. tostring(code) .. ")", vim.log.levels.WARN)
	end

	-- send one command; response correlated via `id`
	function c.request(cmd_type, params, on_response)
		if not c.job_id then
			if on_response then
				on_response({ type = "response", success = false, error = "pi daemon is not running" })
			end
			return
		end
		local id = next_id()
		local msg = vim.tbl_extend("force", { id = id, type = cmd_type }, params or {})
		c.pending[id] = { on_response = on_response }
		local ok, n = pcall(vim.fn.chansend, c.job_id, vim.json.encode(msg) .. "\n")
		if not ok or not n or n <= 0 then
			c.pending[id] = nil
			if on_response then
				on_response({ type = "response", success = false, error = "write to pi daemon failed" })
			end
		end
	end

	-- subscribe to session events BEFORE prompting
	function c.subscribe(fn)
		table.insert(c.listeners, fn)
		return function()
			for i, f in ipairs(c.listeners) do
				if f == fn then
					table.remove(c.listeners, i)
					break
				end
			end
		end
	end

	-- full run lifecycle: subscribe first, send prompt, wait for agent_settled,
	-- then fetch the assistant text. cb(err, text); streams progress to the
	-- cmdline while deltas arrive
	function c.prompt(message, timeout_ms, cb)
		if c.active_prompt then
			cb("a pi run is already in flight for this cwd", nil)
			return
		end
		if not c.job_id then
			cb("pi daemon is not running", nil)
			return
		end
		c.active_prompt = true
		local finished = false
		local deltas = {} -- streamed assistant text, fallback if get_last_assistant_text is null
		local streamed_chars = 0
		local last_progress = 0 -- uv.now() of last cmdline progress update

		local finish -- forward declaration (referenced by the closures below)

		-- subscribe BEFORE prompting so a fast completion cannot be missed
		local unsubscribe = c.subscribe(function(ev)
			if ev.type == "message_update" and ev.assistantMessageEvent and ev.assistantMessageEvent.type == "text_delta" then
				local delta = ev.assistantMessageEvent.delta or ""
				table.insert(deltas, delta)
				streamed_chars = streamed_chars + #delta
				-- live feedback: show streaming progress on the cmdline, throttled
				local now = (vim.uv or vim.loop).now()
				if now - last_progress > 250 then
					last_progress = now
					local chars = streamed_chars
					vim.schedule(function()
						pcall(vim.api.nvim_echo, { { "[pi] streaming… " .. tostring(chars) .. " chars", "None" } }, false, {})
					end)
				end
			elseif ev.type == "agent_settled" then
				-- Pi will not continue automatically; safe to read results now
				if not finished then
					c.request("get_last_assistant_text", {}, function(resp)
						local text = (resp.success and resp.data and resp.data.text) or table.concat(deltas, "")
						if text == "" then
							text = nil
						end
						finish(nil, text)
					end)
				end
			end
		end)

		local timer = (vim.uv or vim.loop).new_timer()
		finish = function(err, text)
			if finished then
				return
			end
			finished = true
			c.active_prompt = false
			pcall(function()
				timer:stop()
				timer:close()
			end)
			-- clear the streaming progress echo
			pcall(vim.api.nvim_echo, { { "" } }, false, {})
			pcall(unsubscribe)
			cb(err, text)
		end
		timer:start(timeout_ms or config.timeout_ms, 0, function()
			vim.schedule(function()
				finish("timed out waiting for agent_settled", nil)
			end)
		end)

		c.request("prompt", { message = message }, function(resp)
			if finished then
				return
			end
			if not resp.success then
				finish("prompt rejected: " .. tostring(resp.error or "unknown error"), nil)
				return
			end
			local disp = resp.data and resp.data.disposition
			if disp == "handled" then
				-- no run started for this prompt; do not wait for agent_settled
				finish("prompt was handled without starting a run", nil)
			end
			-- "started"/"queued": keep waiting for agent_settled
		end)
	end

	-- tool allowlist is enforced at spawn time via --tools (CLI allowlist of
	-- tool names); a read-only daemon cannot modify files behind our back
	local cmd = vim.list_extend({ config.command }, config.args)
	if config.tools and #config.tools > 0 then
		cmd = vim.list_extend(cmd, { "--tools", table.concat(config.tools, ",") })
	end
	c.job_id = vim.fn.jobstart(cmd, {
		cwd = cwd,
		on_stdout = on_stdout,
		on_stderr = on_stderr,
		on_exit = on_exit,
	})
	if c.job_id <= 0 then
		c.job_id = nil
		return nil, "failed to spawn '" .. config.command .. "'"
	end
	return c, nil
end

-- Lazily spawn (or reuse) a daemon for the current cwd, then run cb(client, err).
-- On failure cb(nil, err) is called so callers never hang waiting.
function M.ensure(cb)
	local cwd = vim.fn.getcwd()
	if client and client.job_id then
		if client.cwd == cwd then
			cb(client, nil)
			return
		end
		-- cwd changed: shut the old daemon down, spawn a fresh one
		M.stop()
	end
	if vim.fn.executable(config.command) == 0 then
		local err = "command not found: " .. config.command
		notify("[pi] " .. err, vim.log.levels.ERROR)
		cb(nil, err)
		return
	end
	local c, err = make_client(cwd)
	if not c then
		notify("[pi] " .. err, vim.log.levels.ERROR)
		cb(nil, err)
		return
	end
	client = c
	cb(c, nil)
end

-- Orderly shutdown: close stdin, then kill if it lingers.
function M.stop()
	if not client then
		return
	end
	local c = client
	client = nil
	if c.job_id then
		pcall(vim.fn.chanclose, c.job_id, "stdin")
		local job_id = c.job_id
		-- jobwait returns a LIST of statuses; compare the element, not the table
		vim.defer_fn(function()
			local status = vim.fn.jobwait({ job_id }, 0)[1]
			if status == -1 then -- still running
				pcall(vim.fn.jobstop, job_id)
			end
		end, 2000)
	end
	c.job_id = nil
	for id, p in pairs(c.pending) do
		c.pending[id] = nil
		if p.on_response then
			pcall(p.on_response, { type = "response", success = false, error = "daemon stopped" })
		end
	end
end

function M.status()
	if not client then
		return "no daemon started"
	end
	if client.job_id then
		local busy = client.active_prompt and ", run in flight" or ", idle"
		return "daemon running (job " .. tostring(client.job_id) .. ", cwd " .. client.cwd .. busy .. ")"
	end
	return "daemon for " .. client.cwd .. " is dead; will restart on next use"
end

function M.setup(opts)
	opts = opts or {}
	if opts.command then
		config.command = opts.command
	end
	if opts.args then
		config.args = opts.args
	end
	if opts.timeout_ms then
		config.timeout_ms = opts.timeout_ms
	end
	if opts.tools ~= nil then
		config.tools = opts.tools
	end
end

return M
