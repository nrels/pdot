-- vim.opt.relativenumber = true
vim.opt.number = true
vim.opt.linebreak = true
vim.g.loaded_netrw = 1
vim.g.loaded_netrwPlugin = 1
vim.opt.splitbelow = true
vim.opt.splitright = true
vim.opt.timeoutlen = 100 -- show me things FAST
vim.opt.termguicolors = true
vim.opt.guicursor = "n-v-i-c:hor20"

-- plugins
vim.pack.add({
	{ src = "https://github.com/mason-org/mason.nvim" },
	{ src = "https://github.com/mason-org/mason-lspconfig.nvim" },
	{ src = "https://github.com/nvim-treesitter/nvim-treesitter" },
	{ src = "https://github.com/neovim/nvim-lspconfig" },
	{ src = "https://github.com/stevearc/oil.nvim" },
	{ src = "https://github.com/stevearc/conform.nvim" },
	{ src = "https://github.com/folke/tokyonight.nvim" },
	{ src = "https://github.com/folke/which-key.nvim" },
	{ src = "https://github.com/saghen/blink.lib" },
	{ src = "https://github.com/saghen/blink.cmp" },
	{ src = "https://github.com/hedyhli/outline.nvim" },
	{ src = "https://github.com/ibhagwan/fzf-lua" },
	{ src = "https://github.com/sindrets/diffview.nvim" },
	{ src = "https://github.com/nvim-tree/nvim-web-devicons" },
	{ src = "https://github.com/nvim-tree/nvim-tree.lua" },
	{ src = "https://github.com/lewis6991/gitsigns.nvim" },
	{ src = "https://github.com/3rd/image.nvim" },
	{ src = "https://github.com/vague-theme/vague.nvim" },
})

-- vim.cmd.colorschem("luna")

vim.diagnostic.config({
	virtual_text = true, -- Show errors inline
	signs = true, -- Show error icons in the sign column
	update_in_insert = false,
	underline = true,
	severity_sort = true,
})

local wk = require("which-key")

wk.add({
	-- 1. Define the Group Label for <space>d
	{ "<leader>d", group = "Diagnostics", mode = "n" },

	-- 2. Diagnostic Mappings under <space>d
	{
		"<leader>df",
		vim.diagnostic.open_float,
		desc = "show diagnostic under cursor",
		mode = "n",
		silent = true,
	},
	{
		"<leader>dp",
		vim.diagnostic.setqflist,
		desc = "send diagnostics to quickfix",
		mode = "n",
		silent = true,
	},

	-- 3. Navigation Mappings (Outside the prefix group, but still tracked)
	{
		"]d",
		function()
			vim.diagnostic.jump({
				count = 1,
				on_jump = function()
					vim.diagnostic.open_float({ focus = false })
				end,
			})
		end,
		desc = "next diagnostic",
		mode = "n",
	},
	{
		"[d",
		function()
			vim.diagnostic.jump({
				count = -1,
				on_jump = function()
					vim.diagnostic.open_float({ focus = false })
				end,
			})
		end,
		desc = "previous diagnostic",
		mode = "n",
	},
})

vim.opt.foldmethod = "indent"
vim.opt.foldlevelstart = 99 -- set the starting fold depth very high so I can see everything

vim.g.mapleader = " "
-- vim.opt.scrolloffpad = 1
-- vim.opt.scrolloff = 999

require("fzf-lua").setup()

wk.add({
	{ "<leader>s", group = "Search", mode = "n" },
	{
		"<leader><leader>",
		FzfLua.blines,
		desc = "search current buffer lines",
		mode = "n",
		silent = true,
	},
	{
		"<leader>sf",
		FzfLua.files,
		desc = "search files",
		silent = true,
		mode = "n",
	},
	{
		"<leader>sg",
		FzfLua.live_grep,
		desc = "search live grep",
		mode = "n",
		silent = true,
	},
	{
		"<leader>ss",
		FzfLua.lsp_document_symbols,
		desc = "search document symbols",
		mode = "n",
		silent = true,
	},
	{
		"<leader>sa",
		FzfLua.global,
		desc = "search all - global search",
		mode = "n",
		silent = true,
	},
	{
		"<leader>sb",
		FzfLua.buffers,
		desc = "search buffers",
		mode = "n",
		silent = true,
	},
	{
		"<leader>sj",
		FzfLua.jumps,
		desc = "search jumps",
		mode = "n",
		silent = true,
	},
})

