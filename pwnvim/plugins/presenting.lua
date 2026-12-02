----------------------- PRESENTING --------------------------------
-- presenting.nvim: slideshows from the current buffer (`:Presenting`, `,ns` in markdown).
--
-- Markdown slides are split on `---` (thematic breaks) rather than the plugin's
-- default of headings. We parse the slides ourselves instead of using the
-- plugin's line-pattern splitter because a bare `^---$` pattern also matches:
--   * YAML frontmatter fences (and the plugin's `parse_frontmatter` option drops
--     *every* `---` after the second one, so it can't be used with `---` slides)
--   * `---` lines inside fenced code blocks
--   * setext heading underlines (`Title\n---` is an h2, not a break)
-- Treesitter already knows all of that, so slide boundaries come from
-- `thematic_break` nodes at column 0 written with dashes (`***`/`___` breaks stay
-- inside a slide as visible rules). Other filetypes (org, asciidoc) fall through to
-- the plugin's stock heading-based splitting.

local M = {}

local loaded = false

-- Split a markdown buffer into slides. Returns a list of { text = string, start = row }
-- where `start` is the 0-based buffer row the slide begins on.
M.markdown_slides = function(bufnr)
  local lines = vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)
  local skip = {} -- 0-based rows that are separators or frontmatter

  local ok, parser = pcall(vim.treesitter.get_parser, bufnr, "markdown")
  if ok and parser then
    local root = parser:parse()[1]:root()
    for node in root:iter_children() do
      local srow, _, erow, ecol = node:range()
      if node:type() == "minus_metadata" then
        -- range end is exclusive; if it ends at col 0 the last row isn't part of it
        local last = (ecol == 0) and erow - 1 or erow
        for r = srow, last do skip[r] = true end
      end
    end
    -- thematic breaks can be nested in sections, so walk the whole tree for them
    local query = vim.treesitter.query.parse("markdown", "(thematic_break) @sep")
    for _, node in query:iter_captures(root, bufnr, 0, -1) do
      local srow, scol = node:range()
      if scol == 0 and lines[srow + 1] and lines[srow + 1]:match("^%-%-%-+%s*$") then
        skip[srow] = "sep"
      end
    end
  else
    -- No treesitter parser: fence-aware line scan, frontmatter only at row 0.
    local in_fence, in_front = false, false
    for i, line in ipairs(lines) do
      local r = i - 1
      if r == 0 and line:match("^%-%-%-%s*$") then
        in_front = true
        skip[r] = true
      elseif in_front then
        skip[r] = true
        if line:match("^%-%-%-%s*$") or line:match("^%.%.%.%s*$") then in_front = false end
      elseif line:match("^%s*```") or line:match("^%s*~~~") then
        in_fence = not in_fence
      elseif not in_fence and line:match("^%-%-%-+%s*$") and (r == 0 or lines[i - 1]:match("^%s*$")) then
        skip[r] = "sep"
      end
    end
  end

  local slides, cur, cur_start = {}, {}, nil
  local function flush()
    -- trim blank lines at both ends; drop slides that end up empty
    while #cur > 0 and cur[1]:match("^%s*$") do
      table.remove(cur, 1)
      cur_start = cur_start + 1
    end
    while #cur > 0 and cur[#cur]:match("^%s*$") do table.remove(cur) end
    if #cur > 0 then table.insert(slides, { text = table.concat(cur, "\n"), start = cur_start }) end
    cur, cur_start = {}, nil
  end
  for i, line in ipairs(lines) do
    local r = i - 1
    if skip[r] == "sep" then
      flush()
    elseif not skip[r] then
      cur_start = cur_start or r
      table.insert(cur, line)
    end
  end
  flush()
  return slides
end

local function ensure_loaded()
  if loaded then return end
  vim.cmd("packadd presenting.nvim")
  local presenting = require("presenting")
  presenting.setup({
    options = { width = 80 },
    -- Only used if presenting.start() is called directly on markdown; M.start() below
    -- does its own (smarter) split.
    separator = { markdown = "^%-%-%-+%s*$" },
    keymaps = {
      -- presentation clickers usually send PageDown/PageUp
      ["<PageDown>"] = function() presenting.next() end,
      ["<PageUp>"] = function() presenting.prev() end,
      ["<Right>"] = function() presenting.next() end,
      ["<Left>"] = function() presenting.prev() end,
      ["<Space>"] = function() presenting.next() end,
      ["<Esc>"] = function() presenting.quit() end,
    },
    configure_slide_buffer = function(buf)
      vim.bo[buf].buftype = "nofile"
      vim.bo[buf].bufhidden = "wipe"
      -- tell the markdown FileType autocmd this is a slide, not a note to edit
      vim.b[buf].pwnvim_presenting = true
      vim.bo[buf].filetype = presenting._state.filetype
      vim.bo[buf].modifiable = false
      -- the slide window is current when this runs
      local wo = vim.wo
      wo.spell = false
      wo.number = false
      wo.relativenumber = false
      wo.foldenable = false
      wo.foldcolumn = "0"
      wo.signcolumn = "no"
      wo.wrap = true
      wo.linebreak = true
      wo.conceallevel = 2
    end,
  })
  -- setup() registers its own :Presenting; put ours back so markdown uses our splitter
  M.create_commands()
  loaded = true
end

-- Toggle presenting the current buffer. In markdown, starts on the slide under the cursor.
M.toggle = function()
  ensure_loaded()
  local presenting = require("presenting")
  if presenting._state then
    presenting.quit()
    return
  end

  local ft = vim.bo.filetype
  if ft ~= "markdown" then
    presenting.start()
    return
  end

  local slides = M.markdown_slides(0)
  if #slides == 0 then
    vim.notify("Nothing to present", vim.log.levels.WARN)
    return
  end
  local cursor_row = vim.api.nvim_win_get_cursor(0)[1] - 1
  local current = 1
  for i, s in ipairs(slides) do
    if s.start <= cursor_row then current = i end
  end

  presenting.start()
  local state = presenting._state
  if not state then return end
  state.slides = vim.tbl_map(function(s) return s.text end, slides)
  state.n_slides = #slides
  -- jump via first()/next() so the plugin redraws the slide and footer
  presenting.first()
  for _ = 2, current do presenting.next() end
end

M.create_commands = function()
  vim.api.nvim_create_user_command("Presenting", M.toggle,
    { desc = "Toggle slideshow of current buffer (markdown slides split on ---)" })
end

M.setup = M.create_commands

return M
