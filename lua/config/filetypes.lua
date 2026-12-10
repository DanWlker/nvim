-- Per-filetype setup. Each lang module installs and sets up its plugins on the
-- first matching buffer; require() caches it, so setup runs only once.
local langs = {
  c = 'lang.c',
  cpp = 'lang.c',
  objc = 'lang.c',
  objcpp = 'lang.c',
  csv = 'lang.csv',
  tsv = 'lang.csv',
  markdown = 'lang.markdown',
}

vim.api.nvim_create_autocmd('FileType', {
  group = vim.api.nvim_create_augroup('danwlker/filetypes', { clear = true }),
  pattern = vim.list_extend(vim.tbl_keys(langs), { 'toml' }),
  callback = function(ev)
    if ev.match == 'toml' then
      -- Checked per buffer, so a Cargo.toml opened after some other .toml still
      -- loads crates.nvim.
      -- NOTE: not 'lang.cargo.toml' -- require maps dots onto directory
      -- separators, so a file named cargo.toml.lua can never be reached.
      if vim.fs.basename(ev.file) == 'Cargo.toml' then require('lang.cargo_toml') end
      return
    end

    require(langs[ev.match])
    -- csvview is enabled per buffer, unlike the one-time setup above.
    if ev.match == 'csv' or ev.match == 'tsv' then
      require('csvview').enable(ev.buf)
    end
  end,
})
