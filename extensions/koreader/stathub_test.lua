-- Runs the plugin against stand-ins for KOReader:
--   luajit extensions/koreader/stathub_test.lua

-- A widget is a table. Its height is that of its parts.
-- Colours as on the reader: cdata whose __eq reads the other side, so that
-- comparing one with nil is an error there.
local function reader_color()
    local ffi = require("ffi")
    ffi.cdef("typedef struct { uint8_t r, g, b, alpha; } StatHubColor;")
    return ffi.metatype("StatHubColor", { __eq = function(a, b) return a.r == b.r and a.g == b.g and a.b == b.b end })
end

local function widget()
    local class = {}
    class.__index = class
    function class:extend(o)
        o = o or {}
        o.__index = o
        return setmetatable(o, self)
    end
    function class:new(o)
        o = o or {}
        setmetatable(o, self)
        if o.ges_events == nil then o.ges_events, o.key_events = {}, {} end
        if o.init then o:init() end
        return o
    end
    function class:getSize()
        if self.text then return { w = math.min(#self.text * 10, self.max_width or 1e9), h = 30 } end
        if self.height then return { w = self.width, h = self.height } end
        if self.width then return { w = self.width, h = self.width } end
        if self.dimen then return { w = self.dimen.w, h = self.dimen.h } end
        local w, h = 0, 0
        for _, child in ipairs(self) do
            local size = child:getSize()
            if self.sideways then
                w, h = w + size.w, math.max(h, size.h)
            else
                w, h = math.max(w, size.w), h + size.h
            end
        end
        return { w = w, h = h }
    end
    return class
end

local screen_height, screen_width, rotation = 1448, 1072, 0
local tasks, shown, settings = {}, {}, {}
local standby = 0
local share = {}
local response
local connected, when_connected = true, nil

local UIManager = {
    show = function(_, w) table.insert(shown, w) end,
    close = function(_, w) if w.onCloseWidget then w:onCloseWidget() end end,
    setDirty = function() end,
    scheduleIn = function(_, _, task) tasks[task] = true end,
    unschedule = function(_, task) tasks[task] = nil end,
    preventStandby = function() standby = standby + 1 end,
    allowStandby = function() standby = standby - 1 end,
}

local Base = widget()
local stubs = {
    ["ffi/blitbuffer"] = { ColorRGB32 = reader_color() },
    ["device"] = {
        screen = {
            getWidth = function() return rotation == 0 and screen_width or screen_height end,
            getHeight = function() return rotation == 0 and screen_height or screen_width end,
            getRotationMode = function() return rotation end,
            setRotationMode = function(_, mode) rotation = mode end,
            DEVICE_ROTATED_CLOCKWISE = 1,
            scaleBySize = function(_, n) return n end,
        },
        input = { group = { Any = {}, PgFwd = { "RPgFwd" }, PgBack = { "RPgBack" } } },
        isTouchDevice = function() return true end,
        hasKeys = function() return true end,
    },
    ["ui/font"] = { getFace = function() return {} end },
    ["ui/geometry"] = { new = function(_, o) return o end },
    ["ui/gesturerange"] = { new = function(_, o) return o end },
    ["logger"] = { info = function() end },
    ["ui/network/manager"] = {
        isConnected = function() return connected end,
        runWhenConnected = function(_, f) if connected then f() else when_connected = f end end,
    },
    ["ui/uimanager"] = UIManager,
    ["pluginshare"] = share,
    ["socketutil"] = { set_timeout = function() end, reset_timeout = function() end },
    ["socket.http"] = { request = function(request)
        assert(request.headers.Authorization == "Bearer secret")
        assert(request.url == "http://10.0.0.2:47745/api/eink", request.url)
        if not response.status then return nil, "timeout" end
        request.sink(response.body)
        request.sink(nil)
        return 1, response.status
    end },
    ["json"] = { decode = function(body) assert(body == "ok") return response.data end },
}
for _, name in ipairs({ "container/framecontainer", "horizontalgroup", "horizontalspan", "infomessage",
    "container/inputcontainer", "inputdialog", "imagewidget", "widget", "sortwidget", "textwidget", "verticalgroup",
    "verticalspan", "container/widgetcontainer" }) do
    stubs["ui/widget/" .. name] = Base:extend{}
end
stubs["ui/widget/horizontalgroup"].sideways = true
local plain_size = stubs["ui/widget/container/framecontainer"].getSize
stubs["ui/widget/container/framecontainer"].getSize = function(self)
    if self.height then return plain_size(self) end
    local inside, around = self[1]:getSize(), 2 * ((self.padding or 0) + (self.bordersize or 0))
    return { w = inside.w + around, h = inside.h + around }
end
stubs["ui/widget/horizontalspan"].getSize = function(self) return { w = self.width, h = 0 } end
-- As in KOReader, spans and lines have no free().
for _, name in ipairs({ "textwidget", "verticalgroup", "container/framecontainer" }) do
    stubs["ui/widget/" .. name].free = function() end
end
for name, stub in pairs(stubs) do package.loaded[name] = stub end

settings.language = "vi"
G_reader_settings = {
    readSetting = function(_, key) return settings[key] end,
    saveSetting = function(_, key, value) settings[key] = value end,
}

local here = arg[0]:match("^(.*)[/\\]") or "."
local StatHub = dofile(here .. "/stathub.koplugin/main.lua")

local function plugin()
    local p = StatHub:new{ path = here .. "/missing", ui = { menu = { registerToMainMenu = function() end } } }
    p.config = { address = "10.0.0.2:47745", key = "secret" }
    return p
end

local function texts(w, out)
    out = out or {}
    if w.text then table.insert(out, w.text) end
    for _, child in ipairs(w) do texts(child, out) end
    return out
end

local function screen_text(p) return table.concat(texts(p.board[1]), "\n") end

-- Every page of the board, one after the other.
local function all_text(p)
    local pages = {}
    for _ = 1, p.board.pages do
        table.insert(pages, screen_text(p))
        p.board:turn(1)
    end
    return table.concat(pages, "\n")
end

local function run_tick(p)
    assert(tasks[p.tick], "nothing scheduled")
    p.tick()
end

local data = {
    time = "10:00", date = "27/12/2026", weekday = 0, name = "DESK",
    lunar = "19/11",
    unit = "C", weather = { temperature = 20, high = 24, low = 18, code = 61, place = "Hà Nội", humidity = 70, uv = 3,
        forecast = { { date = "28/12", weekday = 1, high = 25, low = 19, code = 0 } } },
    host = { cpu = 13, memory = 25, temperature = 50, memorySize = "8.0/31.9 GB", down = "1.2 MB/s", uptimeHours = 50, os = "Windows 11" },
    ai = { { name = "Claude", fiveHours = 70, fiveHoursReset = "11:00", plan = "Max", today = "1.2M" } },
    extraAI = { { name = "Router", spentToday = "$1.50" } },
    servers = { { name = "web", offline = true }, { name = "db", cpu = 5, stopped = { "redis" }, sslDays = 9, ping = 40 } },
    later = { { when = "29/12 09:00", title = "Nha sĩ", place = "Phòng khám" } },
    events = { { when = "12:00", title = "Họp" }, { title = "" } },
    countdowns = { { title = "Năm mới", days = 5 } },
}

-- A reading fills the page.
local p = plugin()
response = { status = 200, body = "ok", data = data }
p:show()
assert(standby == 1 and share.pause_auto_suspend == true)
run_tick(p)
local page = all_text(p)
for _, want in ipairs({ "10:00", "Chủ nhật", "27/12/2026", "Âm lịch 19/11", "20°C", "Mưa · 18–24°", "18–24°", "Hà Nội", "Ẩm 70%   UV 3",
    "T2 28/12", "25°", "19°", "DESK", "13%", "8.0/31.9 GB", "↓ Mạng", "1.2 MB/s", "2 ngày 2 giờ", "Windows 11", "50°C", "Claude · Max",
    "Hôm nay 1.2M", "Đã chi hôm nay $1.50", "SSL còn 9 ngày", "Ngừng redis", "Nha sĩ", "Phòng khám",
    "5 giờ · 11:00", "70%", "mất kết nối", "Họp", "(đã ẩn)", "5", " ngày   ", "Năm mới", "Chạm" }) do
    assert(page:find(want, 1, true), "missing " .. want .. " in\n" .. page)
end

-- A failure keeps the last readings and says why.
for status, why in pairs({ [401] = "khoá", [404] = "chưa bật", [500] = "Không kết nối" }) do
    response = { status = status, body = "no" }
    run_tick(p)
    page = screen_text(p)
    assert(page:find("Số liệu lúc 10:00", 1, true) and page:find(why, 1, true) and page:find("DESK", 1, true), page)
end
response = {}
run_tick(p)
assert(screen_text(p):find("Không kết nối", 1, true))

-- Whatever the screen and layout, no column runs over, no title stands alone,
-- and the pages together hold everything.
local function check_pages(label)
    local q = plugin()
    response = { status = 200, body = "ok", data = data }
    q:show()
    run_tick(q)
    local board = q.board
    for index = 1, board.pages do
        local page = board[1][1]
        local total = page:getSize().h
        assert(total <= board.dimen.h - 20, label .. ": page " .. index .. " is " .. total .. " of " .. board.dimen.h)
        board:turn(1)
    end
    local seen = all_text(q)
    board:onClose()
    return seen, board
end
for height = 700, 1900, 37 do
    for _, columns in ipairs({ 1, 2 }) do
        for _, size in ipairs({ "small", "large" }) do
            screen_height = height
            settings.stathub_view = { columns = columns, size = size }
            local seen = check_pages(height .. "x" .. columns .. size)
            for _, want in ipairs({ "Windows 11", "Ngừng redis", "Phòng khám", "Năm mới" }) do
                assert(seen:find(want, 1, true), height .. "x" .. columns .. size .. ": lost " .. want)
            end
        end
    end
end
screen_height = 420 -- too short for some rows: nothing may run over
check_pages("tiny")
screen_height = 1448

-- Hidden sections, brief detail and the order are obeyed.
settings.stathub_view = { order = { "countdowns", "events" }, hidden = { servers = true, clock = true },
    brief = { computer = true, ai = true } }
local seen = check_pages("chosen")
assert(not seen:find("redis", 1, true) and not seen:find("10:00", 1, true))
assert(not seen:find("Windows 11", 1, true) and not seen:find("Claude · Max", 1, true) and seen:find("Claude", 1, true))
assert(seen:find("Đếm ngược", 1, true) < seen:find("Hôm nay", 1, true))
assert(seen:find("Thời tiết", 1, true), "sections missing from a saved order must stay")

-- Landscape turns the screen for the page, and turns it back.
settings.stathub_view = { landscape = true, columns = 2 }
local wide = plugin()
wide:show()
assert(rotation == 1 and wide.board.dimen.w == 1448)
wide.board:onClose()
assert(rotation == 0)

-- With several pages the sides and page keys turn, and the middle closes.
settings.stathub_view = { size = "large" }
screen_height = 900
local turning = plugin()
response = { status = 200, body = "ok", data = data }
turning:show()
run_tick(turning)
local board = turning.board
assert(board.pages > 1 and screen_text(turning):find("Trang 1/", 1, true))
board:onTap(nil, { pos = { x = 1000 } })
assert(board.index == 2)
board:onTap(nil, { pos = { x = 10 } })
assert(board.index == 1)
board:onAnyKey(nil, { key = "RPgBack" })
assert(board.index == board.pages)
board:onAnyKey(nil, { key = "RPgFwd" })
assert(board.index == 1)
board:onTap(nil, { pos = { x = 536 } })
assert(turning.board == nil)
screen_height = 1448

-- Damaged settings and missing fields do not stop the page.
for _, damaged in ipairs({ 5, "oops", true, { order = "clock", hidden = true, brief = 2, minutes = "abc" } }) do
    settings.stathub_view = damaged
    local broken = plugin()
    response = { status = 200, body = "ok", data = { time = "1", date = "d", weather = { high = 9, low = 1,
        forecast = { { weekday = 7 } } }, servers = { { offline = true }, {} } } }
    broken:show()
    run_tick(broken)
    assert(all_text(broken):find("1–9°", 1, true))
    broken.board:onClose()
end
settings.stathub_view = nil

-- A long interval wakes the PC first and shows the answer after it.
settings.stathub_view = { minutes = 5 }
local slow = plugin()
response = { status = 200, body = "ok", data = data }
slow:show()
run_tick(slow)
run_tick(slow)
assert(slow.count == 2 and slow.waking)
run_tick(slow)
assert(slow.count == 2 and not slow.waking, "the waking read was shown")
run_tick(slow)
assert(slow.count == 3)
slow.board:onClose()
settings.stathub_view = nil

-- Rings and bars paint themselves; run that with the reader's kind of colour.
do
    local painted = 0
    local screen_bb = { paintRectRGB32 = function() painted = painted + 1 end }
    local function paint(widget)
        if widget.thick or (widget.color and widget.value) then
            if widget.thick and widget[1] then widget[1].paintTo = function() end end
            widget:paintTo(screen_bb, 0, 0)
        end
        for _, child in ipairs(widget) do paint(child) end
    end
    settings.stathub_view = nil
    local painter = plugin()
    painter:show()
    run_tick(painter)
    for _ = 1, painter.board.pages do
        paint(painter.board[1])
        painter.board:turn(1)
    end
    assert(painted > 0, "nothing was painted")
    painter.board:onClose()
end

-- The reader's StatHub app opens the page, whatever the autostart choice.
do
    settings.stathub_view = nil
    local before = settings.stathub_autostart
    settings.stathub_autostart = false
    local reader = plugin()
    assert(not reader.board)
    local asked = true
    reader.openAsked = function() local now = asked; asked = false; return now end
    reader:onResume()
    assert(reader.board, "the app did not open the page")
    local board = reader.board
    asked = true
    reader:onResume()
    assert(reader.board == board, "a second page was opened")
    reader.board:onClose()
    reader:onResume()
    assert(not reader.board, "the page came back by itself")
    asked = true
    reader.opening = nil
    reader:openAtStart()
    assert(reader.opening, "the app did not open the page at start")
    package.loaded["ui/uimanager"]:unschedule(reader.opening)
    settings.stathub_autostart = before
end

-- Tapping the page away ends the StatHub app, and nothing else.
do
    settings.stathub_view = nil
    local quits = 0
    for _, case in ipairs({ { app = false, quits = 0 }, { app = true, quits = 1 } }) do
        local reader = plugin()
        reader.isApp = function() return case.app end
        reader.quit = function() quits = quits + 1 end
        reader:show()
        reader.board:onClose()
        assert(quits == case.quits, "wrong exit for app = " .. tostring(case.app))
        reader:show()
        reader:onCloseWidget()
        assert(quits == case.quits, "closed by KOReader, not by the owner")
        quits = 0
    end
end

-- The reader's battery sits on the clock card.
do
    settings.stathub_view = nil
    local device = package.loaded["device"]
    local charging = false
    device.getPowerDevice = function()
        return { getCapacity = function() return 82 end, isCharging = function() return charging end }
    end
    local reader = plugin()
    reader:show()
    run_tick(reader)
    assert(all_text(reader):find("82%", 1, true), "no battery level")
    local function has_bolt(widget)
        if widget.file and widget.file:find("bolt.svg", 1, true) then return true end
        for _, child in ipairs(widget) do
            if has_bolt(child) then return true end
        end
        return false
    end
    assert(not has_bolt(reader.board[1]), "bolt while not charging")
    charging = true
    reader:draw("ui")
    assert(has_bolt(reader.board[1]), "no bolt while charging")
    assert(all_text(reader):find("82%", 1, true))
    reader.board:onClose()
    device.getPowerDevice = nil
end

-- The system is told to stay awake only while the page is up and asked to.
do
    local told = 0
    settings.stathub_view = nil
    local reader = plugin()
    reader.banSleep = function(_, seconds) assert(seconds == 90); told = told + 1 end
    local power_off
    reader.autoPowerOff = function(_, allowed) power_off = allowed end
    reader:show()
    assert(told == 1 and reader:keepsAwake())
    assert(power_off == false, "the power-off timer still runs")
    reader:onSuspend()
    assert(power_off == true, "a locked reader must be able to power off")
    reader:onResume()
    assert(power_off == false)
    told = 1
    reader:stayAwake()
    assert(told == 2)
    settings.stathub_awake = false
    reader:stayAwake()
    assert(told == 2, "told to stay awake when switched off")
    assert(power_off == true, "power off stays switched off")
    settings.stathub_awake = nil
    reader:stayAwake()
    told, settings.stathub_awake = 2, false
    settings.stathub_awake = nil
    reader:stayAwake()
    settings.stathub_awake = nil
    reader:stayAwake()
    told = 2
    assert(power_off == false)
    reader.board:onClose()
    assert(power_off == true, "closing the page must restore power off")
    reader:stayAwake()
    assert(told == 2, "told to stay awake after the page closed")
end

-- The list of sections saves what was ticked and moved, and redraws.
settings.stathub_view = nil
local chooser = plugin()
chooser:show()
run_tick(chooser)
chooser.board:onHold()
local sorter = shown[#shown]
assert(#sorter.item_table == 11)
for _, item in ipairs(sorter.item_table) do
    assert(item.text, item.id)
    if item.id == "computer" then item.callback() end
end
table.insert(sorter.item_table, 1, table.remove(sorter.item_table))
sorter.callback()
assert(settings.stathub_view.hidden.computer and settings.stathub_view.order[1] == "extraAI")
assert(not all_text(chooser):find("DESK", 1, true))
chooser.board:onClose()
settings.stathub_view = nil

-- Closing stops the timer and lets the reader sleep again.
p.board:onClose()
assert(p.board == nil and standby == 0 and share.pause_auto_suspend == nil and next(tasks) == nil)

-- Without a key nothing is read.
local bare = plugin()
bare.config = {}
bare:show()
assert(bare.board == nil and shown[#shown].text:find("Chưa có cấu hình", 1, true))

-- Without Wi-Fi the page still shows, and reads again once connected.
connected = false
local offline = plugin()
response = {}
offline:show()
assert(offline.board and when_connected, "no page without Wi-Fi")
run_tick(offline)
assert(screen_text(offline):find("Không kết nối", 1, true))
connected = true
response = { status = 200, body = "ok", data = data }
when_connected()
run_tick(offline)
assert(screen_text(offline):find("DESK", 1, true))
offline.board:onClose()

-- With autostart the page opens once for each run of KOReader.
local first = plugin()
first.config.autostart = true
first:openAtStart()
local opener = next(tasks)
assert(opener, "nothing scheduled at start")
tasks[opener] = nil
opener()
assert(first.board)
first.board:onClose()
first:openAtStart()
assert(next(tasks) == nil, "opened twice")

share.stathub_started = nil
settings.stathub_autostart = false
first:openAtStart()
assert(next(tasks) == nil, "the choice in the menu was ignored")

print("StatHub plugin: ok")
