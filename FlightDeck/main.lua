-- Flight Deck: fullscreen dashboard widget for FrSky ETHOS
-- Path: RADIO:/scripts/FlightDeck/main.lua

local floor, min, max = math.floor, math.min, math.max

local C_BG     = lcd.RGB(12, 14, 18)
local C_PANEL  = lcd.RGB(24, 28, 36)
local C_BORDER = lcd.RGB(58, 66, 82)
local C_TEXT   = lcd.RGB(240, 242, 245)
local C_DIM    = lcd.RGB(140, 148, 164)
local C_BTN    = lcd.RGB(46, 54, 70)

-- body colours of the Tandem X18 / X20 radios (screen approximations)
-- { name, background, panel, border, text, dim text, button }
local function theme(name, ...)
  local t = { name }
  for _, c in ipairs({ ... }) do t[#t + 1] = lcd.RGB(c[1], c[2], c[3]) end
  return t
end
local WHITE, SOFT = { 245, 245, 245 }, { 200, 200, 205 }
local THEMES = {
  theme("Dark", {12,14,18}, {24,28,36}, {58,66,82}, WHITE, {140,148,164}, {46,54,70}),
  theme("Meteorite Grey", {72,75,84}, {52,55,63}, {120,124,136}, WHITE, SOFT, {86,90,102}),
  theme("Ruby Red", {140,16,32}, {84,14,24}, {200,60,74}, WHITE, SOFT, {120,30,42}),
  theme("Porcelain White", {232,232,228}, {250,250,248}, {160,160,158}, {20,22,28}, {90,94,104}, {70,76,90}),
  theme("Chameleon", {20,60,70}, {22,30,44}, {90,170,170}, WHITE, SOFT, {44,66,90}),
  theme("Black", {0,0,0}, {18,18,20}, {70,70,74}, WHITE, {150,150,155}, {48,48,52}),
  theme("Blue", {18,52,130}, {14,32,78}, {70,120,210}, WHITE, SOFT, {34,66,130}),
  theme("Cardinal Red", {122,12,40}, {70,10,26}, {180,50,80}, WHITE, SOFT, {108,28,48}),
  theme("Cherry Red", {176,20,44}, {96,14,28}, {225,70,95}, WHITE, SOFT, {134,32,52}),
  theme("Blackish Green", {18,44,36}, {14,28,24}, {70,120,100}, WHITE, SOFT, {36,70,58}),
}
local CHAMELEON = 5
local FLIP = {}   -- green -> blue -> purple bands
do
  local stops = { { 20, 130, 90 }, { 30, 80, 170 }, { 110, 40, 150 } }
  for i = 0, 11 do
    local p = i / 11 * 2
    local a, b = stops[p < 1 and 1 or 2], stops[p < 1 and 2 or 3]
    local k = p < 1 and p or p - 1
    FLIP[#FLIP + 1] = lcd.RGB(floor(a[1] + (b[1] - a[1]) * k), floor(a[2] + (b[2] - a[2]) * k),
                              floor(a[3] + (b[3] - a[3]) * k))
  end
end
local C_ALERT_OFF = lcd.RGB(24, 28, 36)

local PALETTE = {
  { "Green",  lcd.RGB(34, 160, 80) },
  { "Red",    lcd.RGB(210, 50, 50) },
  { "Orange", lcd.RGB(235, 140, 30) },
  { "Blue",   lcd.RGB(45, 110, 220) },
  { "Gray",   lcd.RGB(100, 106, 118) },
  { "Purple", lcd.RGB(135, 75, 190) },
  { "Yellow", lcd.RGB(215, 180, 20) },
}
local GREEN, RED, ORANGE = PALETTE[1][2], PALETTE[2][2], PALETTE[3][2]

-- resting volts per cell: empty (critical), 40%, 70%, full
local BATT = {
  { "LiPo",  3.50, 3.80, 3.95, 4.20 },
  { "LiHv",  3.50, 3.88, 4.07, 4.35 },
  { "LiFe",  3.00, 3.25, 3.30, 3.40 },
  { "LiIon", 3.20, 3.71, 3.87, 4.20 },
}
local CELLS = { 2, 3, 4, 6 }
local MARGIN = 0.20      -- last alert: this many volts per cell above critical
local HOLD = 3           -- seconds below a threshold before it is announced
local lastSpoken = -10   -- shared by all instances of the widget

-- ready-made panels: tap a bottom panel and pick one.
-- Switch texts are ordered low, middle, high.
local AREAS = { "cut", "gear", "flaps", "tele" }
local P_SWITCH, P_VALUE, P_EMPTY, P_TIMER, P_COUNT = 1, 2, 3, 4, 5
local function switch(title, labels, colors)
  return { kind = P_SWITCH, title = title, labels = labels, colors = colors }
end
local function sensor(title, names)
  return { kind = P_VALUE, title = title, names = names }
end
local PRESETS = {
  switch("ENGINE",   { "CUT", "MID", "ARMED" },                  { 2, 3, 1 }),
  switch("GEAR",     { "GEAR UP", "GEAR MID", "GEAR DOWN" },     { 4, 3, 1 }),
  switch("FLAPS",    { "FLAPS UP", "FLAPS MID", "FLAPS FULL" },  { 5, 4, 6 }),
  switch("AIRBRAKE", { "BRAKE OFF", "BRAKE MID", "BRAKE ON" },   { 5, 3, 2 }),
  switch("RATES",    { "RATE LOW", "RATE MID", "RATE HIGH" },    { 1, 4, 3 }),
  switch("LIGHTS",   { "LIGHTS OFF", "LIGHTS MID", "LIGHTS ON" },{ 5, 4, 7 }),
  sensor("ALT",      { "ALT", "Altitude" }),
  sensor("RSSI",     { "RSSI", "RSSI 2.4G" }),
  sensor("RX BATT",  { "RxBatt" }),
  sensor("SENSOR",   {}),
  { kind = P_EMPTY, title = "EMPTY" },
  { kind = P_TIMER, title = "TIMER" },
  { kind = P_COUNT, title = "COUNTDOWN" },
}
local DEFAULT_PANELS = { 1, 2, 5, 13 }   -- CUT, GEAR, RATES, COUNTDOWN
local MD2_PANELS = { 1, 2, 3, 7 }        -- what older settings were laid out as
local CUSTOM, TIMER, COUNT = 10, 12, 13

local function clock(sec)
  local sign = sec < 0 and "-" or ""
  sec = floor(math.abs(sec))
  if sec >= 3600 then
    return string.format("%s%d:%02d:%02d", sign, sec // 3600, sec // 60 % 60, sec % 60)
  end
  return string.format("%s%02d:%02d", sign, sec // 60, sec % 60)
end

-- Mode 2 (throttle left). member = index in CATEGORY_TRIM
local TRIMS = {
  { key = "T3", member = 2, area = "t3" },
  { key = "T2", member = 1, area = "t2" },
  { key = "T4", member = 0, area = "t4" },
  { key = "T5", member = 4, area = "t5" },
  { key = "T6", member = 5, area = "t6" },
  { key = "T1", member = 3, area = "t1" },
}

local FONTS = { FONT_XXL, FONT_XL, FONT_L, FONT_STD, FONT_S, FONT_XS }

local function name() return "Flight Deck" end

local function create()
  local w = {
    voltSrc = nil, battType = 1, cells = 6, ratio = 1000, offset = 0,
    alerts = true, repeatSec = 10,
    lang = "en", voice = "default", critFile = "",
    readSw = nil, image = "",
    volt = nil, minVolt = nil, pct = 0, level = 0, blink = false,
    sig = "", bmp = nil, bmpKey = false,
    nextImage = 0, lastAlarm = 0, done = 0, since = {}, lostAt = nil,
    armed = false, offSince = nil,
    w = 800, h = 480, trims = {}, areaSig = {}, theme = 6, trimRange = 256, peak = {}, panelCount = 4, fl = { total = 0 }, cd = { total = 0 }, flight = 0,
    countTime = 420, trimPos = 1, trimStyle = 2, trimColor = true,
    trimNums = false, trimNames = true, critSpeak = false, critMode = 1, screen = 2, showMin = true, countFile = "", left = 420, expired = false, lastTick = -1, trimObj = {}, nextFind = 0,
  }
  w.panels = { DEFAULT_PANELS[1], DEFAULT_PANELS[2], DEFAULT_PANELS[3], DEFAULT_PANELS[4] }
  w.presets = {}
  for i, d in ipairs(PRESETS) do
    local c = d.colors or { 5, 5, 5 }
    w.presets[i] = { src = nil, pos = 3, rev = false, state = 0, value = "---",
                     colors = { c[1], c[2], c[3] } }
  end
  w.presets[1].pos = 2          -- ENGINE: CUT or ARMED, nothing in between
  w.customTitle = "SENSOR"
  return w
end

---------------------------------------------------------------- helpers

local function invoke(obj, method) return obj[method](obj) end

local function call(obj, method)
  if not obj then return nil end
  local ok, r = pcall(invoke, obj, method)
  if ok then return r end
  return nil
end

local function hasSignal(src)
  if not src or call(src, "name") == "---" then return false end
  local state = call(src, "state")
  if state == false then return false end
  local age = call(src, "age")
  if type(age) == "number" and age > 5000 then return false end
  return true
end

local function tryLoad(path)
  local ok, bmp = pcall(lcd.loadBitmap, path)
  if ok and bmp then
    local w = call(bmp, "width")
    if w and w > 0 then return bmp end
  end
  return nil
end

local function findBitmap(file)
  if type(file) ~= "string" or file == "" then return nil end
  local names = { file }
  if not file:lower():match("%.%a%a%a$") then
    for _, ext in ipairs({ ".png", ".bmp", ".jpg", ".PNG", ".BMP", ".JPG" }) do
      names[#names + 1] = file .. ext
    end
  end
  local prefixes = { "", "/bitmaps/models/", "bitmaps/models/", "RADIO:/bitmaps/models/" }
  if file:find("[/:]") then prefixes = { "" } end
  for _, p in ipairs(prefixes) do
    for _, n in ipairs(names) do
      local bmp = tryLoad(p .. n)
      if bmp then return bmp, p .. n end
    end
  end
  return nil
end

local function updateImage(widget)
  local modelBmp
  if model and model.bitmap then
    local ok, r = pcall(model.bitmap)
    if ok then modelBmp = r end
  end
  local key = tostring(widget.image) .. "|" .. (type(modelBmp) == "string" and modelBmp or type(modelBmp))
  if key == widget.bmpKey then return false end
  widget.bmpKey = key
  local bmp, path = findBitmap(widget.image)
  if not bmp then
    if type(modelBmp) == "string" then
      bmp, path = findBitmap(modelBmp)
    elseif modelBmp and (call(modelBmp, "width") or 0) > 0 then
      bmp = modelBmp
    end
  end
  widget.bmp = bmp
  -- JPG has no transparency (usually a white photo); PNG / BMP may have it
  widget.bmpWhite = path ~= nil and path:lower():match("%.jpe?g$") ~= nil
  return true
end

local function playVoltage(widget)
  if widget.volt then
    system.playNumber(widget.volt, UNIT_VOLT, 1)
  end
end

local function audioDir(widget)
  local dir = "/audio"
  if widget.lang ~= "" then dir = dir .. "/" .. widget.lang end
  if widget.voice ~= "" then dir = dir .. "/" .. widget.voice end
  return dir
end

local function playCritical(widget)
  local file = widget.critFile
  if widget.critMode == 1 or type(file) ~= "string" or file == "" then
    playVoltage(widget)   -- voltage chosen, or no file picked yet
    return
  end
  if not file:lower():match("%.wav$") then file = file .. ".wav" end
  system.playFile(audioDir(widget) .. "/" .. file)
  if widget.critMode == 3 then playVoltage(widget) end
end

local function resetFlight(widget)
  widget.done, widget.since, widget.minVolt = 0, {}, nil
end

local function cellPercent(b, v)
  local pts = { { b[2], 0 }, { b[3], 40 }, { b[4], 70 }, { b[5], 100 } }
  if v <= pts[1][1] then return 0 end
  for i = 2, #pts do
    local lo, hi = pts[i - 1], pts[i]
    if v <= hi[1] then
      return floor(lo[2] + (v - lo[1]) / (hi[1] - lo[1]) * (hi[2] - lo[2]) + 0.5)
    end
  end
  return 100
end

local function switchState(cfg)
  if not cfg.src or call(cfg.src, "name") == "---" then return 0 end
  local v = call(cfg.src, "value")
  if type(v) ~= "number" then return 0 end
  if cfg.rev then v = -v end
  if cfg.pos == 2 then
    return v > 0 and 3 or 1
  end
  if v > 0.3 then return 3 elseif v < -0.3 then return 1 end
  return 2
end

-- finds a switch of the radio by its name ("SH", "SJ")
local function findSwitch(name)
  local function matches(src)
    local n = call(src, "name")
    return type(n) == "string" and n:sub(1, #name) == name
  end
  local ok, src = pcall(system.getSource, name)
  if ok and matches(src) then return src end
  for _, category in pairs({ CATEGORY_SWITCH, CATEGORY_SWITCH_POSITION, CATEGORY_ANALOG }) do
    for member = 0, 40 do
      ok, src = pcall(system.getSource, { category = category, member = member })
      if ok and matches(src) then return src end
    end
  end
  return nil
end

-- the chosen button, or the default one when none is chosen
local function pick(chosen, fallback)
  if chosen and call(chosen, "name") ~= "---" then return chosen, false end
  return fallback, true
end

local function pressed(button, isDefault)
  local active
  if not isDefault then active = call(button, "state") end
  if active == nil then active = (call(button, "value") or 0) > 0 end
  return active and true or false
end

-- short press starts / stops, holding 2 s resets. Returns the elapsed seconds.
local function runTimer(t, button, isDefault, now)
  if button ~= t.button then
    t.button, t.rest, t.learnAt, t.pressedAt = button, nil, now + 1.5, nil
  end
  if button and now >= (t.learnAt or 0) then
    local active = pressed(button, isDefault)
    if t.rest == nil then t.rest = active end
    if active ~= t.rest then
      t.pressedAt = t.pressedAt or now
      if not t.held and now - t.pressedAt >= 2 then
        t.held, t.running, t.total = true, false, 0
      end
    elseif t.pressedAt then
      if not t.held and now - t.pressedAt >= 0.05 then
        if t.running then
          t.total = t.total + (t.pressedAt - t.startedAt)
          t.running = false
        else
          t.running, t.startedAt = true, t.pressedAt
        end
      end
      t.pressedAt, t.held = nil, false
    end
  end
  return t.total + (t.running and now - t.startedAt or 0)
end

-- the radio's own tone generator: three beeps, no sound file needed
local function playExpired(widget)
  local ok = true
  for _ = 1, 3 do
    ok = ok and pcall(system.playTone, 2000, 400, 200)
  end
  if not ok then pcall(system.playNumber, 0) end   -- speaks "zero" instead
end

---------------------------------------------------------------- wakeup

local function wakeup(widget)
  local now = os.clock()
  if now - widget.lastTick < 0.09 then return end
  widget.lastTick = now
  if widget.popup and now - (widget.popupTouched or now) >= 8 then
    widget.popup = nil          -- closes by itself after 8 s without a touch
    lcd.invalidate()
  end
  if (widget.finds or 0) < 5 and now >= (widget.findAt or 0) then
    widget.finds, widget.findAt = (widget.finds or 0) + 1, now + 2
    widget.autoSJ = widget.autoSJ or findSwitch("SJ")
    widget.autoSH = widget.autoSH or findSwitch("SH")
  end
  local dirty = false

  if now >= widget.nextImage then
    widget.nextImage = now + 2
    dirty = updateImage(widget)
  end

  local volt = nil
  local voltSrc = widget.voltSrc or widget.autoVolt
  if hasSignal(voltSrc) then
    local raw = call(voltSrc, "value")
    if type(raw) == "number" then
      local v = raw * widget.ratio / 1000 + widget.offset / 100
      if v > 1 then volt = v end
    end
  end
  -- Steady readout: the sensor flickers between two steps (23.5 / 23.6), so
  -- average it and move the number only on a real change. A jump of 1 V or
  -- more (another battery) is taken at once.
  if volt then
    if not widget.smooth or math.abs(volt - widget.held) >= 1 then
      widget.smooth, widget.held = volt, floor(volt * 10 + 0.5) / 10
    else
      widget.smooth = widget.smooth + (volt - widget.smooth) * 0.1
      if math.abs(widget.smooth - widget.held) >= 0.08 then
        widget.held = floor(widget.smooth * 10 + 0.5) / 10
      end
    end
    volt = widget.held
  else
    widget.smooth = nil
  end
  widget.volt = volt

  -- telemetry gone for 10 s means a new battery: arm all alerts again
  if volt then
    widget.lostAt = nil
  else
    widget.lostAt = widget.lostAt or now
    if now - widget.lostAt >= 10 then
      widget.connectedAt = nil
      if widget.done > 0 then resetFlight(widget) end
    end
  end

  local level, confirmed = 0, 0
  if volt then
    local b = BATT[widget.battType] or BATT[1]
    local cell = volt / widget.cells
    widget.pct = cellPercent(b, cell)
    widget.minVolt = widget.minVolt and min(widget.minVolt, volt) or volt
    local below = { widget.pct <= 70, widget.pct <= 40, cell <= b[2] + MARGIN + 0.001 }
    for i = 1, 3 do
      if below[i] then
        level = i
        widget.since[i] = widget.since[i] or now
        if now - widget.since[i] >= HOLD then confirmed = i end
      else
        widget.since[i] = nil
      end
    end
  else
    widget.since = {}
  end
  widget.level = level

  -- Levels already passed at power on or when the receiver connects are not
  -- read out; only a drop after that is. A critical battery is still announced.
  if volt then
    widget.connectedAt = widget.connectedAt or now
    if now - widget.connectedAt < HOLD + 3 then
      widget.done = max(widget.done, min(level, 2))
    end
  end

  if widget.alerts and confirmed > 0 then
    if confirmed > widget.done then
      if confirmed == 3 then playCritical(widget) else playVoltage(widget) end
      widget.done = confirmed
    end
  end
  widget.blink = level == 3 and floor(now * 2) % 2 == 1

  -- The state the button has while untouched counts as "released", so it does
  -- not matter if ETHOS stored it inverted. One readout per press.
  local readSw, readDefault = pick(widget.readSw, widget.autoSJ)
  if readSw ~= widget.knownSw then
    widget.knownSw, widget.rest, widget.learnAt = readSw, nil, now + 1.5
    widget.armed = false
  end
  if readSw and now >= (widget.learnAt or 0) then
    local active = pressed(readSw, readDefault)
    if widget.rest == nil then widget.rest = active end
    if active ~= widget.rest then
      if widget.armed and volt and now - lastSpoken >= 2.5 then
        playVoltage(widget)
        lastSpoken = now
      end
      widget.armed, widget.offSince = false, nil
    else
      widget.offSince = widget.offSince or now
      if now - widget.offSince >= 0.5 then widget.armed = true end
    end
  end

  -- flight timer (counts up) and countdown
  local button, isDefault = pick(widget.presets[TIMER].src, widget.autoSH)
  widget.flight = floor(runTimer(widget.fl, button, isDefault, now))
  button, isDefault = pick(widget.presets[COUNT].src, widget.autoSH)
  local elapsed = runTimer(widget.cd, button, isDefault, now)
  widget.left = math.ceil(widget.countTime - elapsed)
  if widget.left > 0 then
    widget.expired = false
  elseif not widget.expired and elapsed > 0 then
    widget.expired = true
    playExpired(widget)
  end

  if lcd.isVisible and not lcd.isVisible() then
    widget.sig = ""
    return
  end


  if now >= widget.nextFind then
    widget.nextFind = now + 2
    widget.autoVolt = widget.autoVolt or system.getSource("ADC2")
    for i, t in ipairs(TRIMS) do
      if not widget.trimObj[i] then
        local ok, src = pcall(system.getSource, { category = CATEGORY_TRIM, member = t.member })
        if ok then widget.trimObj[i] = src end
      end
    end
  end

  for i, t in ipairs(TRIMS) do
    local src = widget.trimObj[i]
    local v, pos, text = call(src, "value"), 0, "--"
    if type(v) == "number" then
      -- full bar = the trim range (256 by default); grows if a trim goes further.
      -- Source:maximum() is not used: it does not follow the trim range.
      widget.peak[i] = max(widget.peak[i] or 0, math.abs(v))
      local top = max(widget.trimRange, widget.peak[i])
      pos = max(-1, min(1, v / top))
      text = tostring(floor(v + 0.5))
    end
    widget.trims[i] = { pos = pos, text = text }
  end

  for _, id in ipairs(widget.panels) do
    local d, p = PRESETS[id], widget.presets[id]
    if d.kind == P_SWITCH then
      p.state = switchState(p)
    elseif d.kind == P_VALUE then
      local src = p.src
      if not src then             -- find the sensor by its usual name
        if not p.auto and now >= (p.nextFind or 0) then
          p.nextFind = now + 2
          for _, n in ipairs(d.names) do
            p.auto = system.getSource(n)
            if p.auto then break end
          end
        end
        src = p.auto
      end
      p.value = "---"
      if hasSignal(src) then
        p.value = call(src, "stringValue") or tostring(call(src, "value") or "---")
      end
    end
  end

  -- redraw only the areas that changed; the image is left alone while flying
  local shown = {
    batt = (volt and string.format("%.1f", volt) or "-")
           .. (widget.minVolt and string.format("%.1f", widget.minVolt) or "-")
           .. "|" .. widget.pct .. "|" .. level .. tostring(widget.blink),
  }
  for n, t in ipairs(TRIMS) do
    local trim = widget.trims[n]
    shown[t.area] = trim.text .. "|" .. trim.pos
  end
  for n, id in ipairs(widget.panels) do
    local d, p = PRESETS[id], widget.presets[id]
    local v = ""
    if d.kind == P_SWITCH then v = p.state
    elseif d.kind == P_VALUE then v = p.value
    elseif d.kind == P_TIMER then v = clock(widget.flight) .. tostring(widget.fl.running)
    elseif d.kind == P_COUNT then
      v = clock(widget.left) .. tostring(widget.cd.running) .. tostring(widget.expired)
    end
    shown[AREAS[n]] = id .. ":" .. v
  end

  -- anything that changes the whole screen redraws everything
  local whole = widget.theme .. "|" .. tostring(widget.popup)
  local lay = widget.lay
  local full = dirty or not lay or widget.sig ~= whole
  local changed = false
  for area, v in pairs(shown) do
    if widget.areaSig[area] ~= v then
      widget.areaSig[area] = v
      changed = true
      if not full and lay[area] then
        local r = lay[area]
        lcd.invalidate(r[1], r[2], r[3], r[4])
      end
    end
  end
  widget.sig = whole
  if full or (widget.popup and changed) then lcd.invalidate() end
end

---------------------------------------------------------------- layout

local function layout(W, H, edge, two)
  local tw = max(20, floor(W * 0.0425))    -- T3 / T2 columns
  local foot = max(20, floor(H * 0.075))   -- T4 T5 T6 T1 row
  local ih = H - foot
  local m = max(3, floor(W / 160))
  local topW = floor((W - 2 * tw - 5 * m) / 2)
  local botW = floor((W - 3 * m) / 2)
  local topH = floor(ih * 0.65) - m
  local trimY = topH + 2 * m               -- horizontal trims, under the top boxes
  local botY = trimY + foot + m
  local cellH = floor((H - botY - 2 * m) / 2)
  if edge then
    botY, trimY = trimY, ih
    cellH = floor((ih - botY - 2 * m) / 2)
  end
  local rowH
  if two then
    rowH = floor(cellH * 1.4)
    botY = (edge and ih or H) - m - rowH
    topH = botY - 2 * m
    if not edge then
      trimY = botY - m - foot
      topH = trimY - 2 * m
    end
  end
  local t3x = 2 * m + topW
  local t2x = t3x + tw + m
  local rx = 2 * m + botW
  local trimW = floor((W - 5 * m) / 4)
  local function trim(i) return { m + i * (trimW + m), trimY, trimW, foot - 2 } end
  local out = {
    sep = botY - floor(m / 2) - 1,
    image = { m, m, topW, topH },
    t3    = { t3x, m, tw, topH },
    t2    = { t2x, m, tw, topH },
    batt  = { t2x + tw + m, m, topW, topH },
    cut   = { m, botY, botW, cellH },
    gear  = { m, botY + cellH + m, botW, cellH },
    flaps = { rx, botY, botW, cellH },
    tele  = { rx, botY + cellH + m, botW, cellH },
    t4 = trim(0), t5 = trim(1), t6 = trim(2), t1 = trim(3),
  }
  if two then
    out.cut = { m, botY, botW, rowH }
    out.tele = { rx, botY, botW, rowH }
    out.gear, out.flaps = nil, nil
  end
  return out
end

local function inside(r, x, y)
  return x >= r[1] and x < r[1] + r[3] and y >= r[2] and y < r[2] + r[4]
end

local function popupLayout(widget, W, H)
  local id = widget.panels[widget.popup]
  local d, p = PRESETS[id], widget.presets[id]
  local rows
  if d.kind == P_COUNT then
    rows = { { { "time", "TIME  " .. clock(widget.countTime) } },
             { { "-60", "-1 MIN" }, { "60", "+1 MIN" } },
             { { "-10", "-10 SEC" }, { "10", "+10 SEC" } },
             { { "reset", "RESET TIMER" } } }
  else
  rows = { { { "pos", "POS: " .. p.pos }, { "rev", "REV: " .. (p.rev and "ON" or "OFF") } } }
  if id == 1 then table.remove(rows[1], 1) end   -- no position count for ENGINE
  for j = 1, 3 do
    -- Minimal shows one colour only: the fill of an armed engine
    local used = widget.screen ~= 3 or (id == 1 and j == 3)
    if used and (p.pos == 3 or j ~= 2) then
      rows[#rows + 1] = { { j, d.labels[j] .. ": " .. PALETTE[p.colors[j]][1], PALETTE[p.colors[j]][2] } }
    end
  end
  end
  rows[#rows + 1] = { { "close", "OK / CLOSE" } }

  local pw, ph = floor(W * 0.7), floor(H * 0.86)
  local px, py = floor((W - pw) / 2), floor((H - ph) / 2)
  local gap, titleH = max(4, floor(H / 68)), floor(ph * 0.14)
  local bh = floor((ph - titleH - gap * (#rows + 1)) / #rows)
  if bh > floor(H * 0.16) then            -- few buttons: a shorter window
    bh = floor(H * 0.16)
    ph = titleH + gap * (#rows + 1) + bh * #rows
    py = floor((H - ph) / 2)
  end
  local buttons = {}
  for i, row in ipairs(rows) do
    local bw = floor((pw - gap * (#row + 1)) / #row)
    for k, b in ipairs(row) do
      buttons[#buttons + 1] = { id = b[1], text = b[2], color = b[3],
        rect = { px + gap + (k - 1) * (bw + gap), py + titleH + gap + (i - 1) * (bh + gap), bw, bh } }
    end
  end
  return { px, py, pw, ph }, titleH, buttons, d.title
end

---------------------------------------------------------------- paint

local CLEAN, MINIMAL = false, false
local function box(r, fill, border)
  if MINIMAL and not border and not fill then return end   -- straight on the background
  if CLEAN and not border then
    lcd.color(fill or C_PANEL)
    lcd.drawFilledRectangle(r[1] + 2, r[2] + 2, r[3] - 4, r[4] - 4)
    return
  end
  lcd.color(fill or C_PANEL)
  lcd.drawFilledRectangle(r[1], r[2], r[3], r[4])
  lcd.color(border or C_BORDER)
  lcd.drawRectangle(r[1], r[2], r[3], r[4])
end

-- draws text centred in the area, using the largest font that fits
local fits, fitCount = {}, 0
local function fit(x, y, w, h, text, color, first)
  local key = text .. "|" .. floor(w) .. "|" .. floor(h) .. "|" .. (first or 1)
  local c = fits[key]
  if not c then
    local font, tw, th
    for i = first or 1, #FONTS do
      font = FONTS[i]
      lcd.font(font)
      tw, th = lcd.getTextSize(text)
      if tw <= w - 4 and th <= h then break end
    end
    if fitCount > 200 then fits, fitCount = {}, 0 end
    c = { font, tw, th }
    fits[key], fitCount = c, fitCount + 1
  end
  lcd.font(c[1])
  lcd.color(color or C_TEXT)
  lcd.drawText(floor(x + (w - c[2]) / 2), floor(y + (h - c[3]) / 2), text)
end

local function paintImage(widget, r)
  box(r, widget.bmpWhite and lcd.RGB(255, 255, 255) or nil)
  local bmp = widget.bmp
  if not bmp then
    fit(r[1], r[2], r[3], r[4], "NO IMAGE", C_DIM, 4)
    return
  end
  local bw, bh = bmp:width(), bmp:height()
  local scale = min((r[3] - 8) / bw, (r[4] - 8) / bh)
  -- an image that already has the right size is drawn without scaling (faster)
  if bw <= r[3] - 2 and bh <= r[4] - 2 and scale < 1.05 then
    lcd.drawBitmap(r[1] + floor((r[3] - bw) / 2), r[2] + floor((r[4] - bh) / 2), bmp)
    return
  end
  local dw, dh = floor(bw * scale), floor(bh * scale)
  lcd.drawBitmap(r[1] + floor((r[3] - dw) / 2), r[2] + floor((r[4] - dh) / 2), bmp, dw, dh)
end

local function paintBattery(widget, r)
  local critical = widget.volt and widget.level == 3
  local white = lcd.RGB(255, 255, 255)
  if critical and widget.blink then
    box(r, RED, white)
  elseif critical then
    box(r, C_ALERT_OFF, RED)
  else
    box(r)
  end
  local x, y, w, h = r[1], r[2], r[3], r[4]
  local color = widget.level == 3 and RED or widget.level == 2 and ORANGE or GREEN
  if not widget.volt then color = RED end
  if MINIMAL and widget.volt and widget.level < 2 then color = C_TEXT end
  if critical then color = white end

  local iw, ih = floor(w * 0.12), floor(h * 0.44)   -- the same in every style
  local ix, iy = x + floor(w * 0.07), y + floor((h - ih) / 2)
  local capH = max(4, floor(h * 0.05))
  lcd.color(color)
  lcd.drawFilledRectangle(ix + floor(iw * 0.3), iy - capH, floor(iw * 0.4), capH)
  lcd.drawRectangle(ix, iy, iw, ih)
  lcd.drawRectangle(ix + 1, iy + 1, iw - 2, ih - 2)
  if widget.volt then
    local fh = floor((ih - 8) * widget.pct / 100)
    lcd.drawFilledRectangle(ix + 4, iy + ih - 4 - fh, iw - 8, fh)
  end

  local tx = ix + iw + 6
  local tw = x + w - tx - 6
  if not widget.volt then
    fit(tx, y, tw, h, "NO RX", RED)
    return
  end
  local vColor = C_TEXT
  if widget.level == 2 then vColor = color end
  if critical then vColor = white end
  if MINIMAL then
    -- two rows; the minimum gets a third one only when it is switched on
    local up = widget.showMin and 0 or 0.09
    fit(tx, y + h * (0.12 + up), tw, h * 0.40, string.format("%.1fV", widget.volt), vColor)
    fit(tx, y + h * (0.52 + up), tw, h * 0.22, widget.pct .. "%",
        critical and white or widget.level < 2 and C_DIM or color, 3)
    if widget.showMin then
      fit(tx, y + h * 0.78, tw, h * 0.16,
          string.format("min %.1fV (%dS)", widget.minVolt or widget.volt, widget.cells),
          critical and white or C_DIM, 5)
    end
    return
  end
  fit(tx, y + h * 0.06, tw, h * 0.42, string.format("%.1fV", widget.volt), vColor)
  fit(tx, y + h * 0.50, tw, h * 0.26, widget.pct .. "%", critical and white or (CLEAN and widget.level < 2) and C_TEXT or color, 2)
  fit(tx, y + h * 0.78, tw, h * 0.18,
      widget.showMin and string.format("min %.1fV (%dS)", widget.minVolt or widget.volt, widget.cells)
      or (widget.cells .. "S"), critical and white or C_DIM, 4)
end

-- small grey title, large value; colour is only a thin stripe unless "full"
local function cleanRow(r, title, value, color, full)
  box(r, full and color or nil)
  if color and not full then
    lcd.color(color)
    lcd.drawFilledRectangle(r[1] + 2, r[2] + 2, 8, r[4] - 4)
  end
  local white = lcd.RGB(255, 255, 255)
  local split = floor(r[3] * 0.34)
  fit(r[1] + 10, r[2], split, r[4], title, full and white or C_DIM, 4)
  if value then
    fit(r[1] + 10 + split, r[2], r[3] - split - 12, r[4], value, full and white or C_TEXT, 2)
  end
end

local function paintCleanPanel(widget, id, r)
  local d, p = PRESETS[id], widget.presets[id]
  if d.kind == P_EMPTY then
    box(r)
  elseif d.kind == P_VALUE then
    cleanRow(r, id == CUSTOM and widget.customTitle or d.title, p.value)
  elseif d.kind == P_TIMER or d.kind == P_COUNT then
    local down = d.kind == P_COUNT
    local over = down and widget.expired
    local running = (down and widget.cd or widget.fl).running
    cleanRow(r, not (p.src or widget.autoSH) and "SET BUTTON" or down and "COUNT" or "FLIGHT",
             clock(down and widget.left or widget.flight),
             over and RED or running and GREEN or nil, over)
  elseif p.state == 0 then
    cleanRow(r, d.title, p.src and "---" or "SET SWITCH")
  else
    local label = d.labels[p.state]
    local word = label:match("^%u+ (.+)$") or label     -- "GEAR UP" -> "UP"
    -- only an armed motor fills the whole panel
    cleanRow(r, d.title, word, PALETTE[p.colors[p.state]][2], id == 1 and p.state == 3)
  end
end

-- the timers are read in flight, so they are big; switch states stay quiet
local function paintMinimalPanel(widget, id, r)
  local d, p = PRESETS[id], widget.presets[id]
  if d.kind == P_EMPTY then return end
  local white = lcd.RGB(255, 255, 255)
  local title, value, color, first, full = d.title, "", C_TEXT, 3, nil
  if d.kind == P_VALUE then
    title, value = id == CUSTOM and widget.customTitle or d.title, p.value
  elseif d.kind == P_TIMER or d.kind == P_COUNT then
    local down = d.kind == P_COUNT
    title = not (p.src or widget.autoSH) and "SET BUTTON" or down and "COUNT" or "FLIGHT"
    value = clock(down and widget.left or widget.flight)
    if not (down and widget.cd or widget.fl).running then color = C_DIM end
    if down and widget.expired then full = RED end
    first = 1
  elseif p.state == 0 then
    value, color = p.src and "---" or "SET SWITCH", C_DIM
  else
    local label = d.labels[p.state]
    value = label:match("^%u+ (.+)$") or label
    if id == 1 and p.state == 3 then full = PALETTE[p.colors[3]][2] end
  end
  if full then box(r, full) end
  local split = floor(r[3] * 0.34)
  fit(r[1] + 6, r[2], split, r[4], title, full and white or C_DIM, 5)
  fit(r[1] + 6 + split, r[2], r[3] - split - 10, r[4], value, full and white or color, first)
end

local function paintPanel(widget, id, r)
  local d, p = PRESETS[id], widget.presets[id]
  if d.kind == P_EMPTY then
    box(r)
  elseif d.kind == P_VALUE then
    box(r)
    local split = floor(r[3] * 0.35)
    local title = id == CUSTOM and widget.customTitle or d.title
    fit(r[1], r[2], split, r[4], title, C_DIM, 4)
    fit(r[1] + split, r[2], r[3] - split, r[4], p.value, C_TEXT, 2)
  elseif d.kind == P_TIMER or d.kind == P_COUNT then
    local down = d.kind == P_COUNT
    local running = (down and widget.cd or widget.fl).running
    local over = down and widget.expired
    local lit = over or running
    box(r, over and RED or running and GREEN or nil)
    local split = floor(r[3] * 0.35)
    local white = lcd.RGB(255, 255, 255)
    local title = not (p.src or widget.autoSH) and "SET BUTTON" or down and "COUNT" or "FLIGHT"
    fit(r[1], r[2], split, r[4], title, lit and white or C_DIM, 4)
    fit(r[1] + split, r[2], r[3] - split, r[4], clock(down and widget.left or widget.flight),
        lit and white or C_TEXT, 2)
  elseif p.state == 0 then
    box(r)
    fit(r[1], r[2], r[3], r[4], d.title .. (p.src and " ---" or ": SET SWITCH"), C_DIM, 3)
  else
    box(r, PALETTE[p.colors[p.state]][2])
    fit(r[1], r[2], r[3], r[4], d.labels[p.state], lcd.RGB(255, 255, 255), 2)
  end
end

local function paintPopup(widget, W, H)
  local frame, titleH, buttons, title = popupLayout(widget, W, H)
  local th = THEMES[widget.theme] or THEMES[1]   -- the popup keeps its own colours
  C_TEXT, C_PANEL = th[5], th[3]
  box(frame, C_PANEL, C_TEXT)
  fit(frame[1], frame[2], frame[3], titleH, title, C_TEXT, 3)
  for _, b in ipairs(buttons) do
    box(b.rect, b.color or C_BTN)
    fit(b.rect[1], b.rect[2], b.rect[3], b.rect[4], b.text, lcd.RGB(255, 255, 255), 4)
  end
end

local function paintTrim(widget, trim, label, r)
  local bar = widget.trimStyle == 1
  if bar then box(r) end
  local x, y, w, h = r[1], r[2], r[3], r[4]
  local color = C_TEXT
  if widget.trimColor then color = trim.text == "0" and GREEN or ORANGE end
  if h > w then
    local lh = 18
    local head = widget.trimNames and lh or 0
    local foot = widget.trimNums and lh or 0
    if widget.trimNames then fit(x, y, w, lh, label, C_DIM, 6) end
    if widget.trimNums then fit(x, y + h - lh, w, lh, trim.text, C_TEXT, 6) end
    local top, len = y + head + 4, h - head - foot - 8
    local mid = top + floor(len / 2)
    local pos = mid - floor(trim.pos * (len / 2 - 4))
    lcd.color(C_BORDER)
    lcd.drawFilledRectangle(x + floor(w / 2) - 1, top, 2, len)
    if bar then
      lcd.drawFilledRectangle(x + 4, mid, w - 8, 2)
    else                                        -- short centre mark
      lcd.drawFilledRectangle(x + floor(w / 2) - 5, mid, 10, 2)
    end
    lcd.color(color)
    if bar then
      lcd.drawFilledRectangle(x + 5, pos - 3, w - 10, 8)
    else
      lcd.drawFilledRectangle(x + 5, pos - 1, w - 10, 3)
    end
  else
    local lw = 44
    local head = widget.trimNames and lw or 0
    local foot = widget.trimNums and lw or 0
    if widget.trimNames then fit(x, y, lw, h, label, C_DIM, 6) end
    if widget.trimNums then fit(x + w - lw, y, lw, h, trim.text, C_TEXT, 6) end
    local left, len = x + head + 4, w - head - foot - 8
    local mid = left + floor(len / 2)
    local pos = mid + floor(trim.pos * (len / 2 - 4))
    lcd.color(C_BORDER)
    lcd.drawFilledRectangle(left, y + floor(h / 2) - 1, len, 2)
    if bar then
      lcd.drawFilledRectangle(mid, y + 4, 2, h - 8)
    else
      lcd.drawFilledRectangle(mid, y + floor(h / 2) - 5, 2, 10)
    end
    lcd.color(color)
    if bar then
      lcd.drawFilledRectangle(pos - 3, y + 5, 8, h - 10)
    else
      lcd.drawFilledRectangle(pos - 1, y + 5, 3, h - 10)
    end
  end
end

local function paint(widget)
  local W, H = lcd.getWindowSize()
  widget.w, widget.h = W, H
  CLEAN, MINIMAL = widget.screen >= 2, widget.screen == 3
  local th = THEMES[widget.theme] or THEMES[1]
  C_BG, C_PANEL, C_BORDER, C_TEXT, C_DIM, C_BTN = th[2], th[3], th[4], th[5], th[6], th[7]
  -- the colour ETHOS paints around the widget, so that the two blend
  local page
  if (MINIMAL or widget.theme == 1) and lcd.themeColor and THEME_PAGE_BGCOLOR then
    page = lcd.themeColor(THEME_PAGE_BGCOLOR)
  end
  if MINIMAL then
    -- text in the system's own colour: dark on a light theme, light on a dark one
    local index = THEME_PRIMARY_COLOR or THEME_DEFAULT_COLOR
    if lcd.themeColor and index then
      C_TEXT = lcd.themeColor(index)
    elseif lcd.darkMode and not lcd.darkMode() then
      C_TEXT = lcd.RGB(0, 0, 0)
    end
    C_DIM, C_BORDER = lcd.RGB(128, 128, 136), lcd.RGB(128, 128, 136)
    if page then
      lcd.color(page)
      lcd.drawFilledRectangle(0, 0, W, H)
    end
  elseif widget.theme == CHAMELEON then
    local step = math.ceil(W / #FLIP)
    for i, c in ipairs(FLIP) do
      lcd.color(c)
      lcd.drawFilledRectangle((i - 1) * step, 0, step, H)
    end
  else
    lcd.color(page or C_BG)
    lcd.drawFilledRectangle(0, 0, W, H)
  end

  local layKey = widget.trimPos * 10 + widget.panelCount
  if widget.layW ~= W or widget.layH ~= H or widget.layT ~= layKey then
    widget.layW, widget.layH, widget.layT = W, H, layKey
    widget.lay = layout(W, H, widget.trimPos == 2, widget.panelCount == 2)
  end
  local L = widget.lay
  paintImage(widget, L.image)
  paintBattery(widget, L.batt)
  local panel = MINIMAL and paintMinimalPanel or CLEAN and paintCleanPanel or paintPanel
  for i, id in ipairs(widget.panels) do
    if L[AREAS[i]] then panel(widget, id, L[AREAS[i]]) end
  end
  for i, t in ipairs(TRIMS) do
    paintTrim(widget, widget.trims[i] or { pos = 0, text = "--" }, t.key, L[t.area])
  end
  if widget.popup then paintPopup(widget, W, H) end
end

---------------------------------------------------------------- touch

local function event(widget, category, value, x, y)
  -- RTN: close on whichever of its events arrives first, and swallow the rest
  local rtn = category == EVT_KEY and (value == KEY_RTN_FIRST or value == KEY_RTN_BREAK
                                       or value == KEY_EXIT_FIRST or value == KEY_EXIT_BREAK)
  if widget.popup and (rtn or category == EVT_CLOSE) then
    widget.popup, widget.eatRtn = nil, os.clock()
    lcd.invalidate()
    return true
  end
  if rtn and widget.eatRtn and os.clock() - widget.eatRtn < 1 then return true end
  if category ~= EVT_TOUCH or not widget.lay then return false end

  -- only bottom panels that show a switch react
  local target
  for i, area in ipairs(AREAS) do
    local kind = PRESETS[widget.panels[i]].kind
    if (kind == P_SWITCH or kind == P_COUNT) and widget.lay[area] and inside(widget.lay[area], x, y) then
      target = i
    end
  end
  if not widget.popup and not target then return false end
  if value ~= TOUCH_END then return true end
  widget.popupTouched = os.clock()

  if not widget.popup then
    widget.popup = target
  else
    local frame, _, buttons = popupLayout(widget, widget.layW, widget.layH)
    if not inside(frame, x, y) then
      widget.popup = nil
    else
      for _, b in ipairs(buttons) do
        if inside(b.rect, x, y) then
          local p = widget.presets[widget.panels[widget.popup]]
          if b.id == "close" then
            widget.popup = nil
          elseif PRESETS[widget.panels[widget.popup]].kind == P_COUNT then
            if b.id == "reset" then
              widget.cd.total, widget.cd.running, widget.expired = 0, false, false
            elseif tonumber(b.id) then
              widget.countTime = max(10, min(5940, widget.countTime + tonumber(b.id)))
              if model and model.dirty then pcall(model.dirty) end
            end
            widget.lastTick = -1
          else
            if b.id == "pos" then
              p.pos = p.pos == 3 and 2 or 3
            elseif b.id == "rev" then
              p.rev = not p.rev
            else
              p.colors[b.id] = p.colors[b.id] % #PALETTE + 1
            end
            p.state = switchState(p)
            if model and model.dirty then pcall(model.dirty) end
          end
          break
        end
      end
    end
  end
  lcd.invalidate()
  return true
end

---------------------------------------------------------------- configure

-- sub-folders of a directory (names without a dot), without "system"
local function folders(path)
  local out = {}
  if system.listFiles then
    local ok, list = pcall(system.listFiles, path)
    if ok and list then
      for _, n in ipairs(list) do
        if not n:find(".", 1, true) and n ~= "system" then out[#out + 1] = n end
      end
    end
  end
  table.sort(out)
  return out
end

local function configure(widget)
  local function rebuild()
    form.clear()
    configure(widget)
  end

  local function changed()
    widget.bmpKey, widget.nextImage, widget.sig = false, 0, ""
    lcd.invalidate()
    -- tell ETHOS there is something to save, or a menu change is lost at power off
    if model and model.dirty then pcall(model.dirty) end
  end

  local function bind(t, key)
    return function() return t[key] end, function(v) t[key] = v; changed() end
  end

  local function choice(label, key, list)
    form.addChoiceField(form.addLine(label), nil, list, bind(widget, key))
  end

  local function yesNo(label, key)
    form.addBooleanField(form.addLine(label), nil, bind(widget, key))
  end

  local function number(label, key, low, high, suffix, decimals)
    local f = form.addNumberField(form.addLine(label), nil, low, high, bind(widget, key))
    if decimals then f:decimals(decimals) end
    f:suffix(suffix)
  end

  local function modelImage()
    form.addFileField(form.addLine("Image file"), nil, "/bitmaps/models", "image", bind(widget, "image"))
  end

  local function battery()
    form.addSourceField(form.addLine("Voltage sensor"), nil, bind(widget, "voltSrc"))
    form.addStaticText(form.addLine("Empty sensor uses"), nil, "ADC2")
    yesNo("Show minimum voltage", "showMin")
    local cells = {}
    for i, n in ipairs(CELLS) do cells[i] = { n .. "S", n } end
    form.addChoiceField(form.addLine("Cells"), nil, cells,
      function() return widget.cells end,
      function(v) widget.cells = v; resetFlight(widget); changed(); rebuild() end)
    local b, n = BATT[1], widget.cells
    form.addStaticText(form.addLine("Alerts at 70% / 40% / last"), nil,
      string.format("%.1f / %.1f / %.1fV", b[4] * n, b[3] * n, (b[2] + MARGIN) * n))
    number("Voltage ratio", "ratio", 500, 1500, "%", 1)
    number("Voltage offset", "offset", -500, 500, "V", 2)
  end

  local function sound()
    yesNo("Voice alerts", "alerts")
    form.addChoiceField(form.addLine("Last alert plays"), nil,
      { { "Voltage", 1 }, { "Sound file", 2 }, { "File + voltage", 3 } },
      function() return widget.critMode end,
      function(v) widget.critMode = v; changed(); rebuild() end)
    if widget.critMode ~= 1 then
      local function folderField(label, key, path, after)
        local names = folders(path)
        local list, current = { { "---", 0 } }, 0
        for i, name in ipairs(names) do
          list[#list + 1] = { name, i }
          if name == widget[key] then current = i end
        end
        form.addChoiceField(form.addLine(label), nil, list,
          function() return current end,
          function(v)
            widget[key] = names[v] or ""
            if after then after() end
            widget.critFile = ""
            rebuild()
          end)
      end
      folderField("Audio language", "lang", "/audio", function() widget.voice = "" end)
      if widget.lang ~= "" then
        folderField("Audio voice folder", "voice", "/audio/" .. widget.lang)
      end
      form.addFileField(form.addLine("Last alert file"), nil, audioDir(widget), "audio+ext",
        bind(widget, "critFile"))
    end
    form.addSwitchField(form.addLine("Read voltage (empty = SJ)"), nil, bind(widget, "readSw"))
  end

  -- what each bottom panel shows, and its switch, sensor or button
  local function panels()
    local choices = {}
    for i, d in ipairs(PRESETS) do choices[i] = { d.title, i } end
    local places = { "Top left", "Bottom left", "Top right", "Bottom right" }
    local custom = false
    form.addChoiceField(form.addLine("Number of panels"), nil, { { "4", 4 }, { "2", 2 } },
      function() return widget.panelCount end,
      function(v) widget.panelCount = v; widget.popup = nil; changed(); rebuild() end)
    local shown = widget.panelCount == 2 and { 1, 4 } or { 1, 2, 3, 4 }
    if widget.panelCount == 2 then places = { [1] = "Left", [4] = "Right" } end
    for _, i in ipairs(shown) do
      local place = places[i]
      local id = widget.panels[i]
      form.addChoiceField(form.addLine(place .. " panel"), nil, choices,
        function() return widget.panels[i] end,
        function(v) widget.panels[i] = v; widget.popup = nil; changed(); rebuild() end)
      local kind = PRESETS[id].kind
      if kind == P_TIMER or kind == P_COUNT then
        form.addSwitchField(form.addLine(place .. " button (empty = SH)"), nil, bind(widget.presets[id], "src"))
      elseif kind ~= P_EMPTY then
        form.addSourceField(form.addLine(place .. (kind == P_SWITCH and " switch" or " sensor")), nil,
          bind(widget.presets[id], "src"))
      end
      custom = custom or id == CUSTOM
    end
    if custom then
      form.addTextField(form.addLine("SENSOR title"), nil, bind(widget, "customTitle"))
    end
  end

  local function trims()
    choice("Horizontal trims", "trimPos", { { "Next to vertical", 1 }, { "Screen bottom", 2 } })
    choice("Style", "trimStyle", { { "Bar", 1 }, { "Line only", 2 } })
    yesNo("Change colour off centre", "trimColor")
    yesNo("Show numbers", "trimNums")
    yesNo("Show names", "trimNames")
    form.addNumberField(form.addLine("Trim range (end of bar)"), nil, 128, 1024,
      function() return widget.trimRange end,
      function(v) widget.trimRange, widget.peak = v, {}; changed() end)
  end

  local themes = {}
  for i, t in ipairs(THEMES) do themes[i] = { t[1], i } end
  if widget.screen ~= 3 then   -- Minimal has no background of its own
    choice("Background colour", "theme", themes)
  end
  -- picking a style also sets the trim look that belongs to it
  form.addChoiceField(form.addLine("Screen style"), nil,
    { { "Colorful", 1 }, { "Clean", 2 }, { "Minimal", 3 } },
    function() return widget.screen end,
    function(v)
      widget.screen = v
      widget.trimStyle = v == 1 and 1 or 2     -- boxes and bars, or lines
      widget.trimNames = v ~= 3
      widget.trimNums = v == 1
      widget.trimColor = v ~= 3
      widget.showMin = v ~= 3
      changed()
      rebuild()
    end)

  -- a button per section; opening one closes the previous one
  local sections = {
    { "Model image", modelImage },
    { "Battery", battery },
    { "Sound and alerts", sound },
    { "Panels and timers", panels },
    { "Trims", trims },
  }
  for _, sec in ipairs(sections) do
    local name, build = sec[1], sec[2]
    local open = widget.section == name
    form.addTextButton(form.addLine((open and "- " or "+ ") .. name), nil, open and "Close" or "Open",
      function()
        widget.section = not open and name or nil
        rebuild()
      end)
    if open then build() end
  end
end

---------------------------------------------------------------- storage

local KEYS = { "voltSrc", "cells", "ratio", "offset", "alerts", "lang", "voice",
               "critFile", "readSw", "image", "theme" }


local PKEYS = { "src", "pos", "rev" }
local MORE = { "trimPos", "trimStyle", "trimColor", "trimNums", "trimNames", "critSpeak", "screen", "showMin", "critMode", "trimRange", "panelCount" }

-- ETHOS returns stored values in the order they were written, not by name.
-- A version mark comes first, and every value is checked before it is used.
-- New settings must only be added at the END of this order.
local VERSION = "MD3"
local SOURCES = { voltSrc = true, readSw = true, src = true }

local function load(t, key)
  local v = storage.read(tostring(key))
  if SOURCES[key] then
    if type(v) == "userdata" or type(v) == "table" then t[key] = v end
  elseif type(v) == type(t[key]) then
    t[key] = v
  end
end

-- settings written by the previous version: keep them, including the switches
local function readPanelsMD2(widget)
  for i = 1, 4 do
    local old = { kind = 0, title = "", src = false, pos = 3, rev = false }
    for _, k in ipairs({ "kind", "title", "src", "pos", "rev" }) do load(old, k) end
    local colors = {}
    for j = 1, 3 do
      storage.read("text")
      colors[j] = storage.read("col")
    end
    local p = widget.presets[MD2_PANELS[i]]
    if old.src then p.src = old.src end
    if i <= 3 and old.kind == P_SWITCH then
      p.pos, p.rev = old.pos, old.rev
      for j = 1, 3 do
        if type(colors[j]) == "number" then p.colors[j] = colors[j] end
      end
    end
  end
end

-- Compact format (MD4). ETHOS gives a widget little storage room, so instead
-- of one entry per setting we write: the version, one short string holding only
-- what differs from the defaults, and then just the switches / sensors in use.
local PLAIN = { "cells", "ratio", "offset", "alerts", "lang", "voice", "critFile", "image", "theme",
                "countTime", "countFile", "customTitle" }
for _, k in ipairs(MORE) do PLAIN[#PLAIN + 1] = k end

-- every setting as { name in the string, table that holds it, key in that table }
local function fields(widget)
  local list = {}
  for _, k in ipairs(PLAIN) do list[#list + 1] = { k, widget, k } end
  for i = 1, 4 do list[#list + 1] = { "panel" .. i, widget.panels, i } end
  for id = 1, TIMER - 1 do
    local p = widget.presets[id]
    list[#list + 1] = { "p" .. id, p, "pos" }
    list[#list + 1] = { "r" .. id, p, "rev" }
    for j = 1, 3 do list[#list + 1] = { "c" .. id .. "_" .. j, p.colors, j } end
  end
  return list
end

local function sourceSlots(widget)
  local list = { { "v", widget, "voltSrc" }, { "b", widget, "readSw" } }
  for id = 1, #widget.presets do list[#list + 1] = { "s" .. id, widget.presets[id], "src" } end
  return list
end

local function encode(v)
  if type(v) == "boolean" then return v and "1" or "0" end
  return (tostring(v):gsub("[%%;=]", function(c) return string.format("%%%02X", c:byte()) end))
end

local function readMD4(widget)
  local data = storage.read("data")
  if type(data) ~= "string" then return end
  local saved = {}
  for k, v in data:gmatch("([^;=]+)=([^;]*)") do saved[k] = v end
  for _, f in ipairs(fields(widget)) do
    local name, t, key = f[1], f[2], f[3]
    local v = saved[name]
    if v then
      if type(t[key]) == "boolean" then
        t[key] = v == "1"
      elseif type(t[key]) == "number" then
        t[key] = tonumber(v) or t[key]
      else
        t[key] = v:gsub("%%(%x%x)", function(h) return string.char(tonumber(h, 16)) end)
      end
    end
  end
  local slots = {}
  for _, f in ipairs(sourceSlots(widget)) do slots[f[1]] = f end
  for name in (saved.src or ""):gmatch("[^,]+") do
    local v = storage.read("source")
    local f = slots[name]
    if f and (type(v) == "userdata" or type(v) == "table") then f[2][f[3]] = v end
  end
end

local function read(widget)
  local version = storage.read("version")
  if version ~= "MD4" and version ~= VERSION and version ~= "MD2" then return end
  if version ~= "MD4" then
    widget.critMode = 0
    for _, k in ipairs(KEYS) do load(widget, k) end
  end
  if version == "MD4" then
    readMD4(widget)
  elseif version == "MD2" then
    readPanelsMD2(widget)
  else
    for i = 1, 4 do load(widget.panels, i) end
    for id = 1, TIMER - 1 do
      local p = widget.presets[id]
      for _, k in ipairs(PKEYS) do load(p, k) end
      for j = 1, 3 do load(p.colors, j) end
    end
    load(widget, "customTitle")
    local v = storage.read("timer")
    if type(v) == "userdata" or type(v) == "table" then widget.presets[TIMER].src = v end
    v = storage.read("countButton")
    if type(v) == "userdata" or type(v) == "table" then widget.presets[COUNT].src = v end
    load(widget, "countTime")
    load(widget, "countFile")
    for _, k in ipairs(MORE) do load(widget, k) end
  end
  if widget.critMode < 1 or widget.critMode > 3 then   -- saved by an older version
    widget.critMode = widget.critFile == "" and 1 or widget.critSpeak and 3 or 2
  end
  if not ({ [2] = 1, [3] = 1, [4] = 1, [6] = 1 })[widget.cells] then widget.cells = 6 end
  if not THEMES[widget.theme] then widget.theme = 6 end
  if widget.trimRange <= 100 then   -- an older version counted in percent
    widget.trimRange = floor(widget.trimRange * 1024 / 100 + 0.5)
  end
  for i = 1, 4 do
    if not PRESETS[widget.panels[i]] then widget.panels[i] = DEFAULT_PANELS[i] end
  end
  for _, p in ipairs(widget.presets) do
    for j = 1, 3 do
      if not PALETTE[p.colors[j]] then p.colors[j] = 5 end
    end
  end
  widget.presets[1].pos = 2
  widget.bmpKey = false
end

local function write(widget)
  local defaults, parts, used, sources = fields(create()), {}, {}, {}
  for i, f in ipairs(fields(widget)) do
    local v = f[2][f[3]]
    if v ~= nil and v ~= defaults[i][2][defaults[i][3]] then
      parts[#parts + 1] = f[1] .. "=" .. encode(v)
    end
  end
  for _, f in ipairs(sourceSlots(widget)) do
    local v = f[2][f[3]]
    if v ~= nil then
      used[#used + 1] = f[1]
      sources[#sources + 1] = v
    end
  end
  if #used > 0 then parts[#parts + 1] = "src=" .. table.concat(used, ",") end
  storage.write("version", "MD4")
  storage.write("data", table.concat(parts, ";"))
  for _, v in ipairs(sources) do storage.write("source", v) end
end

local function init()
  system.registerWidget({
    key = "mydash", name = name, title = false,
    create = create, configure = configure, read = read, write = write,
    wakeup = wakeup, paint = paint, event = event,
  })
end

return { init = init }
