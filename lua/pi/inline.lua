-- Cmd-K style scoped edits via the pi RPC daemon
--
-- Flow: visual selection -> <leader>pk -> instruction prompt -> pi is asked
-- for a replacement snippet limited to the file and line range -> the result
-- is shown as a native neovim diff (current selection vs proposal) in a
-- split -> accept applies the replacement, reject keeps the original.

local rpc = require("pi.rpc")

local M = {}

local config = {
	-- buffer-relative display, still explicit in the prompt
	split_direction = "rightbelow vsplit",
}

local session = nil -- { bufnr, orig_win, diff_win, pbuf, start_line, end_line }

local function notify(msg, level)
	vim.notify(msg, level or vim.log.levels.INFO, { title = "pi" })
end

-- visual mode marks are only reliable after leaving the mode: "v" is the
-- anchor, "." the moving end; swap so start <= end (same trick used for
-- <leader>cp in init.lua)
local function get_visual_line_range()
	local start_line = vim.fn.line("v")
	local end_line = vim.fn.line(".")
	if start_line > end_line then
		start_line, end_line = end_line, start_line
	end
	return start_line, end_line
end

local function extract_snippet(text)
	if not text or text == "" then
		return nil
	end
	-- LAST non-empty fenced code block; dot (.) matches newlines in Lua
	-- patterns. The final answer is the last block; an earlier block is often
	-- just an example the model echoed in prose.
	local last
	for block in text:gmatch("```[%w+#._-]*\r?\n(.-)\r?\n?```") do
		if block and block:match("%S") then -- ignore whitespace-only blocks
			last = block
		end
	end
	return last
end

local function teardown_diff(restore_cursor)
	if not session then
		return
	end
	pcall(vim.cmd, "diffoff!")
	if session.diff_win and vim.api.nvim_win_is_valid(session.diff_win) then
		vim.api.nvim_win_close(session.diff_win, true)
	end
	if restore_cursor and session.orig_win and vim.api.nvim_win_is_valid(session.orig_win) then
		vim.api.nvim_set_current_win(session.orig_win)
	end
	session = nil
end

