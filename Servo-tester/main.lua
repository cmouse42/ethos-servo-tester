-- Servo Tester for FrSky ETHOS (X20RS and other touch radios), ETHOS 1.6 or later
--
-- Provides:
--   * a full-screen widget, "Servo Tester" (the dashboard)
--   * one Lua source per channel, "Servo Tester CH1" .. "Servo Tester CH16"
--
-- ETHOS does not let a script write to a channel directly. Each channel to be
-- tested needs, once per model:
--   1. its source enabled in Model / Lua
--   2. a Free mix with that source as input and that channel as output
--
-- SAFETY: remove props / disconnect motors before testing.
--
-- Free software, released into the public domain (The Unlicense). Use, copy,
-- change and share it for any purpose. Provided "as is", without warranty of
-- any kind. See LICENSE.txt or https://unlicense.org
-- Independent project, not affiliated with or endorsed by FrSky.

local VERSION = "1.1.0"
local CHANNELS = 16

-- Setting limits. Sweep time is held in tenths of a second.
local SWEEP_MIN, SWEEP_MAX = 2, 200        -- 0.2 s .. 20 s, end to end
local RUN_MIN, RUN_MAX = 10, 3600          -- 10 s .. 60 min
local TRAVEL_MIN, TRAVEL_MAX = 10, 100     -- percent

local ARM_WINDOW = 3.0      -- s, second tap must come within this
local ARM_DELAY = 0.3       -- s, and not sooner, so one bouncing tap cannot start a test
local HEARTBEAT = 1.0       -- s, stop if the dashboard is off screen this long
local SOURCE_TIMEOUT = 2.0  -- s, channel is "available" if its source ran this recently
local LINK_LOST = 1.5       -- s without the receiver before a test is stopped
local MAX_DT = 0.25         -- s, longest single step, so a stall never causes a jump

local SWIPE = 20            -- pixels, a finger that moves further is swiping, not tapping

local T_START = TOUCH_START or 16640
local T_END = TOUCH_END or 16641
local T_MOVE = TOUCH_MOVE or 16642
local T_LONG = TOUCH_LONG or 16643

local IDLE, ARMED, RUNNING, CENTERING = 1, 2, 3, 4
local LINK_OK, RF_OFF, NO_RX = 1, 2, 3

-- Shared by the widget and the sources
local st = {
  mode = IDLE,
  pos = 0,          -- commanded position, percent
  dir = 1,
  halves = 0,       -- end points reached
  remaining = 0,
  last = nil,       -- time of last tick
  armedAt = 0,
  beat = -100,      -- last time the dashboard was visible
  message = nil,
  sweep = 20,       -- 2.0 s
  run = 60,
  travel = 100,
  selected = {},    -- [ch] = true
  seen = {},        -- [ch] = time its source last ran
  driving = {},     -- [ch] = true while included in the current run
  link = nil,       -- LINK_OK, RF_OFF, NO_RX, or nil when ETHOS cannot tell
  linked = false,   -- the receiver has been heard during this test
  linkAt = 0,       -- last time it was heard
  lost = false,     -- the last test was stopped because the receiver went away
  fault = {},       -- [ch] = true: driven, but its output did not move
  fbSource = {}, fbMin = {}, fbMax = {}, fbNow = {},
}

local C -- colours, created on first use

local function clamp(v, lo, hi)
  if v < lo then return lo elseif v > hi then return hi end
  return v
end

local function now() return os.clock() end

local function available(ch)
  local t = st.seen[ch]
  return t ~= nil and now() - t < SOURCE_TIMEOUT
end

local function isActive() return st.mode == RUNNING or st.mode == CENTERING end

local function selectedCount()
  local n = 0
  for ch = 1, CHANNELS do
    if st.selected[ch] and available(ch) then n = n + 1 end
  end
  return n
end

---------------------------------------------------------------- engine

local function stopTest(message)
  if st.mode == RUNNING then
    st.mode = CENTERING
    st.message = message
  elseif st.mode == ARMED then
    st.mode = IDLE
  end
end