vim.keymap.set("n", "gd", FzfLua.lsp_definitions, { desc = "go to definition (lsp)" })

vim.keymap.set("n", "<leader>fc", function()
	vim.cmd.edit(vim.fn.stdpath("config") .. "/init.lua")
end, { desc = "Find (and edit) config file" })

require("mason").setup()
require("mason-lspconfig").setup()

require("oil").setup({
	columns = {
		"icon",
		-- You can customize the format string here
		{ "mtime", format = "%Y-%m-%d %H:%M" },
		-- Other optional columns you might want:
		-- "size",
		-- "permissions",
	},
})
vim.keymap.set("n", "<leader>e", ":e .<return>", { desc = "explore files (oil)" })

-- GIT stuff
require("diffview").setup()

-- merge conflict resolution (diffview). These work while a merge conflict
-- view is open (`:DiffviewOpen` during a merge shows conflicted files);
-- outside the view the diffview actions do nothing.
local dva = require("diffview.actions")

wk.add({
	{ "<leader>gc", group = "Conflicts", mode = "n" },
	{
		"<leader>gcm",
		":DiffviewOpen<return>",
		desc = "open merge conflict view",
		icon = "󰞬",
		mode = "n",
		silent = true,
	},
	{
		"<leader>gcn",
		dva.next_conflict,
		desc = "next conflict",
		mode = "n",
		silent = true,
	},
	{
		"<leader>gcp",
		dva.prev_conflict,
		desc = "previous conflict",
		mode = "n",
		silent = true,
	},
	{
		"<leader>gco",
		dva.conflict_choose("ours"),
		desc = "take ours (under cursor)",
		mode = "n",
		silent = true,
	},
	{
		"<leader>gct",
		dva.conflict_choose("theirs"),
		desc = "take theirs (under cursor)",
		mode = "n",
		silent = true,
	},
	{
		"<leader>gcb",
		dva.conflict_choose("base"),
		desc = "take base (under cursor)",
		mode = "n",
		silent = true,
	},
	{
		"<leader>gca",
		dva.conflict_choose("all"),
		desc = "keep all (under cursor)",
		mode = "n",
		silent = true,
	},
	{
		"<leader>gcx",
		dva.conflict_choose("none"),
		desc = "delete conflict (under cursor)",
		mode = "n",
		silent = true,
	},
	{
		"<leader>gcO",
		dva.conflict_choose_all("ours"),
		desc = "take ours (whole file)",
		mode = "n",
		silent = true,
	},
	{
		"<leader>gcT",
		dva.conflict_choose_all("theirs"),
		desc = "take theirs (whole file)",
		mode = "n",
		silent = true,
	},
	{
		"<leader>gcB",
		dva.conflict_choose_all("base"),
		desc = "take base (whole file)",
		mode = "n",
		silent = true,
	},
	{
		"<leader>gcA",
		dva.conflict_choose_all("all"),
		desc = "keep all (whole file)",
		mode = "n",
		silent = true,
	},
	{
		"<leader>gcX",
		dva.conflict_choose_all("none"),
		desc = "delete conflicts (whole file)",
		mode = "n",
		silent = true,
	},
})

wk.add({
	{ "<leader>g", group = "Git", mode = "n" },
	{
		"<leader>go",
		":DiffviewOpen<return>",
		desc = "open diffview",
		icon = "󰊢",
		mode = "n",
		silent = true,
	},
	{
		"<leader>gc",
		":DiffviewClose<return>",
		desc = "close diffview",
		icon = "󰩈",
		mode = "n",
		silent = true,
	},
	{
		"<leader>gf",
		":DiffviewFileHistory %<return>",
		desc = "file history (current file)",
		icon = "󰋚",
		mode = "n",
		silent = true,
	},
	{
		"<leader>gh",
		":DiffviewFileHistory<return>",
		desc = "repo history",
		icon = "󰋚",
		mode = "n",
		silent = true,
	},
	{
		"<leader>gr",
		":DiffviewRefresh<return>",
		desc = "refresh diffview",
		icon = "󰑐",
		mode = "n",
		silent = true,
	},
	{
		"<leader>gt",
		function()
			-- toggle the file panel without closing the whole view
			local view = require("diffview.lib").get_current_view()
			if view then
				view:toggle_files()
			end
		end,
		desc = "toggle diffview file panel",
		mode = "n",
		silent = true,
	},
})

