require("mason").setup()
require("mason-lspconfig").setup()

vim.lsp.config("*", {
  capabilities = vim.tbl_deep_extend(
    "force",
    vim.lsp.protocol.make_client_capabilities(),
    require("blink.cmp").get_lsp_capabilities()
  ),
})

local servers = { "gopls", "phpantom_lsp", "lua_ls", "tailwindcss", "vtsls" }
vim.lsp.enable(servers)

require("mason-tool-installer").setup {
  ensure_installed = vim.iter({ servers, { "prettierd", "stylua" } }):flatten():totable(),
}

vim.diagnostic.config {
  update_in_insert = false,
  severity_sort = true,
  float = { border = "rounded", source = "if_many" },
  underline = { severity = { min = vim.diagnostic.severity.WARN } },
  signs = { text = { ERROR = "", WARN = "", INFO = "", HINT = "" } },
}

local highlight_group = vim.api.nvim_create_augroup("custom-lsp-highlight", { clear = true })

vim.api.nvim_create_autocmd("LspAttach", {
  callback = function(event)
    local builtin = require "telescope.builtin"
    local map = function(lhs, rhs, desc)
      vim.keymap.set("n", lhs, rhs, { buf = event.buf, desc = desc })
    end
    map("gd", builtin.lsp_definitions, "Go to definition")
    map("grr", builtin.lsp_references, "Go to references")
    map("gri", builtin.lsp_implementations, "Go to implementation")
    map("grt", builtin.lsp_type_definitions, "Go to type definition")
    map("gO", builtin.lsp_document_symbols, "Document symbols")

    local client = vim.lsp.get_client_by_id(event.data.client_id)
    if client and client:supports_method("textDocument/documentHighlight", event.buf) then
      vim.api.nvim_create_autocmd({ "CursorHold", "CursorHoldI" }, {
        buf = event.buf,
        group = highlight_group,
        callback = vim.lsp.buf.document_highlight,
      })
      vim.api.nvim_create_autocmd({ "CursorMoved", "CursorMovedI" }, {
        buf = event.buf,
        group = highlight_group,
        callback = vim.lsp.buf.clear_references,
      })
    end
  end,
})

vim.api.nvim_create_autocmd("LspDetach", {
  callback = function(event)
    vim.lsp.buf.clear_references()
    vim.api.nvim_clear_autocmds { group = highlight_group, buf = event.buf }
  end,
})
