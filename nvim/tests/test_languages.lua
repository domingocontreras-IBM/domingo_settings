local H = require("helpers")
local L = require("lsp_helpers")
local child = H.new_child()

local dir
local extra_words = { "zorblax", "quuxify" }
local T = MiniTest.new_set({
  hooks = {
    pre_case = function()
      dir = H.fixture("languages")
      H.dictionary(extra_words)
      child.setup({ cwd = dir })
    end,
    post_once = child.stop,
  },
})

local function open(file) child.cmd("edit " .. dir .. "/" .. file) end

T["language servers attach"] = MiniTest.new_set({
  parametrize = {
    { "sample.yaml", "yaml", { "yamlls", "codebook" } },
    { "sample.json", "json", { "jsonls" } },
    { "sample.toml", "toml", { "taplo", "codebook" } },
    { "README.md", "markdown", { "marksman", "codebook" } },
    { "main.tf", "terraform", { "terraformls", "tflint" } },
    { "Dockerfile", "dockerfile", { "dockerls" } },
    { "compose.yaml", "yaml.docker-compose", { "docker_compose_language_service", "yamlls" } },
    { "script.sh", "sh", { "bashls", "codebook" } },
    { "sample.lua", "lua", { "lua_ls", "codebook" } },
  },
})

T["language servers attach"]["for file type"] = function(file, filetype, servers)
  open(file)
  H.eq(child.lua_get("vim.bo.filetype"), filetype)
  L.wait_clients(child, servers, 45000)
end

T["treesitter highlighting is active"] = MiniTest.new_set({
  parametrize = {
    { "sample.yaml" },
    { "sample.json" },
    { "sample.toml" },
    { "README.md" },
    { "main.tf" },
    { "Dockerfile" },
    { "script.sh" },
    { "sample.lua" },
  },
})

T["treesitter highlighting is active"]["for file"] = function(file)
  open(file)
  H.eq(child.lua_get("vim.treesitter.highlighter.active[vim.api.nvim_get_current_buf()] ~= nil"), true)
end

T["<leader>cf formats with the expected tool"] = MiniTest.new_set({
  parametrize = {
    { "sample.yaml" },
    { "sample.json" },
    { "README.md" },
    { "sample.toml" },
    { "main.tf" },
    { "script.sh" },
    { "sample.lua" },
  },
})

T["<leader>cf formats with the expected tool"]["for file"] = function(file)
  open(file)
  H.format_and_expect(child, H.tests .. "/fixtures/expected/" .. file)
end

T["hadolint lints Dockerfiles"] = function()
  open("Dockerfile")
  L.wait_diagnostic(child, "hadolint", "latest", 20000)
end

T["spelling is checked in Markdown"] = function()
  open("README.md")
  L.wait_diagnostic(child, "codebook", "recieve")
end

T["the global dictionary words are accepted"] = function()
  local words = { "Zorblax", "quuxify", "kiro" } -- added by H.dictionary, plus one from the example file
  vim.fn.writefile({ "# Notes", "", "We recieve " .. table.concat(words, " ") .. " here." }, dir .. "/words.md")
  open("words.md")
  L.wait_diagnostic(child, "codebook", "recieve")
  local flagged = child.lua([[
    local out = {}
    for _, d in ipairs(vim.diagnostic.get(0)) do
      if (d.source or ""):lower():find("codebook") and not d.message:find("recieve") then table.insert(out, d.message) end
    end
    return out
  ]])
  H.eq(flagged, {})
end

T["all Mason tools are installed"] = function()
  local missing = child.lua([[
    local registry = require("mason-registry")
    local out = {}
    for _, name in ipairs(require("config.tools").mason) do
      if not registry.is_installed(name) then table.insert(out, name) end
    end
    return out
  ]])
  H.eq(missing, {})
end

T["all treesitter parsers are installed"] = function()
  local missing = child.lua([[
    local out = {}
    for _, lang in ipairs(require("config.treesitter").parsers) do
      if not pcall(vim.treesitter.language.add, lang) or not vim.treesitter.language.add(lang) then
        table.insert(out, lang)
      end
    end
    return out
  ]])
  H.eq(missing, {})
end

return T
