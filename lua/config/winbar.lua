local folder_icon = require('helper.icons').misc.folder

-- Special folders that get shown as a prefix instead of the full path. These
-- never change, so build and normalize them once rather than on every redraw.
-- CWD is handled separately in Winbar() because it can change at runtime.
---@type table<string, string>
local static_dirs = {}
for dir_name, dir_path in pairs({
  HOME = vim.env.HOME,
  XDG_CONFIG = vim.env.XDG_CONFIG_HOME,
  DOTFILES = (vim.env.HOME or '') .. '/.dotfiles',
  PROJECTS = (vim.env.HOME or '') .. '/projects',
}) do
  if dir_path ~= '' then static_dirs[dir_name] = vim.fs.normalize(dir_path) end
end

--- Window bar that shows the current file path (in a fancy way).
---@return string
function _G.Winbar()
  if vim.fn.win_gettype(0) == 'popup' then
    vim.wo.winbar = nil
    return ''
  end

  -- Get the path and expand variables.
  local path = vim.fs.normalize(vim.fn.expand('%:p') --[[@as string]])

  -- No special styling for diff views.
  if vim.startswith(path, 'diffview') then
    return string.format('%%#Winbar#%s', path)
  end

  -- Replace slashes by arrows.
  local separator = ' %#WinbarSeparator# '

  local prefix, prefix_path = '', ''

  -- `~/projects-old` must not count as being inside `~/projects`.
  local function is_inside(dir)
    return path == dir or vim.startswith(path, dir .. '/')
  end

  -- For some special folders, add a prefix instead of the full path (making
  -- sure to pick the longest prefix).
  for dir_name, dir_path in pairs(static_dirs) do
    if is_inside(dir_path) and #dir_path > #prefix_path then
      prefix, prefix_path = dir_name, dir_path
    end
  end
  local cwd = vim.uv.cwd()
  if cwd then
    cwd = vim.fs.normalize(cwd)
    if is_inside(cwd) and #cwd > #prefix_path then
      prefix, prefix_path = 'CWD', cwd
    end
  end
  if prefix ~= '' then
    path = path:gsub('^' .. vim.pesc(prefix_path), '')
    prefix = string.format('%%#WinBarDir#%s %s%s', folder_icon, prefix, separator)
  end
  -- If the window gets too narrow, shorten the path
  if vim.api.nvim_win_get_width(0) < math.floor(vim.o.columns / 3) then
    path = vim.fn.pathshorten(path)
  end

  -- Remove leading slash.
  path = path:gsub('^/', '')
  -- return table.concat {
  --   ' ',
  --   prefix,
  --   table.concat(
  --     vim
  --       .iter(vim.split(path, '/'))
  --       :map(function(segment)
  --         return string.format('%%#Winbar#%s', segment)
  --       end)
  --       :totable(),
  --     separator
  --   ),
  -- }

  -- local thing = vim.api.nvim_win_get_config(0).relative ~= ''
  -- local second_thing = vim.api.nvim_get_option_value('buftype', {})

  return table.concat({
    '%=',
    -- '%#WinBarEndSeparators#',
    '%#WinBarIndDir# ',
    prefix,
    table.concat(
      vim
        .iter(vim.split(path, '/'))
        :map(function(segment)
          -- return string.format('%%#Winbar#%s', segment)
          return string.format('%%#WinBarIndDir#%s', (segment:gsub('%%', '%%%%')))
        end)
        :totable(),
      separator
    ),
    '%#WinBarIndDir# ',
    -- '%#WinBarEndSeparators#',
    '%=',
  })
end

vim.api.nvim_create_autocmd('BufWinEnter', {
  -- Thanks Maria <3
  group = vim.api.nvim_create_augroup('danwlker/winbar', { clear = true }),
  desc = 'Attach winbar',
  callback = function(args)
    if
      vim.api.nvim_win_get_config(0).zindex -- Floating window
      or not (vim.bo[args.buf].buftype == '') -- Not a normal buffer
      or vim.api.nvim_buf_get_name(args.buf) == '' -- Does not have a file name
      or vim.wo[0].diff -- In diff mode
    then
      return
    end

    vim.wo.winbar = '%{%v:lua.Winbar()%}'
  end,
})