local function accept()
	if not session or not vim.api.nvim_buf_is_valid(session.bufnr) then
		teardown_diff(true)
		return
	end
	local s = session
	-- the scratch holds the FULL proposed buffer; slice out just the proposed
	-- replacement (its position may shift if the line count changed)
	local all = vim.api.nvim_buf_get_lines(s.pbuf, 0, -1, false)
	local proposal = {}
	for i = s.prop_start, s.prop_end do
		table.insert(proposal, all[i])
	end
	-- apply the replacement to exactly the selected range
	vim.api.nvim_buf_set_lines(s.bufnr, s.start_line - 1, s.end_line, false, proposal)
	teardown_diff(true)
	notify("[pi] edit applied (" .. tostring(#proposal) .. " lines replaced)")
end

local function reject()
	teardown_diff(true)
	notify("[pi] edit rejected; original kept")
end

local function show_diff(bufnr, start_line, end_line, proposal)
	local orig_win = vim.api.nvim_get_current_win()
	local pbuf = vim.api.nvim_create_buf(false, true)
	vim.bo[pbuf].buftype = "nofile"
	vim.bo[pbuf].bufhidden = "wipe"
	vim.bo[pbuf].modifiable = true
	vim.bo[pbuf].filetype = vim.bo[bufnr].filetype or "text"
	local plines = vim.split(proposal, "\n", { plain = true })
	-- scratch holds the FULL proposed buffer (original with the range
	-- replaced), so the native diff is scoped to the edited region instead of
	-- showing everything outside the range as deleted
	local orig_lines = vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)
	local full = {}
	for i = 1, start_line - 1 do
		table.insert(full, orig_lines[i])
	end
	vim.list_extend(full, plines)
	for i = end_line + 1, #orig_lines do
		table.insert(full, orig_lines[i])
	end
	vim.api.nvim_buf_set_lines(pbuf, 0, -1, false, full)
	vim.bo[pbuf].modified = false

	session = {
		bufnr = bufnr,
		orig_win = orig_win,
		diff_win = nil,
		pbuf = pbuf,
		start_line = start_line,
		end_line = end_line,
		prop_start = start_line,
		prop_end = start_line + #plines - 1,
	}

	vim.cmd(config.split_direction)
	local diff_win = vim.api.nvim_get_current_win()
	session.diff_win = diff_win
	vim.api.nvim_win_set_buf(diff_win, pbuf)
	-- align both windows on the start of the edited range
	vim.api.nvim_win_set_cursor(diff_win, { start_line, 0 })
	vim.api.nvim_win_set_cursor(orig_win, { start_line, 0 })
	vim.keymap.set("n", "<CR>", accept, { buffer = pbuf, desc = "pi: accept replacement", silent = true })
	vim.keymap.set("n", "q", reject, { buffer = pbuf, desc = "pi: reject, keep original", silent = true })
	vim.keymap.set("n", "<Esc>", reject, { buffer = pbuf, desc = "pi: reject, keep original", silent = true })

	-- native diff between the real buffer and the proposal
	vim.cmd("diffthis")
	vim.api.nvim_set_current_win(orig_win)
	vim.cmd("diffthis")
	vim.api.nvim_set_current_win(diff_win)
	notify("[pi] diff ready - <CR> accept, q/Esc reject")
end

local function run_edit(bufnr, path, start_line, end_line)
	-- pi reads the file from disk; an unsaved buffer would desync the prompt
	if vim.bo[bufnr].modified then
		notify("[pi] warning: buffer has unsaved changes; pi reads the file from disk", vim.log.levels.WARN)
	end
	local instruction = vim.fn.input("pi instruction for " .. path .. ":" .. start_line .. "-" .. end_line .. ": ")
	if not instruction or instruction == "" then
		notify("[pi] cancelled", vim.log.levels.WARN)
		return
	end
	local selected = table.concat(vim.api.nvim_buf_get_lines(bufnr, start_line - 1, end_line, false), "\n")
	local message = table.concat({
		"You are performing a scoped edit requested from a neovim plugin.",
		"",
		"File: " .. path,
		"Line range: " .. start_line .. "-" .. end_line,
		"Current content of that range:",
		"--8<-- selection begin",
		selected,
		"--8<-- selection end",
		"",
		"Instruction: " .. instruction,
		"",
		"Hard rules:",
		"1. The edit is limited to this one file and exactly this line range; do not modify any other file or any lines outside the range.",
		"2. Read the file with your tools if you need surrounding context, but your final answer must only contain the replacement snippet.",
		"3. Reply with ONLY one fenced code block containing the full replacement text for lines " .. start_line .. "-" .. end_line .. ". No prose before or after it.",
	}, "\n")

	notify("[pi] waiting for daemon + model ...")
	rpc.ensure(function(client, err)
		if err then
			notify("[pi] " .. err, vim.log.levels.ERROR)
			return
		end
		client.prompt(message, config.timeout_ms, function(err, text)
			if err then
				notify("[pi] " .. err, vim.log.levels.ERROR)
				return
			end
			local snippet = extract_snippet(text)
			if not snippet or snippet == "" then
				notify("[pi] no fenced replacement snippet in response:\n" .. (text or "<empty>"):sub(1, 300), vim.log.levels.ERROR)
				return
			end
			show_diff(bufnr, start_line, end_line, snippet)
		end)
	end)
end

-- visual-mode entry point (mapped to <leader>pk by default)
function M.cmdk()
	local mode = vim.fn.mode()
	if mode ~= "v" and mode ~= "V" then
		notify("[pi] Cmd-K needs a visual selection", vim.log.levels.WARN)
		return
	end
	local bufnr = vim.api.nvim_get_current_buf()
	local path = vim.api.nvim_buf_get_name(bufnr)
	if path == "" then
		notify("[pi] current buffer has no file name", vim.log.levels.ERROR)
		return
	end
	local start_line, end_line = get_visual_line_range()
	-- leave visual mode first so marks/selection state is settled, then prompt
	vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes("<Esc>", true, false, true), "x", false)
	vim.schedule(function()
		run_edit(bufnr, path, start_line, end_line)
	end)
end

function M.setup(opts)
	opts = opts or {}
	if opts.split_direction then
		config.split_direction = opts.split_direction
	end
	if opts.timeout_ms then
		config.timeout_ms = opts.timeout_ms
	end
end

-- exposed utilities (also used by headless tests)
M.extract_snippet = extract_snippet
M.show_diff = show_diff
M.accept = accept
M.reject = reject

return M
