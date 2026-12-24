-- Rex block that shows a document for review and hands the notes back to bin/rex-reverb.
-- The options name a job directory: job.json comes in, result.json goes out.

local style = rex.tui.style
-- plain ASCII is one cell a byte, and skipping the call keeps long documents inside Rex's draw limit
local function width(text)
  return text:find("[\128-\255]") and rex.text.width(text) or #text
end
local MAX_TEXT = 100

local S = {
  [""] = style{}, b = style{ bold = true }, i = style{ italic = true }, bi = style{ bold = true, italic = true },
  s = style{ dim = true }, dim = style{ dim = true }, link = style{ fg = "blue", underline = true },
  code = style{ fg = "cyan" }, com = style{ dim = true, italic = true }, str = style{ fg = "green" },
  num = style{ fg = "yellow" }, kw = style{ fg = "magenta" }, fn = style{ fg = "blue" }, del = style{ fg = "red" },
  h1 = style{ bold = true, fg = "cyan", underline = true }, h2 = style{ bold = true, fg = "cyan" }, h3 = style{ bold = true, fg = "blue" },
  bar = style{ fg = "cyan", bold = true }, note = style{ fg = "yellow" }, noteb = style{ fg = "yellow", bold = true },
  submit = style{ fg = "green", bold = true }, warn = style{ fg = "red", bold = true }, cursor = style{ reverse = true },
}
local HELP = {
  { "j / k", "next or previous block" }, { "space, page up", "next or previous page" }, { "g / G", "first or last block" },
  { "n / p", "next or previous note" }, {}, { "enter", "write or edit a note, or click the line" }, { "f", "write a note for the whole file" },
  { "d", "delete the note on this block" }, { "shift+enter", "new line inside a note" }, {}, { "s", "submit the review" },
  { "q / esc", "cancel the review" }, { "esc", "close an open note without saving" },
}
local HEAD = { h1 = "h1", h2 = "h2", h3 = "h3", h4 = "h3", h5 = "h3", h6 = "h3", th = "b" }

