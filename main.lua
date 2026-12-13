--- @since 26.9.1
--- @sync entry
--- @sync peek

local M = {}


local function matches(value, patterns)
  for _, pattern in ipairs(patterns) do
    local ok, result = pcall(string.match, value, pattern)
    if ok and result ~= nil then
      return true
    end
  end
  return false
end

local function is_hidden(state, file)
  if not state.enabled or not file then
    return false
  end

  local path = tostring(file.url)
  return state.paths[path] == true
      or matches(file.name, state.patterns)
      or matches(path, state.path_patterns)
end

local function filter(state, files)
  local result = {}
  for _, file in ipairs(files) do
    if not is_hidden(state, file) then
      result[#result + 1] = file
    end
  end
  return result
end

local function proxy(state, pane)
  if not state.enabled or not pane._folder then
    return pane
  end

  return setmetatable({
    _folder = setmetatable({
      window = filter(state, pane._folder.window),
    }, {
      __index = pane._folder,
    }),
  }, {
    __index = pane,
  })
end

local function move(state, step)
  if not state.enabled then
    ya.emit("arrow", { step })
    return
  end

  local folder = cx.active.current
  local files = folder.files
  local cursor = folder.cursor + 1
  local direction = step > 0 and 1 or -1
  local remaining = math.abs(step)
  local target = cursor

  for i = cursor + direction,
  direction > 0 and #files or 1,
  direction
  do
    if not is_hidden(state, files[i]) then
      target = i
      remaining = remaining - 1
      if remaining == 0 then
        break
      end
    end
  end

  if target ~= cursor then
    ya.emit("arrow", { target - cursor })
  end
end

local function leave_hidden_hover(state)
  local folder = cx.active.current
  local cwd = tostring(folder.cwd)
  local cursor = folder.cursor + 1
  local files = folder.files
  local count = #files

  if count == 0 then
    state.last_pos = nil
    return
  end

  local previous = state.last_pos
  local direction = 1

  if previous and previous.cwd == cwd then
    local prev = previous.cursor
    if prev == 1 and cursor == count then
      direction = -1
    elseif prev == count and cursor == 1 then
      direction = 1
    elseif cursor < prev then
      direction = -1
    end
  end

  if not is_hidden(state, folder.hovered) then
    state.last_pos = {
      cwd = cwd,
      cursor = cursor,
    }
    return
  end

  for step = 1, count - 1 do
    local index = (cursor - 1 + direction * step) % count + 1
    if not is_hidden(state, files[index]) then
      ya.emit("arrow", { index - cursor })
      return
    end
  end
end

local function patch_pane(state, component)
  local redraw = component.redraw
  local click = component.click
  function component:redraw()
    return redraw(proxy(state, self))
  end

  if click then
    function component:click(event, up)
      return click(proxy(state, self), event, up)
    end
  end
end

function M:setup(opts)
  opts = opts or {}
  self.enabled = opts.enabled ~= false
  self.patterns = opts.patterns or {}
  self.path_patterns = opts.path_patterns or {}
  self.paths = {}

  for _, path in ipairs(opts.paths or {}) do
    self.paths[path] = true
  end

  if self.initialized then
    return
  end

  self.initialized = true
  local state = self
  patch_pane(state, Parent)
  patch_pane(state, Current)
  patch_pane(state, Marker)

  local preview_click = Preview.click

  function Preview:click(event, up)
    if is_hidden(state, cx.active.current.hovered) then
      return
    end
    return preview_click(proxy(state, self), event, up)
  end

  function Current:scroll(_, step)
    move(state, step)
  end

  for _, name in ipairs({ "name", "length", "perm" }) do
    local original = Status[name]
    Status[name] = function(status)
      if is_hidden(state, status._current.hovered) then
        return ""
      end
      return original(status)
    end
  end

  ps.sub("cd", function()
    leave_hidden_hover(state)
  end)
  ps.sub("hover", function()
    leave_hidden_hover(state)
  end)

  rt.plugin.previewers:insert(1, {
    mime = "folder/*",
    run = "exclude",
  })
end

function M:peek(job)
  if not self.enabled then
    return require("folder"):peek(job)
  end

  local folder = cx.active.preview.folder
  if is_hidden(self, job.file) then
    return ya.preview_widget(
      job,
      ui.Text(""):area(job.area)
    )
  end

  if not folder
      or folder.cwd ~= job.file.url
      or #folder.files == 0
      or job.skip > math.max(0, #folder.files - job.area.h)
  then
    return require("folder"):peek(job)
  end

  local left, right = {}, {}
  for _, file in ipairs(filter(self, folder.window)) do
    local entity = Entity:new(file)
    local line = entity:redraw()
    local mode = Linemode:new(file):redraw()
    local max = math.max(0, job.area.w - mode:width())
    left[#left + 1] = line:truncate {
      max = max,
      ellipsis = entity:ellipsis(max),
    }
    right[#right + 1] = mode
  end

  local marker_area = job.area({
    x = math.max(0, job.area.x - 1)
  })

  ya.preview_widget(job, {
    ui.List(left):area(job.area),
    ui.Text(right):area(job.area):align(ui.Align.RIGHT),
    table.unpack(Marker:new(marker_area, folder):redraw()),
  })
end

function M:seek(job)
  if not is_hidden(self, job.file) then
    require("folder"):seek(job)
  end
end

function M:entry(job)
  local action = job.args[1] or "toggle"

  if action == "move" then
    return move(self, tonumber(job.args[2]) or 1)
  elseif action == "toggle" then
    self.enabled = not self.enabled
  elseif action == "hide" then
    self.enabled = true
  elseif action == "show" then
    self.enabled = false
  else
    return ya.notify({
      level = "warn",
      title = "Exclude",
      content = string.format("Unknown action `%s`, expected one of: toggle, hide, show, move", action)
    })
  end

  leave_hidden_hover(self)
  ya.emit("peek", { force = true })
  ui.render()
end

return M
