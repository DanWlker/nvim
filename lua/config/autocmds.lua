vim.api.nvim_create_autocmd('TextYankPost', {
  desc = 'Highlight when yanking (copying) text',
  group = vim.api.nvim_create_augroup('danwlker/highlight-yank', { clear = true }),
  -- Wrapped: hl_op(opts) would read the autocmd args' `event` string as its event table
  callback = function() vim.hl.hl_op() end,
})

-- resize splits if window got resized
vim.api.nvim_create_autocmd({ 'VimResized' }, {
  group = vim.api.nvim_create_augroup('danwlker/resize-splits', { clear = true }),
  callback = function()
    local current_tab = vim.fn.tabpagenr()
    vim.cmd('tabdo wincmd =')
    vim.cmd('tabnext ' .. current_tab)
  end,
})

vim.api.nvim_create_autocmd('ModeChanged', {
  pattern = '*',
  callback = function()
    local mode = vim.fn.mode()
    vim.o.hlsearch = not mode:match('[ivV\22]')
  end,
  group = vim.api.nvim_create_augroup('danwlker/toggle-hlsearch', { clear = true }),
  desc = 'Show search highlights in normal mode, hide in insert and visual modes',
})

-- Created once here rather than inside the LspAttach callback, which is what
-- made the old inline clear = true destructive.
--
-- clear = false is deliberate: everything in these groups is registered
-- per-buffer from the callback below, so clearing on re-source would drop the
-- handlers for already-attached buffers without re-adding them (LspAttach does
-- not re-fire for live clients). Nothing is added here directly, so keeping
-- them cannot produce duplicates.
local detach_augroup =
  vim.api.nvim_create_augroup('danwlker/lsp-detach', { clear = false })
local highlight_augroup =
  vim.api.nvim_create_augroup('danwlker/lsp-highlight', { clear = false })

vim.api.nvim_create_autocmd('LspAttach', {
  group = vim.api.nvim_create_augroup(
    'danwlker/lsp-attach-lspconfig',
    { clear = true }
  ),
  callback = function(event)
    local map = function(keys, func, desc, mode)
      mode = mode or 'n'
      vim.keymap.set(mode, keys, func, { buffer = event.buf, desc = desc })
    end

    map(
      'K',
      function() vim.lsp.buf.hover({ border = 'rounded' }) end,
      'vim.lsp.buf.hover()'
    )
    map('gD', vim.lsp.buf.declaration, 'vim.lsp.buf.declaration()')

    local client = vim.lsp.get_client_by_id(event.data.client_id)
    -- One set of highlight autocmds per buffer, however many highlight-capable
    -- clients attach; it goes away only when the last of them detaches.
    if
      client
      and client:supports_method('textDocument/documentHighlight', event.buf)
      and #vim.api.nvim_get_autocmds({ group = highlight_augroup, buf = event.buf })
        == 0
    then
      vim.api.nvim_create_autocmd({ 'CursorHold', 'CursorHoldI' }, {
        buf = event.buf,
        group = highlight_augroup,
        callback = function()
          local mode = vim.fn.mode()
          if not mode:match('i') then vim.lsp.buf.document_highlight() end
        end,
      })

      vim.api.nvim_create_autocmd({ 'CursorMoved', 'CursorMovedI', 'ModeChanged' }, {
        buf = event.buf,
        group = highlight_augroup,
        callback = vim.lsp.buf.clear_references,
      })

      vim.api.nvim_create_autocmd('LspDetach', {
        buf = event.buf,
        group = detach_augroup,
        callback = function(event2)
          for _, other in ipairs(vim.lsp.get_clients({ bufnr = event2.buf })) do
            if
              other.id ~= event2.data.client_id
              and other:supports_method('textDocument/documentHighlight', event2.buf)
            then
              return
            end
          end
          vim.lsp.util.buf_clear_references(event2.buf)
          vim.api.nvim_clear_autocmds({ group = highlight_augroup, buf = event2.buf })
          return true -- delete this LspDetach autocmd too
        end,
      })
    end

    -- TODO: revisit https://github.com/neovim/neovim/issues/39477
    -- vim.lsp.codelens.enable(true)

    if client and client:supports_method('textDocument/inlayHint', event.buf) then
      map(
        'grh',
        function()
          vim.lsp.inlay_hint.enable(
            not vim.lsp.inlay_hint.is_enabled({ bufnr = event.buf })
          )
        end,
        'vim.lsp.inlay_hint.enable()'
      )
    end

    if client and client:supports_method('textDocument/documentColor') then
      map(
        'grC',
        function() vim.lsp.document_color.color_presentation() end,
        'vim.lsp.document_color.color_presentation()',
        { 'n', 'x' }
      )
    end
  end,
})
