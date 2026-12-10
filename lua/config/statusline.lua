local icons = require('helper.icons')

-- Don't show the command that produced the quickfix list.
vim.g.qf_disable_statusline = 1

-- Show the mode in my custom component instead.
vim.o.showmode = false
vim.o.ruler = false

--- Keeps track of the highlight groups I've already created.
---@type table<string, boolean>
local statusline_hls = {}
vim.api.nvim_create_autocmd('ColorScheme', {
  group = vim.api.nvim_create_augroup('danwlker/statusline-hls', { clear = true }),
  desc = ':colorscheme clears the groups made below, so forget them',
  callback = function() statusline_hls = {} end,
})

---@param hl string
---@return string
local function get_or_create_hl(hl)
  local hl_name = 'Statusline' .. hl

  if not statusline_hls[hl] then
    -- If not in the cache, create the highlight group using the icon's foreground color
    -- and the statusline's background color.
    local bg_hl = vim.api.nvim_get_hl(0, { name = 'StatusLine' })
    local fg_hl = vim.api.nvim_get_hl(0, { name = hl })

    if not bg_hl.bg or not fg_hl.fg then return '' end

    vim.api.nvim_set_hl(
      0,
      hl_name,
      { bg = ('#%06x'):format(bg_hl.bg), fg = ('#%06x'):format(fg_hl.fg) }
    )
    statusline_hls[hl] = true
  end

  return hl_name
end

-- Note that: \19 = ^S and \22 = ^V.
---@type table<string, string>
local mode_to_str = {
  ['n'] = 'NORMAL',
  ['no'] = 'OP-PENDING',
  ['nov'] = 'OP-PENDING',
  ['noV'] = 'OP-PENDING',
  ['no\22'] = 'OP-PENDING',
  ['niI'] = 'NORMAL',
  ['niR'] = 'NORMAL',
  ['niV'] = 'NORMAL',
  ['nt'] = 'NORMAL',
  ['ntT'] = 'NORMAL',
  ['v'] = 'VISUAL',
  ['vs'] = 'VISUAL',
  ['V'] = 'VISUAL',
  ['Vs'] = 'VISUAL',
  ['\22'] = 'VISUAL',
  ['\22s'] = 'VISUAL',
  ['s'] = 'SELECT',
  ['S'] = 'SELECT',
  ['\19'] = 'SELECT',
  ['i'] = 'INSERT',
  ['ic'] = 'INSERT',
  ['ix'] = 'INSERT',
  ['R'] = 'REPLACE',
  ['Rc'] = 'REPLACE',
  ['Rx'] = 'REPLACE',
  ['Rv'] = 'VIRT REPLACE',
  ['Rvc'] = 'VIRT REPLACE',
  ['Rvx'] = 'VIRT REPLACE',
  ['c'] = 'COMMAND',
  ['cv'] = 'VIM EX',
  ['ce'] = 'EX',
  ['r'] = 'PROMPT',
  ['rm'] = 'MORE',
  ['r?'] = 'CONFIRM',
  ['!'] = 'SHELL',
  ['t'] = 'TERMINAL',
}

--- Current mode.
---@return string
local function mode_component()
  -- Get the respective string to display.
  local mode = mode_to_str[vim.api.nvim_get_mode().mode] or 'UNKNOWN'

  -- Set the highlight group.
  local hl = 'Other'
  if mode:find('NORMAL') then
    hl = 'Normal'
  elseif mode:find('PENDING') then
    hl = 'Pending'
  elseif mode:find('VISUAL') then
    hl = 'Visual'
  elseif mode:find('INSERT') or mode:find('SELECT') then
    hl = 'Insert'
  elseif mode:find('COMMAND') or mode:find('TERMINAL') or mode:find('EX') then
    hl = 'Command'
  end

  if vim.o.columns < 115 then
    mode = mode:sub(1, 1) -- N, I, V, C...
  end

  -- Construct the bubble-like component.
  return table.concat({
    string.format('%%#StatuslineModeSeparator%s# ', hl),
    string.format('%%#StatuslineMode%s#%s', hl, mode),
    string.format('%%#StatuslineModeSeparator%s#', hl),
  })
end

--- Git status (if any).
---@return string
local function git_component()
  if vim.o.columns < 110 then return '' end

  local head = vim.b.minigit_summary_string
  if not head or head == '' then return '' end

  return string.format(' %s', head)
end

local dap = require('dap')

--- The current debugging status (if any).
---@return string?
local function dap_component()
  local status = dap.status()
  if status == '' then return nil end

  return string.format(
    '%%#%s#%s  %s',
    get_or_create_hl('DapUIRestart'),
    icons.misc.bug,
    status
  )
end

--- Running LSP progress tasks, oldest first. Keyed by client and token so one
--- server finishing doesn't hide another that is still running.
---@type { key: string, client: string, title: string }[]
local running_progress = {}