-- Folding
-- vim.keymap.set("n", "za", { desc = "toggle fold under cursor" })

-- require("snacks").setup({ picker = { enabled = true }, explorer = { enabled = false } })

local cmp = require("blink.cmp")
cmp.build():pwait()
cmp.setup({
	sources = {
		default = { "lsp", "path", "snippets", "buffer" },
	},
	keymap = {
		preset = "default",
		["<C-o>"] = { "show", "hide" },
		["<CR>"] = { "select_and_accept", "fallback" },
	},
	completion = { documentation = { auto_show = true } },
})

vim.lsp.enable("lua_ls")
vim.lsp.config.lua_ls = {
	settings = {
		Lua = {
			diagnostics = {
				globals = { "vim", "FzfLua" },
			},
		},
	},
}

-- vim.lsp.enable("ruff")
vim.keymap.set("n", "<leader>lr", "<cmd>lsp restart<CR>", { desc = "restart lsp" })

-- setting up conform.nvim
-- this plugin actually calls the formatters that I've installed with mason
require("conform").setup({
	formatters_by_ft = {
		lua = { "stylua" },
		-- -- Conform will run multiple formatters sequentially
		python = { "ruff", "black", "pylsp" },
		-- -- You can customize some of the format options for the filetype (:help conform.format)
		-- rust = { "rustfmt", lsp_format = "fallback" },
		-- -- Conform will run the first available formatter
		-- javascript = { "prettierd", "prettier", stop_after_first = true },
	},
	format_on_save = {
		-- These options will be passed to conform.format()
		timeout_ms = 500,
		lsp_format = "fallback",
	},
})

-- tokyonight setup
require("tokyonight").setup({
	-- use the night style
	style = "night",
	-- disable italic for functions
	styles = {
		functions = {},
	},
	-- Change the "hint" color to the "orange" color, and make the "error" color bright red
	on_colors = function(colors)
		colors.hint = colors.orange
		colors.error = "#ff0000"
		colors.bg = "#000000"
		colors.fg = "#dddddd"
	end,
})

-- vim.cmd("colorscheme tokyonight")
require("vague").setup({
	transparent = false, -- If true, background is not set
	bold = true, -- Disable bold globally
	italic = true, -- Disable italic globally
	on_highlights = function(hl, colors) end,
	colors = {
		bg = "#000000",
		inactiveBg = "#1c1c24",
		fg = "#cdcdcd",
		floatBorder = "#878787",
		line = "#252530",
		comment = "#606079",
		builtin = "#b4d4cf",
		func = "#c48282",
		string = "#e8b589",
		number = "#e0a363",
		property = "#c3c3d5",
		constant = "#aeaed1",
		parameter = "#bb9dbd",
		visual = "#333738",
		error = "#d8647e",
		warning = "#f3be7c",
		hint = "#7e98e8",
		operator = "#90a0b5",
		keyword = "#6e94b2",
		type = "#9bb4bc",
		search = "#405065",
		plus = "#7fa563",
		delta = "#f3be7c",
	},
})
vim.cmd.colorscheme("vague")

vim.keymap.set("n", "<leader>it", function()
	vim.api.nvim_put({ os.date() }, "c", true, true)
end, { desc = "insert date timestamp" })

-- UI
require("outline").setup({})
vim.keymap.set("n", "<leader>oo", "<cmd>Outline<CR>", { desc = "toggle outline" })

require("nvim-tree").setup()
-- vim.api.nvim_set_hl(0, "NvimTreeHighlights")