local function startTest()
  st.driving = {}
  for ch = 1, CHANNELS do
    st.driving[ch] = (st.selected[ch] and available(ch)) or nil
    st.fbMin[ch], st.fbMax[ch] = nil, nil
    st.fault[ch] = nil
  end
  st.mode = RUNNING
  st.pos, st.dir, st.halves = 0, 1, 0
  st.remaining = st.run
  st.message = nil
  st.linked, st.lost = false, false
end

-- Advances the movement. Called from every source and from the widget; only
-- elapsed time matters, so extra calls are harmless.
local function tick()
  local t = now()
  local dt = clamp(t - (st.last or t), 0, MAX_DT)
  st.last = t

  if st.mode == ARMED then
    if t - st.armedAt > ARM_WINDOW then st.mode = IDLE end
  elseif st.mode == RUNNING then
    if t - st.beat > HEARTBEAT then
      stopTest("Stopped: dashboard left")
      return
    end
    st.remaining = st.remaining - dt
    if st.remaining <= 0 then
      st.remaining = 0
      stopTest("Test complete")
      system.playTone(1200, 300)
      return
    end
    -- full sweep = -travel .. +travel in sweep/10 seconds
    local step = (2 * st.travel) / (st.sweep / 10) * dt
    if st.pos > st.travel then st.dir = -1 elseif st.pos < -st.travel then st.dir = 1 end
    local p = st.pos + st.dir * step
    if st.dir > 0 and p >= st.travel then
      st.pos, st.dir, st.halves = st.travel, -1, st.halves + 1
    elseif st.dir < 0 and p <= -st.travel then
      st.pos, st.dir, st.halves = -st.travel, 1, st.halves + 1
    else
      st.pos = p
    end
  elseif st.mode == CENTERING then
    -- at the test speed, but never slower than one second from full travel
    local step = math.max((2 * st.travel) / (st.sweep / 10), 100) * dt
    if math.abs(st.pos) <= step then
      st.pos = 0
      st.driving = {}
      st.mode = IDLE
    elseif st.pos > 0 then
      st.pos = st.pos - step
    else
      st.pos = st.pos + step
    end
  end
end

-- Is a module transmitting, and is a receiver answering? Receivers without
-- telemetry look the same as no receiver, so this warns but never forbids.
local telemetry
local function readLink()
  if model.getModule then
    local found, on = false, false
    for i = 0, 3 do
      local ok, enabled = pcall(function()
        local module = model.getModule(i)
        if module then return module:enable() end
      end)
      if ok and enabled ~= nil then
        found = true
        if enabled ~= false and enabled ~= 0 then on = true end
      end
    end
    if found and not on then return RF_OFF end
  end
  if telemetry == nil then
    local ok, src = pcall(system.getSource,
      {category = CATEGORY_SYSTEM_EVENT, member = SYSTEM_EVENT_TELEMETRY_ACTIVE or TELEMETRY_ACTIVE})
    telemetry = (ok and src) or nil
  end
  if not telemetry then return nil end
  local ok, v = pcall(function() return telemetry:value() end)
  if not ok or v == nil then return nil end
  if v == true or (type(v) == "number" and v > 0) then return LINK_OK end
  return NO_RX
end

local function updateLink()
  local t = now()
  st.link = readLink()
  if st.link == LINK_OK then
    st.linkAt, st.lost = t, st.lost and st.mode ~= RUNNING
    if st.mode == RUNNING then st.linked = true end
  elseif st.mode == RUNNING and st.linked and st.link and t - st.linkAt > LINK_LOST then
    st.lost = true
    stopTest(nil)
  end
end

-- Channel output in microseconds as reported by ETHOS, or nil
local function readFeedback(ch)
  if st.fbSource[ch] == nil then
    local ok, src = pcall(function()
      return system.getSource({category = CATEGORY_CHANNEL, member = ch - 1,
        options = OPTION_CHANNEL_OUTPUT + OPTION_CHANNEL_PWM})
    end)
    st.fbSource[ch] = (ok and src) or false
  end
  local src = st.fbSource[ch]
  if not src then return nil end
  local ok, v = pcall(function() return src:value() end)
  if ok and type(v) == "number" then return v end
  return nil
end