local function chars(text)
  local out = {}
  for c in text:gmatch(utf8.charpattern) do out[#out + 1] = c end
  return out
end

-- Wraps styled spans at spaces into rows of { {text, style}, ... }; a word wider than the row is cut.
local function wrap(spans, max, base)
  local rows, row, used, word, wordw = {}, {}, 0, {}, 0
  local function add(text, st)
    local last = row[#row]
    if last and last[2] == st then last[1] = last[1] .. text else row[#row + 1] = { text, st } end
  end
  local function newline() rows[#rows + 1] = row; row, used = {}, 0 end
  local function flush()
    if wordw == 0 then return end
    if used > 0 and used + wordw > max then newline() end
    for _, piece in ipairs(word) do
      local w = width(piece[1])
      if used + w <= max then
        add(piece[1], piece[2]); used = used + w
      else
        for _, c in ipairs(chars(piece[1])) do
          local cw = width(c)
          if used + cw > max then newline() end
          add(c, piece[2]); used = used + cw
        end
      end
    end
    word, wordw = {}, 0
  end
  for _, span in ipairs(spans) do
    local st = span[2] ~= "" and span[2] or base or ""
    local pos = 1
    while pos <= #span[1] do
      local a, z = span[1]:find("^[^ \n]+", pos)
      if a then
        local text = span[1]:sub(a, z)
        word[#word + 1] = { text, st }; wordw = wordw + width(text)
        pos = z + 1
      else
        flush()
        if span[1]:sub(pos, pos) == "\n" then newline()
        elseif used < max or st == "cursor" then add(" ", st); used = used + 1 end
        pos = pos + 1
      end
    end
  end
  flush()
  newline()
  return rows
end

local function spans_width(spans)
  local w = 0
  for _, s in ipairs(spans) do w = w + width(s[1]) end
  return w
end

-- Gives each table row its column widths: natural size, then the widest column gives way until the row fits.
local function set_columns(blocks, max)
  local tables = {}
  for _, b in ipairs(blocks) do
    if b.kind == "th" then tables[#tables + 1] = {} end
    if b.cells then
      b.cols = tables[#tables]
      b.cols.pre = width(b.cont)
      for i, cell in ipairs(b.cells) do b.cols[i] = math.max(b.cols[i] or 3, spans_width(cell)) end
    end
  end
  for _, cols in ipairs(tables) do
    local total = cols.pre + 3 * (#cols - 1)
    for _, w in ipairs(cols) do total = total + w end
    while total > max do
      local widest = 1
      for i, w in ipairs(cols) do if w > cols[widest] then widest = i end end
      if cols[widest] <= 4 then cols.narrow = true; break end
      cols[widest] = cols[widest] - 1
      total = total - 1
    end
  end
end

local function block_rows(b, max)
  local rows = {}
  if b.kind == "hr" then return { { { ("─"):rep(max), "dim" } } } end
  if b.cells and not b.cols.narrow then
    local cols, cells, height = b.cols, {}, 1
    for i, cell in ipairs(b.cells) do
      cells[i] = wrap(cell, cols[i], HEAD[b.kind])
      height = math.max(height, #cells[i])
    end
    for n = 1, height do
      local row = { { b.cont, "dim" } }
      for i in ipairs(b.cells) do
        local part = cells[i][n] or {}
        for _, s in ipairs(part) do row[#row + 1] = s end
        if i < #b.cells then row[#row + 1] = { (" "):rep(cols[i] - spans_width(part)) .. " │ ", "dim" } end
      end
      rows[n] = row
    end
    if b.kind == "th" then
      local line = {}
      for i in ipairs(b.cells) do line[i] = ("─"):rep(cols[i]) end
      rows[#rows + 1] = { { b.cont .. table.concat(line, "─┼─"), "dim" } }
    end
    return rows
  end
  local lead, pre, cont, spans = b.kind == "code" and "│ " or "", b.pre, b.cont, b.spans
  -- nesting this deep would push the text out of the pane
  if width(cont) > max / 2 then pre, cont = "… ", "… " end
  if b.cells then
    -- a table with too many columns for the pane becomes running text
    spans = {}
    for i, cell in ipairs(b.cells) do
      if i > 1 then spans[#spans + 1] = { " │ ", "dim" } end
      for _, s in ipairs(cell) do spans[#spans + 1] = s end
    end
  end
  for n, row in ipairs(wrap(spans, max - width(cont .. lead), HEAD[b.kind])) do
    table.insert(row, 1, { (n == 1 and pre or cont), cont:find("▎") and "kw" or "bar" })
    if lead ~= "" then table.insert(row, 2, { lead, "dim" }) end
    rows[n] = row
  end
  return rows
end

-- The line range names a block in its record and is the key of its note.
local function label_of(b) return b.ls == b.le and tostring(b.ls) or b.ls .. "-" .. b.le end

-- Notes that submitting would send, a new one still open in the editor included.
local function note_count(b)
  local ed, n = b.state.editor, 0
  for _ in pairs(b.state.notes) do n = n + 1 end
  if ed and not b.state.notes[ed.key] and table.concat(ed.text):find("%S") then n = n + 1 end
  return n
end

-- The editor's text as rows, with the cursor drawn as a reversed cell.
local function editor_rows(ed, max)
  local spans = {}
  for i, c in ipairs(ed.text) do spans[i] = { c, "" } end
  local at = ed.text[ed.pos]
  if at and at ~= "\n" then spans[ed.pos][2] = "cursor" else table.insert(spans, ed.pos, { " ", "cursor" }) end
  return wrap(spans, max)
end

-- Every line of the page as { segs, idx, first }, idx 0 being the note for the whole file and first a block's first line.
local function layout(b, max)
  local c, st = b.cache, b.state
  if c.max ~= max then
    -- Rex can stop a long draw, and the next one carries on from the last block that was wrapped
    if c.wrapping ~= max then
      set_columns(c.blocks, max)
      c.wrapping, c.wrapped = max, {}
    end
    for i = #c.wrapped + 1, #c.blocks do c.wrapped[i] = block_rows(c.blocks[i], max) end
    c.max = max
  end
  local lines, first, last = {}, {}, {}
  local function push(segs, idx, is_first) lines[#lines + 1] = { segs = segs, idx = idx, first = is_first } end
  local function extras(key, idx, title)
    if st.editor and st.editor.key == key then
      push({ { "╭ ", "note" }, { title, "noteb" } }, idx)
      for _, row in ipairs(editor_rows(st.editor, max - 3)) do
        table.insert(row, 1, { "│ ", "note" })
        push(row, idx)
      end
      push({ { "╰", "note" } }, idx)
    elseif st.notes[key] then
      for _, row in ipairs(wrap({ { st.notes[key], "note" } }, max - 2)) do
        table.insert(row, 1, { "┃ ", "note" })
        push(row, idx)
      end
    end
  end
  extras("file", 0, "Note for the whole file")
  for i, blk in ipairs(c.blocks) do
    if blk.gap and #lines > 0 then push({}) end
    first[i] = #lines + 1
    for n, row in ipairs(c.wrapped[i]) do push(row, i, n == 1) end
    extras(label_of(blk), i, "Note for line " .. label_of(blk))
    last[i] = #lines
  end
  first[0], last[0] = 1, math.max(1, (first[1] or 1) - 1)
  c.lines, c.first, c.last = lines, first, last
end

local function clamp(v, lo, hi) return math.min(hi, math.max(lo, v)) end

local function reveal(b) b.cache.reveal = true end

local function move(b, idx)
  b.state.cur = clamp(idx, 1, #b.cache.blocks)
  reveal(b)
end

local function open_editor(b, idx)
  local key = idx == 0 and "file" or label_of(b.cache.blocks[idx])
  local text = chars(b.state.notes[key] or "")
  b.state.cur = idx
  b.state.editor = { key = key, text = text, pos = #text + 1 }
  reveal(b)
end

local function save_note(b)
  local ed = b.state.editor
  local text = table.concat(ed.text):gsub("%s+$", "")
  b.state.notes[ed.key] = text ~= "" and text or nil
  b.state.editor = nil
  if ed.key == "file" and text == "" then move(b, 1) end
end

local function records(b)
  local out = {}
  local function add(head, text)
    local body = {}
    for line in (text .. "\n"):gmatch("(.-)\n") do body[#body + 1] = line:find("^%s*## ") and " " .. line or line end
    out[#out + 1] = head .. "\n" .. table.concat(body, "\n") .. "\n"
  end
  if b.state.notes.file then add("## " .. b.cache.path .. " (file-level)", b.state.notes.file) end
  for _, blk in ipairs(b.cache.blocks) do
    local label = label_of(blk)
    if b.state.notes[label] then add("## " .. b.cache.path .. ":" .. label .. " ( )", b.state.notes[label]) end
  end
  return table.concat(out, "\n")
end

local function finish(b, outcome)
  -- a page that failed to draw was never read, so it must not come back as a clean review
  if outcome == "submitted" and not b.cache.drawn then return end
  if outcome == "submitted" and b.state.editor then save_note(b) end
  local value = outcome == "submitted" and records(b) or ""
  assert(rex.fs.write(b.options.job .. "/result.json", rex.json.encode{ outcome = outcome, value = value }))
  b:close()
end

local function cancel(b)
  if note_count(b) > 0 then b.cache.confirm = true else finish(b, "dismissed") end
end

local function step_note(b, dir)
  local stops = {}
  if b.state.notes.file then stops[1] = 0 end
  for i, blk in ipairs(b.cache.blocks) do
    if b.state.notes[label_of(blk)] then stops[#stops + 1] = i end
  end
  if #stops == 0 then return end
  local target = dir > 0 and stops[1] or stops[#stops]
  for n = dir > 0 and 1 or #stops, dir > 0 and #stops or 1, dir do
    if (stops[n] - b.state.cur) * dir > 0 then target = stops[n]; break end
  end
  b.state.cur = target
  reveal(b)
end

local function page(b, dir)
  local c = b.cache
  local target = c.first[b.state.cur] + dir * math.max(1, c.height - 2)
  local idx = dir > 0 and #c.blocks or 1
  for i = 1, #c.blocks do
    if c.first[i] >= target then idx = i; break end
  end
  if idx == b.state.cur then idx = idx + dir end
  move(b, idx)
end

local function insert(ed, text)
  for _, c in ipairs(chars((text:gsub("\r\n?", "\n"):gsub("\t", "    ")))) do
    table.insert(ed.text, ed.pos, c)
    ed.pos = ed.pos + 1
  end
end

local function line_edge(ed, dir)
  local p = ed.pos
  if dir < 0 then while p > 1 and ed.text[p - 1] ~= "\n" do p = p - 1 end
  else while p <= #ed.text and ed.text[p] ~= "\n" do p = p + 1 end end
  return p
end

local function line_step(ed, dir)
  local start = line_edge(ed, -1)
  local col = ed.pos - start
  if dir < 0 then
    if start == 1 then ed.pos = 1; return end
    ed.pos = start - 1
    ed.pos = math.min(line_edge(ed, -1) + col, start - 1)
  else
    local stop = line_edge(ed, 1)
    if stop > #ed.text then ed.pos = stop; return end
    ed.pos = stop + 1
    ed.pos = math.min(stop + 1 + col, line_edge(ed, 1))
  end
end

local function editor_key(b, ev)
  local ed, k = b.state.editor, ev.key
  if k == "enter" or k == "cmd+enter" or k == "ctrl+enter" then save_note(b)
  elseif k == "shift+enter" or k == "alt+enter" or k == "ctrl+j" then insert(ed, "\n")
  elseif k == "esc" then
    b.state.editor = nil
    if ed.key == "file" and not b.state.notes.file then move(b, 1) end
  elseif k == "backspace" then
    if ed.pos > 1 then ed.pos = ed.pos - 1; table.remove(ed.text, ed.pos) end
  elseif k == "delete" then table.remove(ed.text, ed.pos)
  elseif k == "alt+backspace" or k == "ctrl+w" then
    while ed.pos > 1 and ed.text[ed.pos - 1]:find("%s") do ed.pos = ed.pos - 1; table.remove(ed.text, ed.pos) end
    while ed.pos > 1 and not ed.text[ed.pos - 1]:find("%s") do ed.pos = ed.pos - 1; table.remove(ed.text, ed.pos) end
  elseif k == "left" then ed.pos = math.max(1, ed.pos - 1)
  elseif k == "right" then ed.pos = math.min(#ed.text + 1, ed.pos + 1)
  elseif k == "up" then line_step(ed, -1)
  elseif k == "down" then line_step(ed, 1)
  elseif k == "home" or k == "ctrl+a" or k == "cmd+left" then ed.pos = line_edge(ed, -1)
  elseif k == "end" or k == "ctrl+e" or k == "cmd+right" then ed.pos = line_edge(ed, 1)
  elseif ev.text then insert(ed, ev.text) end
  reveal(b)
end

local function review_key(b, ev)
  local k, t, cur = ev.key, ev.text, b.state.cur
  if t == "j" or k == "down" then move(b, cur + 1)
  elseif t == "k" or k == "up" then move(b, cur - 1)
  elseif k == "pagedown" or k == "space" then page(b, 1)
  elseif k == "pageup" then page(b, -1)
  elseif k == "home" or t == "g" then move(b, 1)
  elseif k == "end" or t == "G" then move(b, #b.cache.blocks)
  elseif k == "enter" or t == "a" then open_editor(b, cur)
  elseif t == "f" or t == "A" then open_editor(b, 0)
  elseif t == "d" then
    if cur == 0 then b.state.notes.file = nil; move(b, 1) else b.state.notes[label_of(b.cache.blocks[cur])] = nil end
  elseif t == "n" then step_note(b, 1)
  elseif t == "p" then step_note(b, -1)
  elseif t == "?" then b.cache.help = true
  elseif t == "s" then finish(b, "submitted")
  elseif k == "esc" or t == "q" then cancel(b) end
end

local function mouse(b, ev)
  local c = b.cache
  if c.help then
    if ev.kind == "press" then c.help = nil end
  elseif ev.kind == "wheel" then
    b.state.scroll = b.state.scroll + (ev.dy or 0) * 3
  elseif ev.kind ~= "press" or ev.button ~= "left" then return
  elseif ev.y == 1 then
    for _, btn in ipairs(c.buttons) do
      if ev.x >= btn.x and ev.x < btn.x + btn.w then btn.run() end
    end
  elseif ev.y >= 3 and ev.y <= c.height + 2 and not b.state.editor and not c.confirm then
    local line = c.lines[ev.y - 2 + b.state.scroll]
    if line and line.idx then open_editor(b, line.idx) end
  end
  b:redraw()
end

local function draw(b, frame)
  local c, st = b.cache, b.state
  c.drawn = false
  local digits = #tostring(c.total)
  local gutter = digits + 5
  local max = clamp(frame.width - gutter - 2, 10, MAX_TEXT)
  local left = math.max(0, math.floor((frame.width - gutter - max) / 2))
  c.height = math.max(1, frame.height - 4)
  layout(b, max)

  if c.reveal then
    c.reveal = nil
    local top, bottom = c.first[st.cur], c.last[st.cur]
    if st.editor then
      -- keep the row with the cursor on screen when the note is taller than the page
      for n = top, bottom do
        for _, s in ipairs(c.lines[n].segs) do if s[2] == "cursor" then top, bottom = math.max(top, n - 1), math.min(bottom, n + 1) end end
      end
    end
    if bottom > st.scroll + c.height then st.scroll = bottom - c.height end
    if top <= st.scroll then st.scroll = top - 1 end
  end
  st.scroll = clamp(st.scroll, 0, math.max(0, #c.lines - c.height))

  local count = note_count(b)
  c.buttons = {}
  local x = frame.width
  local function button(text, st_name, run)
    x = x - #text
    frame:print(x, 1, S[st_name](text))
    c.buttons[#c.buttons + 1] = { x = x, w = #text, run = run }
    x = x - 3
  end
  button("Cancel", "dim", function() cancel(b) end)
  button(count > 0 and "Submit " .. count .. (count == 1 and " note" or " notes") or "Submit", "submit", function() finish(b, "submitted") end)
  -- a narrow split keeps the file name and the buttons that end the review
  local wide = frame.width >= 60
  if wide then button("File note", "note", function() if not st.editor then open_editor(b, 0) end end) end
  local room = x - 1
  if wide then
    local at_line = (st.cur > 0 and c.blocks[st.cur].ls or 0) .. "/" .. c.total
    room = room - #at_line - 3
    frame:print(room + 4, 1, S.dim(at_line))
  end
  local dir = width(c.dir .. c.name) <= room and c.dir or ""
  frame:print(2, 1, S.dim(dir), S.b(rex.text.truncate(c.name, math.max(1, room - width(dir)))))

  if c.help then
    for n, row in ipairs(HELP) do
      if row[1] then frame:print(left + 2, n + 2, S.b(row[1])); frame:print(left + 19, n + 2, row[2]) end
    end
  end
  for n = 1, c.help and 0 or c.height do
    local line = c.lines[n + st.scroll]
    if not line then break end
    local y, idx = n + 2, line.idx
    if idx and idx == st.cur then frame:print(left + 1, y, S.bar("▌")) end
    if line.first then
      local blk = c.blocks[idx]
      local num = tostring(blk.ls)
      frame:print(left + 2 + digits - #num, y, (idx == st.cur and S.bar or S.dim)(num))
      if st.notes[label_of(blk)] then frame:print(left + 3 + digits, y, S.noteb("✎")) end
    end
    local at = left + gutter + 1
    for _, s in ipairs(line.segs) do
      frame:print(at, y, S[s[2]](s[1]))
      at = at + width(s[1])
    end
  end

  local _, foot = frame:cut_bottom(1)
  _, foot = foot:cut_left(1)
  if c.help then foot:hints{ { key = "any key", label = "back to the document" } }
  elseif c.confirm then foot:print(1, 1, S.warn("Discard " .. count .. (count == 1 and " note?" or " notes?")), S.b("  y"), " discard  ", S.b("n"), " keep reviewing")
  elseif st.editor then foot:hints{ { key = "enter", label = "save" }, { key = "shift+enter", label = "new line" }, { key = "esc", label = "cancel" } }
  else
    foot:hints{
      { key = "enter", label = "note" }, { key = "s", label = "submit" }, { key = "q", label = "cancel" }, { key = "?", label = "help" },
      { key = "j/k", label = "move" }, { key = "f", label = "file note" },
    }
  end
  c.drawn = true
end

rex.block_type{
  name = "com.nurel07.reverb.page",
  title = "Document review",
  description = "Shows a document, takes notes on its lines, and hands them back to rex-reverb.",
  options = { type = "object", properties = { job = { type = "string" } }, required = { "job" } },
  create = function(b)
    local raw = rex.fs.read(b.options.job .. "/job.json")
    if not raw then b:close(); return end -- Rex restored the pane after a reboot had cleared /tmp
    local job, c, st = rex.json.decode(raw), b.cache, b.state
    c.path, c.dir, c.name, c.total, c.blocks = job.path, job.dir, job.name, job.lines, job.blocks
    st.notes, st.cur, st.scroll = st.notes or {}, st.cur or math.min(1, #c.blocks), st.scroll or 0
    b:set_title("Review: " .. c.name)
  end,
  on = {
    mouse = mouse,
    paste = function(b, ev)
      if not b.state.editor then return end
      insert(b.state.editor, ev.text)
      reveal(b)
      b:redraw()
    end,
  },
  key = function(b, ev)
    if b.cache.help then b.cache.help = nil
    elseif b.cache.confirm then
      if ev.text == "y" then finish(b, "dismissed") elseif ev.text == "n" or ev.key == "esc" then b.cache.confirm = nil end
    elseif b.state.editor then editor_key(b, ev)
    else review_key(b, ev) end
    b:redraw()
  end,
  draw = draw,
}