vim.keymap.set("n", "<leader>of", "<cmd>NvimTreeToggle<CR>", { desc = "toggle file tree" })

vim.keymap.set("n", "<leader>oe", vim.diagnostic.setloclist, { desc = "toggle errors panel" })

-- Bindings
-- exit insert mode in terminal mode with escape
vim.keymap.set("t", "<Esc>", [[<C-\><C-n>]])
vim.keymap.set("t", "<C-Space>", [[<C-\><C-n>]])

-- window management
vim.keymap.set("n", "<leader>ws", ":split<return>", { desc = "split window below" })
vim.keymap.set("n", "<leader>wv", ":vsplit<return>", { desc = "split window right" })
vim.keymap.set("n", "<leader>wc", ":close<return>", { desc = "close window" })

vim.keymap.set("n", "<leader>tn", ":tabnext<return>", { desc = "next tab" })
vim.keymap.set("n", "<leader>tp", ":tabprevious<return>", { desc = "previous tab" })
vim.keymap.set("n", "<leader>tc", ":tabnew<return>", { desc = "create tab" })

-- TESTING THIS
vim.api.nvim_create_autocmd("DiagnosticChanged", {
	callback = function()
		vim.diagnostic.setloclist({ open = false })
	end,
})

-- Standard modern Neovim keymap configuration
vim.keymap.set("n", "<leader>rn", vim.lsp.buf.rename, { desc = "code rename symbol" })

-- TESTING
-- Enable autoread to reload files changed outside Neovim
vim.opt.autoread = true

-- TESTING
-- vim.keymap.set('n', '<leader>gd', diffview.open, { desc= 'git diff view'})
--
-- Copy file path / selection reference for pasting into AI chats
local function copy_ref(opts)
	-- "%" is the current buffer's file name; ":." makes it relative to the cwd
	local path = vim.fn.expand("%:.")
	-- ref is what ends up in the clipboard; start with just the path
	local ref = path

	if opts.visual then
		-- '< and '> are only set after leaving visual mode, so read the live selection:
		-- "v" is the line where visual mode was started (the anchor)
		local start_line = vim.fn.line("v")
		-- "." is the line the cursor is on now (the moving end of the selection)
		local end_line = vim.fn.line(".")
		-- if the selection was made upward, swap so start is always the smaller line
		if start_line > end_line then
			start_line, end_line = end_line, start_line
		end
		-- append the range, e.g. "lua/config/keymaps.lua:1:23"
		ref = path .. ":" .. start_line .. ":" .. end_line
	end

	-- ask for an optional free-text note on the command line (Enter to skip)
	local note = vim.fn.input("Prompt (optional): ")
	if note ~= "" then
		-- append the note after the ref, separated by a space
		ref = ref .. " " .. note
	end

	-- write ref into the "+" register, which is the system clipboard
	vim.fn.setreg("+", ref)
	-- show a confirmation message with what was copied
	vim.notify("Copied: " .. ref)
end

-- normal mode: copy just the file path
vim.keymap.set("n", "<leader>cp", function()
	copy_ref({})
end, { desc = "Copy file path" })

-- visual mode: copy the file path plus the selected line range
vim.keymap.set("v", "<leader>cp", function()
	copy_ref({ visual = true })
end, { desc = "Copy file path with line range" })
-- TODO: :set virtualedit=all for navigating

-- TESTING
require("image").setup({
	backend = "kitty",
	tmux_show_only_in_active_window = true, -- Key fix for tmux window/tab bleeding
	editor_only_render_when_focused = true, -- Clears when switching windows/panes})
})

-- pi RPC bridge: Cmd-K scoped edits + :PiStart/:PiStop/:PiStatus
-- (see lua/pi/init.lua header for options and keymaps)
-- this config is deployed via symlinks, so the repo's lua/ dir may not be on
-- the runtimepath; fall back to adding the repo root directly
local ok_pi, pi_mod = pcall(require, "pi")
if not ok_pi then
	vim.opt.runtimepath:append(vim.fs.normalize("~/git/pdot"))
	pi_mod = require("pi")
end
pi_mod.setup({})
