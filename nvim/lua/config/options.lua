-- Editor options. Leader must be set before plugins load.
vim.g.mapleader = " "
vim.g.maplocalleader = " "

-- No remote plugins use these providers. Without this, opening any Python file
-- runs `python3` through the pyenv shim to probe for pynvim (~1.8s each time).
vim.g.loaded_python3_provider = 0
vim.g.loaded_node_provider = 0
vim.g.loaded_perl_provider = 0
vim.g.loaded_ruby_provider = 0

local o = vim.opt

-- Mirrors the Kiro IDE vim settings
o.clipboard = "unnamedplus" -- every yank/delete uses the macOS clipboard (IDE behavior)
o.ignorecase = true
o.smartcase = true
o.hlsearch = true
o.incsearch = true
o.guicursor = "n-v-c-sm:block,i-ci-ve:ver25,r-cr-o:hor20,t:block" -- solid, no blinking

-- Indentation: 4 spaces by default. 2-space file types are set in
-- after/ftplugin/*.lua. A repo's .editorconfig overrides both.
o.expandtab = true
o.shiftwidth = 4
o.tabstop = 4
o.softtabstop = 4
o.shiftround = true
o.smartindent = true

-- Line numbers: absolute by default, <leader>tn toggles relative
o.number = true
o.relativenumber = false

-- UI
o.termguicolors = true
o.background = "light"
o.mouse = "a"
o.signcolumn = "yes" -- fixed gutter so git and diagnostic signs never shift text
o.cursorline = true
o.laststatus = 3 -- one statusline for the whole screen
o.showmode = false -- the statusline shows the mode
o.cmdheight = 1
o.splitright = true
o.splitbelow = true
o.scrolloff = 8
o.sidescrolloff = 8
o.wrap = false
o.breakindent = true
o.linebreak = true
o.list = true
o.listchars = { tab = "» ", trail = "·", nbsp = "␣" }
o.fillchars = { eob = " ", diff = "╱" }
o.inccommand = "split" -- live preview of :s substitutions
o.pumheight = 12
o.winborder = "rounded"
o.confirm = true
o.updatetime = 250
o.timeoutlen = 400
o.shortmess:append("I") -- no intro screen

-- Files: autosave handles writes; swap files only cause "ATTENTION" prompts
o.swapfile = false
o.undofile = true
o.autoread = true

-- Terraform: Neovim maps *.tf to TinyFugue by default.
-- Compose files get the compound filetype the compose language server expects.
vim.filetype.add({
  extension = { tf = "terraform", tfvars = "terraform-vars", hcl = "hcl" },
  filename = {
    [".terraformrc"] = "hcl",
    ["terraform.rc"] = "hcl",
    ["compose.yaml"] = "yaml.docker-compose",
    ["compose.yml"] = "yaml.docker-compose",
    ["docker-compose.yaml"] = "yaml.docker-compose",
    ["docker-compose.yml"] = "yaml.docker-compose",
  },
  pattern = { ["docker%-compose%..*%.ya?ml"] = "yaml.docker-compose" },
})

-- Experimental 0.12 message/cmdline UI: removes most "Press ENTER" prompts
local ok, ui2 = pcall(require, "vim._core.ui2")
if ok then ui2.enable({}) end

-- netrw is disabled (neo-tree replaces it). neo-tree still clears netrw's
-- autocmd group on startup, so define it empty to avoid a hidden E216.
vim.api.nvim_create_augroup("FileExplorer", { clear = true })