local function updateFeedback()
  for ch = 1, CHANNELS do
    if available(ch) then
      local v = readFeedback(ch)
      st.fbNow[ch] = v
      if v and st.mode == RUNNING and st.driving[ch] then
        st.fbMin[ch] = math.min(st.fbMin[ch] or v, v)
        st.fbMax[ch] = math.max(st.fbMax[ch] or v, v)
        -- no movement over a full sweep there and back: the mix is missing or wrong
        st.fault[ch] = (st.halves >= 2 and st.fbMax[ch] - st.fbMin[ch] < 5) or nil
      end
    end
  end
end

-- Header text naming the channels without output, or nil. The fault stays up
-- after the test, until the next one starts or the channel is tapped.
local function faultText()
  if st.lost then return "RECEIVER LOST: test stopped" end
  if st.link == RF_OFF then return "RF MODULE IS OFF" end
  if st.link == NO_RX then return "NO RECEIVER" end
  local n, first = 0, nil
  for ch = 1, CHANNELS do
    if st.fault[ch] and available(ch) then
      n = n + 1
      first = first or ch
    end
  end
  if n == 0 then return nil end
  if n == 1 then return "CH" .. first .. ": check its Free mix" end
  return n .. " channels: check Free mixes"
end

---------------------------------------------------------------- settings

local function changed()
  if model and model.dirty then model.dirty() end
end

local function sweepStep(v, d)
  local ref = d > 0 and v or v - 1
  local s = ref < 20 and 1 or (ref < 50 and 5 or 10)
  return clamp(v + d * s, SWEEP_MIN, SWEEP_MAX)
end

local function runStep(v, d)
  local ref = d > 0 and v or v - 1
  local s = ref < 60 and 10 or (ref < 300 and 30 or 60)
  return clamp(v + d * s, RUN_MIN, RUN_MAX)
end