vim.api.nvim_create_autocmd('LspProgress', {
  group = vim.api.nvim_create_augroup('danwlker/statusline', { clear = true }),
  desc = 'Update LSP progress in statusline',
  pattern = { 'begin', 'end' },
  callback = function(args)
    -- This should in theory never happen, but I've seen weird errors.
    if not args.data then return end

    local key = args.data.client_id .. ':' .. tostring(args.data.params.token)
    running_progress = vim.tbl_filter(
      function(task) return task.key ~= key end,
      running_progress
    )

    local value = args.data.params.value
    -- The client can already be gone if it exited while progress was in flight
    local client = vim.lsp.get_client_by_id(args.data.client_id)
    if value.kind == 'begin' and client and value.title then
      table.insert(
        running_progress,
        { key = key, client = client.name, title = value.title }
      )
      vim.cmd.redrawstatus()
    else
      -- Wait a bit before clearing the status.
      vim.defer_fn(function() vim.cmd.redrawstatus() end, 3000)
    end
  end,
})
--- The most recent LSP progress task that is still running.
---@return string|nil
local function lsp_progress_component()
  local task = running_progress[#running_progress]
  if not task then return nil end

  -- Avoid noisy messages while typing.
  if vim.startswith(vim.api.nvim_get_mode().mode, 'i') then return nil end

  return table.concat({
    '%#StatuslineSpinner#󱥸 ',
    string.format('%%#StatuslineTitle#%s  ', task.client),
    string.format('%%#StatuslineItalic#%s...', task.title),
  })
end

-- Special icons for some filetypes.
local special_icons = {
  DiffviewFileHistory = { icons.misc.git, 'Number' },
  DiffviewFiles = { icons.misc.git, 'Number' },
  ['dap-view'] = { icons.misc.bug, 'DapUIRestart' },
  ['dap-view-term'] = { icons.misc.bug, 'DapUIRestart' },
  ['dap-view-help'] = { icons.misc.bug, 'DapUIRestart' },
  ['dap-repl'] = { icons.misc.bug, 'DapUIRestart' },
  gitcommit = { icons.misc.git, 'Number' },
  gitrebase = { icons.misc.git, 'Number' },
  qf = { icons.misc.search, 'Conditional' },
}

--- The buffer's filetype.
---@return string
local function filetype_component()
  local filetype = vim.bo.filetype
  if filetype == '' then filetype = '[No Name]' end

  local icon, icon_hl
  if special_icons[filetype] then
    icon, icon_hl = unpack(special_icons[filetype])
  else
    local buf_name = vim.api.nvim_buf_get_name(0)
    -- local name, ext = vim.fn.fnamemodify(buf_name, ':t'), vim.fn.fnamemodify(buf_name, ':e')

    -- icon, icon_hl = devicons.get(name, ext)
    icon, icon_hl = MiniIcons.get('file', buf_name)
    if not icon then
      -- icon, icon_hl = devicons.get_icon_by_filetype(filetype, { default = true })
      icon, icon_hl = MiniIcons.get('filetype', filetype)
    end
  end
  icon_hl = get_or_create_hl(icon_hl)

  return string.format('%%#%s#%s %%#StatuslineTitle#%s', icon_hl, icon, filetype)
end

--- File-content encoding for the current buffer.
---@return string
local function encoding_component()
  local encoding = vim.bo.fileencoding
  return encoding ~= ''
      and string.format('%%#StatuslineModeSeparatorOther# %s', encoding)
    or ''
end

--- The current line, total line count, and column position.
---@return string
local function position_component()
  local line = vim.fn.line('.')
  -- local line_count = vim.api.nvim_buf_line_count(0)
  local col = vim.fn.virtcol('.')

  -- return table.concat {
  --   '%#StatuslineItalic#l: ',
  --   string.format('%%#StatuslineTitle#%d', line),
  --   string.format('%%#StatuslineItalic#/%d c: %d', line_count, col),
  -- }
  -- return table.concat {
  --   string.format('%%#StatuslineLineCol# %d:%d ', line, col),
  --   string.format('%%#StatuslineLineCount# %d', line_count),
  -- }
  return table.concat({
    string.format('%%#StatuslineLineItalic#[%d:%d]', line, col),
    -- string.format('%%#StatuslineLineTitle#[%d]', line_count),
  })
end

-- scrollbar ---------------------------------------------
local SBAR =
  { '▔', '🮂', '🬂', '🮃', '▀', '▄', '▃', '🬭', '▂', '▁' }
local function hl_str(hl, str) return '%#' .. hl .. '#' .. str .. '%*' end
local function scrollbar_component()
  local cur = vim.api.nvim_win_get_cursor(0)[1]
  local total = vim.api.nvim_buf_line_count(0)
  local idx = math.floor((cur - 1) / total * #SBAR) + 1
  return hl_str('Substitute', SBAR[idx]:rep(2))
end

-- cwd ---------------------------------------------
local function cwd_component()
  local cwd = vim.fn.fnamemodify(vim.uv.cwd() or '', ':~')

  if vim.o.columns < 95 then cwd = vim.fn.pathshorten(cwd) end

  return '%#StatusLine#' .. icons.misc.folder .. ' ' .. cwd:gsub('%%', '%%%%') .. ' '
end

--- Renders the statusline.
---@return string
function _G.StatusLine()
  ---@param components string[]
  ---@return string
  local function concat_components(components)
    return vim.iter(components):skip(1):fold(
      components[1],
      function(acc, component)
        return #component > 0 and string.format('%s   %s', acc, component) or acc
      end
    )
  end

  return table.concat({
    concat_components({
      mode_component(),
      git_component(),
      (dap_component() or lsp_progress_component() or cwd_component() or ''),
    }),
    '%#StatusLine#%=%<',
    concat_components({
      vim.diagnostic.status(),
      filetype_component(),
      encoding_component(),
      position_component(),
      -- M.scrollbar_component(),
    }),
    ' ',
  })
end

vim.o.statusline = '%!v:lua.StatusLine()'
