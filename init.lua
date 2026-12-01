-- Enable faster startup by caching compiled lua modules
vim.loader.enable()

require('config.options')
require('config.keymaps')
require('config.autocmds')
require('config.plugins')
require('config.commands')
require('config.statusline')
require('config.tabline')
require('config.winbar')
require('config.filetypes')