local function mmss(s)
  s = math.max(0, math.ceil(s))
  return string.format("%d:%02d", s // 60, s % 60)
end

local function pressStart()
  if st.mode == RUNNING then
    stopTest("Stopped")
  elseif st.mode == IDLE then
    if selectedCount() == 0 then
      st.message = "Select a channel first"
    else
      st.mode, st.armedAt, st.message = ARMED, now(), nil
    end
  elseif st.mode == ARMED and now() - st.armedAt >= ARM_DELAY then
    if selectedCount() > 0 then startTest() else st.mode = IDLE end
  end
end

local function toggleChannel(ch)
  if isActive() then return end -- joining mid-run would make a servo jump
  st.mode = IDLE
  st.message = nil
  st.fault[ch] = nil
  st.lost = false
  st.selected[ch] = (not st.selected[ch]) or nil
  changed()
end

local function toggleAll()
  if isActive() then return end
  st.mode = IDLE
  st.message = nil
  local all = true
  for ch = 1, CHANNELS do
    if available(ch) and not st.selected[ch] then all = false end
  end
  for ch = 1, CHANNELS do
    if available(ch) then st.selected[ch] = (not all) or nil end
  end
  changed()
end

---------------------------------------------------------------- model picture

-- ETHOS only offers pictures that are in its own models folder, and the installer
-- cannot put files there, so the supplied picture is copied when the user asks.
local PICTURE, PICTURE_SIZE = "ServoTest.bmp", 168066
local SCRIPT_FOLDERS = {"SCRIPTS:/Servo-tester/", "/scripts/Servo-tester/", ""}
local MODEL_FOLDERS = {"BITMAPS:/models", "/bitmaps/models"}

local function fileExists(path)
  if os.stat then
    local ok, info = pcall(os.stat, path)
    if ok and info then return true end
  end
  local ok, f = pcall(io.open, path, "rb")
  if ok and f then
    pcall(function() f:close() end)
    return true
  end
  return false
end

-- Copy piece by piece, for ETHOS versions without a working os.copy
local function copyByHand(source, target)
  local total = 0
  local ok, err = pcall(function()
    local from = assert(io.open(source, "rb"))
    local to = assert(io.open(target, "wb"))
    while true do
      local data = from:read(4096)
      if not data or #data == 0 then break end
      to:write(data)
      total = total + #data
    end
    from:close()
    to:close()
  end)
  if ok and total == PICTURE_SIZE then return true end
  if os.remove then pcall(os.remove, target) end
  return false, err or "incomplete file"
end

-- Returns the folder now holding the picture, or nil and the reason
local function copyPicture()
  for _, folder in ipairs(MODEL_FOLDERS) do
    if fileExists(folder .. "/" .. PICTURE) then return folder end
  end
  local source
  for _, folder in ipairs(SCRIPT_FOLDERS) do
    if fileExists(folder .. PICTURE) then
      source = folder .. PICTURE
      break
    end
  end
  if not source then return nil, PICTURE .. " not found in scripts/Servo-tester" end
  local reason
  for _, folder in ipairs(MODEL_FOLDERS) do
    local target = folder .. "/" .. PICTURE
    if os.copy then
      -- as a folder first: a full path could otherwise be taken for a folder name
      pcall(os.copy, source, folder)
      if fileExists(target) then return folder end
      pcall(os.copy, source, target)
      if fileExists(target) then return folder end
    end
    local ok, err = copyByHand(source, target)
    if ok then return folder end
    reason = reason or tostring(err)
  end
  return nil, "copy failed: " .. reason
end

local function pictureInUse()
  local ok, current = pcall(model.bitmap)
  return ok and type(current) == "string" and current:find(PICTURE, 1, true) ~= nil
end

local function tell(message, short)
  local ok = pcall(form.openDialog, {title = "Model picture", message = message,
    buttons = {{label = "OK", action = function() return true end}}})
  if not ok then st.message = short end
end

local function installPicture()
  local folder, reason = copyPicture()
  local message
  if folder then
    -- ETHOS 26 works with the file name, earlier versions with the full path
    for _, name in ipairs({PICTURE, folder .. "/" .. PICTURE}) do
      if not pictureInUse() then pcall(model.bitmap, name) end
    end
    if pictureInUse() then
      changed()
      message = "Done. This model now uses the Servo Tester picture."
    else
      message = "Picture copied. Now choose ServoTest in Model / Edit model."
    end
  else
    message = "Not installed (" .. reason .. "). Copy it with File Manager, see the README."
  end
  tell(message, folder and "ServoTest picture copied" or "Picture not copied")
end

---------------------------------------------------------------- drawing

local function colours()
  if C then return end
  C = {
    bg = lcd.RGB(16, 20, 26), panel = lcd.RGB(34, 41, 52), line = lcd.RGB(74, 86, 104),
    text = lcd.RGB(240, 244, 248), dim = lcd.RGB(158, 170, 186),
    sel = lcd.RGB(22, 78, 122), bar = lcd.RGB(64, 180, 255), track = lcd.RGB(12, 15, 20),
    go = lcd.RGB(24, 128, 66), arm = lcd.RGB(178, 98, 0), stop = lcd.RGB(190, 36, 36),
    warn = lcd.RGB(255, 176, 64), fault = lcd.RGB(214, 0, 0), white = lcd.RGB(255, 255, 255),
  }
end

local function box(x, y, w, h, fill, border)
  lcd.color(fill)
  lcd.drawFilledRectangle(x, y, w, h)
  lcd.color(border or C.line)
  lcd.drawRectangle(x, y, w, h)
end

local function text(x, y, h, s, font, color, flags)
  lcd.font(font)
  lcd.color(color)
  local _, th = lcd.getTextSize(s)
  lcd.drawText(x, y + (h - th) // 2, s, flags or TEXT_LEFT)
end

-- Rebuilt on each paint; events use the rectangles that were last drawn
local function addButton(widget, x, y, w, h, action, instant)
  widget.buttons[#widget.buttons + 1] =
    {x = x, y = y, w = w, h = h, action = action, instant = instant}
end

local function paintTile(widget, ch, x, y, w, h)
  local on = st.selected[ch]
  local bad = st.fault[ch]
  if bad then
    box(x, y, w, h, C.fault, C.white)
    lcd.drawRectangle(x + 1, y + 1, w - 2, h - 2)
  else
    box(x, y, w, h, on and C.sel or C.panel, on and C.bar or C.line)
  end
  addButton(widget, x, y, w, h, function() toggleChannel(ch) end)

  local barH = math.max(6, h // 6)
  local th = h - barH - 8
  text(x + 8, y + 2, th, "CH" .. ch, FONT_M_BOLD, C.text)
  local fb = st.fbNow[ch]
  if bad then
    -- the largest bold font that fits beside the channel number
    lcd.font(FONT_M_BOLD)
    local room = w - 24 - lcd.getTextSize("CH" .. ch)
    local font = FONT_M_BOLD
    if lcd.getTextSize("NO OUTPUT") > room then font = FONT_S_BOLD or FONT_S end
    text(x + w - 8, y + 2, th, "NO OUTPUT", font, C.white, TEXT_RIGHT)
  else
    text(x + w - 8, y + 2, th, fb and string.format("%d us", math.floor(fb + 0.5)) or "--",
      FONT_S, on and C.text or C.dim, TEXT_RIGHT)
  end

  -- commanded position, drawn from the centre
  local bx, by, bw = x + 8, y + h - barH - 6, w - 16
  lcd.color(C.track)
  lcd.drawFilledRectangle(bx, by, bw, barH)
  local mid = bx + bw // 2
  if st.driving[ch] then
    local len = math.floor(math.abs(st.pos) / 100 * (bw // 2))
    lcd.color(C.bar)
    if len > 0 then
      lcd.drawFilledRectangle(st.pos >= 0 and mid or mid - len, by, len, barH)
    end
  end
  lcd.color(C.dim)
  lcd.drawLine(mid, by, mid, by + barH - 1)
end

local function paintSetting(widget, x, y, w, h, label, value, minus, plus)
  box(x, y, w, h, C.panel)
  local bw = w * 3 // 10
  text(x, y + 2, h // 3, label, FONT_S, C.dim)
  lcd.font(FONT_S)
  local ly, lh = y + h // 3 + 2, h - h // 3 - 6
  box(x + 4, ly, bw, lh, C.sel)
  text(x + 4 + bw // 2, ly, lh, "-", FONT_L_BOLD or FONT_L, C.text, TEXT_CENTERED)
  box(x + w - bw - 4, ly, bw, lh, C.sel)
  text(x + w - 4 - bw // 2, ly, lh, "+", FONT_L_BOLD or FONT_L, C.text, TEXT_CENTERED)
  text(x + w // 2, ly, lh, value, FONT_M_BOLD, C.text, TEXT_CENTERED)
  -- the touch areas take the full height of the panel, for thumbs
  addButton(widget, x, y, w // 2, h, minus)
  addButton(widget, x + w // 2, y, w - w // 2, h, plus)
end

local function paint(widget)
  colours()
  local w, h = lcd.getWindowSize()
  widget.buttons = {}
  lcd.color(C.bg)
  lcd.drawFilledRectangle(0, 0, w, h)

  local g = 6
  local headH = math.max(34, h // 9)
  local footH = math.max(72, h // 5)

  -- header
  local allW = w // 8
  text(g + 4, 0, headH, "SERVO TESTER", FONT_M_BOLD, C.text)
  local titleW = lcd.getTextSize("SERVO TESTER")
  text(g + 12 + titleW, 0, headH, VERSION, FONT_S, C.dim)
  box(w - allW - g, 4, allW, headH - 6, C.panel)
  text(w - allW // 2 - g, 4, headH - 6, "All / None", FONT_S, isActive() and C.dim or C.text, TEXT_CENTERED)
  addButton(widget, w - allW - g, 0, allW + g, headH, toggleAll)

  local status, sc
  if st.mode == RUNNING then
    status, sc = string.format("RUNNING  %s left   %d cycles", mmss(st.remaining), st.halves // 2), C.bar
  elseif st.mode == CENTERING then
    status, sc = "Returning to centre", C.warn
  elseif st.mode == ARMED then
    if st.link == RF_OFF then status, sc = "RF is off! Tap again to run anyway", C.white
    elseif st.link == NO_RX then status, sc = "No receiver! Tap again to run anyway", C.white
    else status, sc = "Props off? Tap again to start", C.warn end
  else
    status, sc = st.message or string.format("%d selected", selectedCount()), C.dim
  end
  -- a fault takes turns with the normal status, so the time left stays readable
  local fault = st.mode ~= ARMED and faultText()
  if fault and now() % 4 < 2.5 then status, sc = fault, C.white end
  if sc == C.white then
    local fx = g + 20 + titleW + lcd.getTextSize(VERSION)
    lcd.color(C.fault)
    lcd.drawFilledRectangle(fx, 4, w - allW - g * 2 - fx, headH - 6)
  end
  text(w * 19 // 32, 0, headH, status, sc == C.white and FONT_M_BOLD or FONT_M, sc, TEXT_CENTERED)

  -- channel grid: only channels whose source is enabled in this model
  local list = {}
  for ch = 1, CHANNELS do
    if available(ch) then list[#list + 1] = ch end
  end
  local gy, gh = headH + 2, h - headH - footH - g * 2 - 2
  if #list == 0 then
    local lines = {
      "No test channels available in this model",
      "1. Model / Lua: enable the Servo Tester CH sources you need",
      "2. Mixes: add a Free mix per channel,",
      "    input Servo Tester CHn, output CHn",
    }
    local lh = gh // 5
    for i = 1, #lines do
      text(w // 10, gy + (i - 1) * lh + lh // 2, lh, lines[i], i == 1 and FONT_M_BOLD or FONT_M,
        i == 1 and C.warn or C.text)
    end
  else
    local cols = math.min(4, #list)
    local rows = (#list + cols - 1) // cols
    local tw = (w - g * (cols + 1)) // cols
    local th = math.min((gh - g * (rows - 1)) // rows, 110)
    for i = 1, #list do
      local c, r = (i - 1) % cols, (i - 1) // cols
      paintTile(widget, list[i], g + c * (tw + g), gy + r * (th + g), tw, th)
    end
  end

  -- footer: three settings and START / STOP
  local fy = h - footH - g
  local goW = w // 4
  local sw = (w - goW - g * 5) // 3
  paintSetting(widget, g, fy, sw, footH, "  Sweep time", string.format("%.1f s", st.sweep / 10),
    function() st.sweep = sweepStep(st.sweep, -1) changed() end,
    function() st.sweep = sweepStep(st.sweep, 1) changed() end)
  paintSetting(widget, g * 2 + sw, fy, sw, footH, "  Run time", mmss(st.run),
    function() st.run = runStep(st.run, -1) changed() end,
    function() st.run = runStep(st.run, 1) changed() end)
  paintSetting(widget, g * 3 + sw * 2, fy, sw, footH, "  Travel", st.travel .. "%",
    function() st.travel = clamp(st.travel - 5, TRAVEL_MIN, TRAVEL_MAX) changed() end,
    function() st.travel = clamp(st.travel + 5, TRAVEL_MIN, TRAVEL_MAX) changed() end)

  local label, fill = "START", C.go
  if st.mode == ARMED then label, fill = "CONFIRM", C.arm
  elseif isActive() then label, fill = "STOP", C.stop end
  local gx = g * 4 + sw * 3
  box(gx, fy, goW, footH, fill, C.text)
  text(gx + goW // 2, fy, footH, label, FONT_L_BOLD or FONT_L, C.text, TEXT_CENTERED)
  -- STOP reacts when the finger lands, everything else when it lifts
  addButton(widget, gx, fy, goW, footH, pressStart, st.mode == RUNNING)
end

---------------------------------------------------------------- widget

local function create()
  return {buttons = {}, nextPaint = 0}
end

local function hit(widget, x, y)
  for _, b in ipairs(widget.buttons) do
    if x >= b.x and x < b.x + b.w and y >= b.y and y < b.y + b.h then return b end
  end
end

local function event(widget, category, value, x, y)
  if category == EVT_KEY then
    -- RTN stops a running test
    if st.mode == RUNNING and KEY_EXIT_BREAK and value == KEY_EXIT_BREAK then
      stopTest("Stopped")
      lcd.invalidate()
      return true
    end
    return false
  end
  if category ~= EVT_TOUCH then return false end

  -- Taps are claimed, because ETHOS opens the widget's configuration for any
  -- that are passed on. Movement is passed on, so that pages can be swiped.
  local touch = widget.touch
  if touch and x and y and
      (math.abs(x - touch.x) > SWIPE or math.abs(y - touch.y) > SWIPE) then
    touch.swiped = true
  end

  if value == T_START then
    widget.touch = nil
    if x and y then
      local b = hit(widget, x, y)
      if b and b.instant then
        b.action()
        lcd.invalidate()
        b = nil
      end
      widget.touch = {x = x, y = y, button = b}
    end
    return true
  elseif value == T_MOVE then
    return false
  elseif value == T_END or value == T_LONG then
    -- some ETHOS versions send no release after a long press, so act on either
    if touch and touch.swiped then
      if value == T_END then widget.touch = nil end
      return false
    end
    if touch and touch.button then
      touch.button.action()
      touch.button = nil
      lcd.invalidate()
    end
  end
  return true
end

local function wakeup(widget)
  local t = now()
  local visible = true
  if lcd.isVisible then visible = lcd.isVisible() end
  if visible then st.beat = t end
  tick()
  if not visible then return end

  -- once tapped, keep touch focus, so STOP always answers the first tap
  if lcd.resetFocusTimeout and lcd.hasFocus and lcd.hasFocus() then
    lcd.resetFocusTimeout()
  end
  if t >= widget.nextPaint or t < widget.nextPaint - 1 then
    widget.nextPaint = t + (isActive() and 0.08 or 0.4)
    updateLink()
    updateFeedback()
    lcd.invalidate()
  end
end

-- The same settings on the standard widget configuration page
local function configure(widget)
  -- a switch like the channel ones; it shows whether this model uses the picture
  form.addBooleanField(form.addLine("Servo Tester model picture"), nil, pictureInUse,
    function(on)
      if on then
        installPicture()
      elseif pictureInUse() then
        tell("To change it, choose another picture in Model / Edit model.", "Use Model / Edit model")
      end
    end)
  local f = form.addNumberField(form.addLine("Sweep time, end to end"), nil, SWEEP_MIN, SWEEP_MAX,
    function() return st.sweep end, function(v) st.sweep = v end)
  f:decimals(1)
  f:suffix("s")
  f = form.addNumberField(form.addLine("Run time"), nil, RUN_MIN, RUN_MAX,
    function() return st.run end, function(v) st.run = v end)
  f:suffix("s")
  f:step(10)
  f = form.addNumberField(form.addLine("Travel"), nil, TRAVEL_MIN, TRAVEL_MAX,
    function() return st.travel end, function(v) st.travel = v end)
  f:suffix("%")
  for ch = 1, CHANNELS do
    if available(ch) then
      form.addBooleanField(form.addLine("Test CH" .. ch), nil,
        function() return st.selected[ch] == true end,
        function(v) if not isActive() then st.selected[ch] = v or nil end end)
    end
  end
end

local function read(widget)
  local function number(key, default, lo, hi)
    local v = storage.read(key)
    if type(v) ~= "number" then return default end
    return clamp(math.floor(v), lo, hi)
  end
  st.sweep = number("sweep", 20, SWEEP_MIN, SWEEP_MAX)
  st.run = number("run", 60, RUN_MIN, RUN_MAX)
  st.travel = number("travel", 100, TRAVEL_MIN, TRAVEL_MAX)
  local mask = number("channels", 0, 0, (1 << CHANNELS) - 1)
  for ch = 1, CHANNELS do
    st.selected[ch] = (mask & (1 << (ch - 1)) ~= 0) or nil
  end
end

local function write(widget)
  local mask = 0
  for ch = 1, CHANNELS do
    if st.selected[ch] then mask = mask | (1 << (ch - 1)) end
  end
  storage.write("sweep", st.sweep)
  storage.write("run", st.run)
  storage.write("travel", st.travel)
  storage.write("channels", mask)
end

---------------------------------------------------------------- registration

local function registerChannel(ch)
  system.registerSource({
    key = string.format("SrvT%02d", ch),
    name = "Servo Tester CH" .. ch,
    init = function(source)
      -- with the % unit, the mixer takes 100 as full channel travel
      source:unit(UNIT_PERCENT)
      source:decimals(1)
      pcall(function() source:minimum(-100) source:maximum(100) end)
      source:value(0)
    end,
    wakeup = function(source)
      st.seen[ch] = now()
      tick()
      source:value(st.driving[ch] and st.pos or 0)
    end,
  })
end

local function init()
  for ch = 1, CHANNELS do registerChannel(ch) end
  system.registerWidget({
    key = "SrvTest", name = "Servo Tester", title = false,
    create = create, paint = paint, wakeup = wakeup, event = event,
    configure = configure, read = read, write = write,
  })
end

return {init = init}
