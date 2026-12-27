--[[--
Draws the StatHub Overview full screen and reads it again each minute.

What is shown, its order and the layout are chosen in the menu of the reader.

scripts/install-koreader.ps1 copies this folder to the reader and writes
config.lua with the address of the PC and the key.

@module koplugin.StatHub
--]]--

local Blitbuffer = require("ffi/blitbuffer")
local Device = require("device")
local Font = require("ui/font")
local FrameContainer = require("ui/widget/container/framecontainer")
local Geom = require("ui/geometry")
local GestureRange = require("ui/gesturerange")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local HorizontalSpan = require("ui/widget/horizontalspan")
local ImageWidget = require("ui/widget/imagewidget")
local InfoMessage = require("ui/widget/infomessage")
local InputContainer = require("ui/widget/container/inputcontainer")
local InputDialog = require("ui/widget/inputdialog")
local NetworkMgr = require("ui/network/manager")
local PluginShare = require("pluginshare")
local SortWidget = require("ui/widget/sortwidget")
local TextWidget = require("ui/widget/textwidget")
local UIManager = require("ui/uimanager")
local VerticalGroup = require("ui/widget/verticalgroup")
local VerticalSpan = require("ui/widget/verticalspan")
local Widget = require("ui/widget/widget")
local WidgetContainer = require("ui/widget/container/widgetcontainer")
local json = require("json")
local logger = require("logger")

local Screen = Device.screen

local FULL_REFRESH_EVERY = 10 -- clears the ghosting of e-ink
local BODY_LIMIT = 64 * 1024

local WORDS = {
    vi = {
        weekdays = { "Chủ nhật", "Thứ hai", "Thứ ba", "Thứ tư", "Thứ năm", "Thứ sáu", "Thứ bảy" },
        short_weekdays = { "CN", "T2", "T3", "T4", "T5", "T6", "T7" },
        computer = "Máy tính", memory = "RAM", disk = "Ổ đĩa", temperature = "Nhiệt độ",
        ai = "Hạn mức AI còn lại", hours = "5 giờ", week = "Tuần", servers = "Máy chủ", offline = "mất kết nối",
        today = "Hôm nay", reminders = "Nhắc việc", countdowns = "Đếm ngược", days = "%d ngày", hidden = "(đã ẩn)",
        stale = "(số liệu cũ)", loading = "Đang đọc từ máy tính…", close = "Chạm để thoát",
        unreachable = "Không kết nối được máy tính. Kiểm tra Wi-Fi và StatHub.",
        denied = "Máy tính không nhận khoá. Hãy chạy lại script cài đặt.",
        off = "StatHub chưa bật cho máy đọc sách. Hãy chạy script cài đặt trên máy tính.",
        since = "Số liệu lúc %s", setup = "Chưa có cấu hình. Hãy chạy script cài đặt trên máy tính.",
        weather = "Thời tiết", forecast = "Dự báo", later = "Sắp tới", clock = "Giờ và ngày (luôn ở trên cùng)", extraAI = "AI khác",
        lunar = "Âm lịch %s", leap = " (nhuận)", humidity = "Ẩm", wind = "Gió", uv = "UV", gpuMemory = "VRAM", fan = "Quạt",
        network = "Mạng", uptime = "Đã bật", cpuClock = "Xung CPU", hoursShort = "giờ", daysShort = "ngày",
        session = "Phiên", todayTokens = "Hôm nay", weekTokens = "Tuần này", requests = "Yêu cầu",
        spent = "Đã chi", balance = "Còn", ping = "Ping", load = "Tải", running = "Đang chạy", stopped = "Ngừng", ssl = "SSL còn %d ngày",
        page = "Trang %d/%d", turn = "Chạm trái/phải để lật trang, giữa để thoát", nothing = "Chưa chọn mục nào để hiển thị.",
        sections = "Mục hiển thị và thứ tự", details = "Mức chi tiết", layout = "Bố cục",
        detail_weather = "Thời tiết đầy đủ", detail_computer = "Máy tính đầy đủ", detail_ai = "Token và gói AI",
        detail_servers = "Máy chủ đầy đủ", detail_lunar = "Ngày âm lịch",
        one_column = "1 cột", two_columns = "2 cột", small = "Chữ nhỏ", medium = "Chữ vừa", large = "Chữ lớn",
        landscape = "Xoay ngang", every = "Đọc lại mỗi %d phút",
        show = "Hiện bảng thông tin", autostart = "Tự mở cùng KOReader", awake = "Giữ máy luôn thức khi đang xem", address = "Địa chỉ máy tính", cancel = "Huỷ", save = "Lưu",
    },
    en = {
        weekdays = { "Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday" },
        short_weekdays = { "Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat" },
        computer = "Computer", memory = "RAM", disk = "Disk", temperature = "Temperature",
        ai = "AI quota left", hours = "5 hours", week = "Week", servers = "Servers", offline = "offline",
        today = "Today", reminders = "Reminders", countdowns = "Countdowns", days = "%d days", hidden = "(hidden)",
        stale = "(old reading)", loading = "Reading from the computer…", close = "Tap to close",
        unreachable = "Cannot reach the computer. Check Wi-Fi and StatHub.",
        denied = "The computer refused the key. Run the install script again.",
        off = "StatHub is not set up for an e-reader. Run the install script on the computer.",
        since = "Readings from %s", setup = "Not set up. Run the install script on the computer.",
        weather = "Weather", forecast = "Forecast", later = "Coming up", clock = "Time and date (always on top)", extraAI = "Other AI",
        lunar = "Lunar %s", leap = " (leap)", humidity = "Humidity", wind = "Wind", uv = "UV", gpuMemory = "VRAM", fan = "Fan",
        network = "Network", uptime = "Up", cpuClock = "CPU clock", hoursShort = "h", daysShort = "d",
        session = "Session", todayTokens = "Today", weekTokens = "Week", requests = "Requests",
        spent = "Spent", balance = "Left", ping = "Ping", load = "Load", running = "Running", stopped = "Down", ssl = "SSL %d days left",
        page = "Page %d/%d", turn = "Tap left or right to turn, the middle to close", nothing = "No section is chosen.",
        sections = "Sections and their order", details = "Detail", layout = "Layout",
        detail_weather = "Full weather", detail_computer = "Full computer", detail_ai = "AI tokens and plan",
        detail_servers = "Full servers", detail_lunar = "Lunar date",
        one_column = "1 column", two_columns = "2 columns", small = "Small text", medium = "Medium text", large = "Large text",
        landscape = "Landscape", every = "Read every %d min",
        show = "Show dashboard", autostart = "Open with KOReader", awake = "Keep the reader awake while shown", address = "Computer address", cancel = "Cancel", save = "Save",
    },
}

-- WMO weather codes, as Open-Meteo reports them.
local SKY = {
    { 0, "Trời quang", "Clear" }, { 2, "Ít mây", "Partly cloudy" }, { 3, "Nhiều mây", "Cloudy" },
    { 48, "Sương mù", "Fog" }, { 57, "Mưa phùn", "Drizzle" }, { 67, "Mưa", "Rain" }, { 77, "Tuyết", "Snow" },
    { 82, "Mưa rào", "Showers" }, { 86, "Mưa tuyết", "Snow showers" }, { 99, "Dông", "Thunderstorm" },
}

local function sky(code, language)
    if not code then return nil end
    for _, row in ipairs(SKY) do
        if code <= row[1] then return language == "vi" and row[2] or row[3] end
    end
end

local ICONS = { { 0, "clear" }, { 2, "partly" }, { 3, "cloudy" }, { 48, "fog" }, { 57, "drizzle" },
    { 67, "rain" }, { 77, "snow" }, { 82, "showers" }, { 86, "snow" }, { 99, "thunder" } }

local function icon_name(code)
    for _, row in ipairs(ICONS) do
        if code and code <= row[1] then return row[2] end
    end
    return "cloudy"
end

local function percent(value)
    return value and (value .. "%") or "–"
end

local SECTIONS = { "clock", "weather", "ai", "computer", "events", "reminders", "forecast", "later",
    "countdowns", "servers", "extraAI" }
local DETAILS = { "lunar", "weather", "computer", "ai", "servers" }
local SCALES = { small = 0.85, medium = 1, large = 1.2 }

-- What the reader shows, as chosen in its menu. Sections that a later version
-- adds join the end of a saved order.
local function table_or_empty(value)
    return type(value) == "table" and value or {}
end

local function saved_view()
    return table_or_empty(G_reader_settings:readSetting("stathub_view"))
end

local function view_settings()
    local saved = saved_view()
    local order, known = {}, {}
    for _, id in ipairs(SECTIONS) do known[id] = true end
    for _, id in ipairs(table_or_empty(saved.order)) do
        if known[id] then
            table.insert(order, id)
            known[id] = nil
        end
    end
    for _, id in ipairs(SECTIONS) do
        if known[id] then table.insert(order, id) end
    end
    return {
        order = order,
        hidden = table_or_empty(saved.hidden),
        brief = table_or_empty(saved.brief),
        columns = saved.columns == 1 and 1 or 2,
        size = SCALES[saved.size] and saved.size or "medium",
        landscape = saved.landscape == true,
        minutes = (saved.minutes == 2 or saved.minutes == 5) and saved.minutes or 1,
    }
end

-- Not every widget of KOReader has free().
local function discard(widget)
    if widget.free then widget:free() end
end

-- Colours show on a Kaleido screen and turn into dark greys elsewhere.
local function rgb(r, g, b) return Blitbuffer.ColorRGB32(r, g, b, 0xFF) end
local INK = {
    good = rgb(0x1f, 0x6f, 0xb2), warn = rgb(0xc0, 0x70, 0x00), bad = rgb(0xb0, 0x20, 0x20),
    track = rgb(0xd6, 0xd6, 0xd6),
}

local function fill(bb, x, y, w, h, color)
    if w <= 0 or h <= 0 then return end
    if bb.paintRectRGB32 then
        bb:paintRectRGB32(x, y, w, h, color)
    else
        bb:paintRect(x, y, w, h, color)
    end
end

-- How full is too full, and how little quota is left.
local function load_color(value) return value >= 90 and INK.bad or value >= 75 and INK.warn or INK.good end
local function left_color(value) return value < 15 and INK.bad or value < 30 and INK.warn or INK.good end

local Bar = Widget:extend{ width = 0, height = 0, value = 0, color = nil }

function Bar:getSize() return Geom:new{ w = self.width, h = self.height } end

function Bar:paintTo(bb, x, y)
    fill(bb, x, y, self.width, self.height, INK.track)
    fill(bb, x, y, math.floor(self.width * math.max(0, math.min(100, self.value)) / 100 + 0.5), self.height, self.color)
end

-- A ring that fills clockwise from the top, with the value in its middle.
local Ring = Widget:extend{ size = 0, thick = 0, value = 0, color = nil }

function Ring:getSize() return Geom:new{ w = self.size, h = self.size } end

function Ring:paintTo(bb, x, y)
    local radius = self.size / 2
    local inner = radius - self.thick
    local turn = math.max(0, math.min(100, self.value)) / 100 * 2 * math.pi
    for row = 0, self.size - 1 do
        local dy = row + 0.5 - radius
        local start, part
        -- One rectangle for each run of pixels of one colour. Parts are told
        -- apart by number: the reader's colours cannot be compared with nil.
        for column = 0, self.size do
            local dx = column + 0.5 - radius
            local distance = dx * dx + dy * dy
            local next_part = nil
            if column < self.size and distance <= radius * radius and distance >= inner * inner then
                next_part = math.atan2(dx, -dy) % (2 * math.pi) < turn and 1 or 2
            end
            if next_part ~= part then
                if part then
                    fill(bb, x + start, y + row, column - start, 1, part == 1 and self.color or INK.track)
                end
                start, part = column, next_part
            end
        end
    end
    local label = self[1]
    if label then
        local size = label:getSize()
        label:paintTo(bb, x + math.floor(radius - size.w / 2), y + math.floor(radius - size.h / 2))
    end
end

function Ring:free()
    if self[1] then self[1]:free() end
end

--- The full-screen page. It only draws; the plugin reads the data.
local Board = InputContainer:extend{
    covers_fullscreen = true,
    data = nil,
    note = nil,
    words = nil,
    language = nil,
    view = nil,
    on_close = nil,
    on_settings = nil,
}

function Board:init()
    self.dimen = Geom:new{ x = 0, y = 0, w = Screen:getWidth(), h = Screen:getHeight() }
    self.index, self.pages = 1, 1
    if Device:isTouchDevice() then
        self.ges_events.Tap = { GestureRange:new{ ges = "tap", range = self.dimen } }
        self.ges_events.Hold = { GestureRange:new{ ges = "hold", range = self.dimen } }
    end
    if Device:hasKeys() then
        -- Some PocketBooks have no Back key, so any key but a page key closes.
        self.key_events.AnyKey = { { Device.input.group.Any } }
    end
    self:build()
end

function Board:space(size)
    return VerticalSpan:new{ width = Screen:scaleBySize(size) }
end

function Board:text(content, size, bold, width)
    return TextWidget:new{
        text = content, face = Font:getFace("cfont", math.floor(size * SCALES[self.view.size] + 0.5)),
        bold = bold, max_width = width or self.inner,
    }
end

function Board:row(label, value, size, bold_label)
    local right = self:text(value, size, true, math.floor(self.inner * 0.65))
    local left = self:text(label, size, bold_label, self.inner - right:getSize().w - Screen:scaleBySize(8))
    return HorizontalGroup:new{
        left,
        HorizontalSpan:new{ width = math.max(0, self.inner - left:getSize().w - right:getSize().w) },
        right,
    }
end

-- A label and its value above a bar. They stay together.
function Board:bar(label, value, shown, color)
    return VerticalGroup:new{
        align = "left",
        self:row(label, shown or percent(value), 16),
        Bar:new{ width = self.inner, height = Screen:scaleBySize(9), value = value, color = color },
        self:space(5),
    }
end

-- Rings side by side, each with its name below, spread over the width.
function Board:rings(list, largest)
    if #list == 0 then return nil end
    local count = math.max(#list, 3)
    local cell = math.floor(self.inner / count)
    local size = math.min(cell - Screen:scaleBySize(8), Screen:scaleBySize(largest))
    local group = { align = "top" }
    for _, ring in ipairs(list) do
        local name = self:text(ring.label, 14, false, cell)
        local side = math.floor((cell - size) / 2)
        table.insert(group, VerticalGroup:new{
            align = "center",
            HorizontalGroup:new{
                HorizontalSpan:new{ width = side },
                Ring:new{ size = size, thick = math.max(4, math.floor(size / 9)), value = ring.value,
                    color = load_color(ring.value),
                    self:text(percent(ring.value), math.floor(largest / (#list > 3 and 6 or 5)), true, size) },
                HorizontalSpan:new{ width = cell - size - side },
            },
            name,
        })
    end
    return HorizontalGroup:new(group)
end

function Board:icon(code, size)
    local side = Screen:scaleBySize(size)
    return ImageWidget:new{
        file = self.icons .. "/" .. icon_name(code) .. ".svg",
        width = side, height = side, alpha = true,
    }
end

-- A name with lines of details below it.
function Board:entry(name, lines, graphic)
    local group = { align = "left", self:text(name, 17, true) }
    if graphic then table.insert(group, graphic) end
    for _, line in ipairs(lines) do
        if line ~= "" then table.insert(group, self:text(line, 14)) end
    end
    table.insert(group, self:space(6))
    return VerticalGroup:new(group)
end

local function join(parts, between)
    local out = {}
    -- A part that is missing leaves no gap behind.
    for index = 1, table.maxn(parts) do
        if parts[index] and parts[index] ~= "" then table.insert(out, parts[index]) end
    end
    return table.concat(out, between or "   ")
end

local function named(name, value)
    if value == nil or value == "" then return nil end
    return name .. " " .. value
end

-- Bars of the quota that is left, one for each window.
function Board:quotas(name, source, lines)
    local words = self.words
    local group = { align = "left", self:text(name, 17, true) }
    for _, window in ipairs({ { words.hours, source.fiveHours, source.fiveHoursReset },
        { words.week, source.week, source.weekReset } }) do
        local label, value, reset = window[1], window[2], window[3]
        if value then
            table.insert(group, self:bar(reset and (label .. " · " .. reset) or label, value, nil, left_color(value)))
        end
    end
    for _, line in ipairs(lines) do
        if line ~= "" then table.insert(group, self:text(line, 14)) end
    end
    table.insert(group, self:space(6))
    return VerticalGroup:new(group)
end

function Board:items(items)
    local rows = {}
    for _, item in ipairs(items or {}) do
        local name = item.title ~= "" and item.title or self.words.hidden
        local when = item.when or ""
        if item.days then when = self.words.days:format(item.days) end
        if item.place and item.place ~= "" then
            table.insert(rows, VerticalGroup:new{ align = "left", self:row(name, when, 16), self:text(item.place, 13) })
        else
            table.insert(rows, self:row(name, when, 16))
        end
    end
    return rows
end

-- Each builder returns the title of a card and its rows, which are never cut in
-- half between two columns.
local BUILD = {}

function BUILD.weather(self, data)
    local words, weather, unit = self.words, data.weather, "°" .. (data.unit or "C")
    if not weather then return end
    local icon = self:icon(weather.code, 68)
    local gap = Screen:scaleBySize(12)
    local width = self.inner - icon:getSize().w - gap
    local side = { align = "left" }
    if weather.temperature then
        table.insert(side, self:text(weather.temperature .. unit, 34, true, width))
    end
    local range = weather.high and weather.low and (weather.low .. "–" .. weather.high .. "°")
    local line = join({ sky(weather.code, self.language), range }, " · ")
    if line ~= "" then table.insert(side, self:text(line, 16, false, width)) end
    if weather.place then table.insert(side, self:text(weather.place, 14, false, width)) end
    local rows = { HorizontalGroup:new{ icon, HorizontalSpan:new{ width = gap }, VerticalGroup:new(side) } }
    if not self.view.brief.weather then
        local more = join{ named(words.humidity, weather.humidity and (weather.humidity .. "%")),
            named(words.wind, weather.wind and (weather.wind .. " km/h")), named(words.uv, weather.uv) }
        if more ~= "" then table.insert(rows, self:text(more, 15)) end
    end
    return words.weather, rows
end

-- The coming days side by side.
function BUILD.forecast(self, data)
    local days = data.weather and data.weather.forecast or {}
    if #days == 0 then return end
    local cell = math.floor(self.inner / math.max(#days, 4))
    local row = { align = "top" }
    for _, day in ipairs(days) do
        local name = (self.words.short_weekdays[(day.weekday or 0) + 1] or "") .. " " .. (day.date or "")
        local column = { align = "center", self:text(name, 12, false, cell), self:icon(day.code, 34) }
        if day.high then table.insert(column, self:text(day.high .. "°", 16, true, cell)) end
        if day.low then table.insert(column, self:text(day.low .. "°", 14, false, cell)) end
        -- The span gives every day the same width.
        table.insert(column, HorizontalSpan:new{ width = cell })
        table.insert(row, VerticalGroup:new(column))
    end
    return self.words.forecast, { HorizontalGroup:new(row) }
end

function BUILD.computer(self, data)
    local words, host = self.words, data.host
    if not host then return end
    local full, rows, list = not self.view.brief.computer, {}, {}
    local function ring(label, value)
        if value then table.insert(list, { label = label, value = value }) end
    end
    ring("CPU", host.cpu)
    ring(words.memory, host.memory)
    ring(words.disk, host.disk)
    ring("GPU", host.gpu)
    local rings = self:rings(list, 84)
    if rings then table.insert(rows, rings) end
    local function line(label, value)
        if value and value ~= "" then table.insert(rows, self:row(label, value, 15)) end
    end
    line(words.temperature, host.temperature and (host.temperature .. "°" .. (data.unit or "C")))
    if full then
        line(words.memory, host.memorySize)
        line(words.disk, host.diskSize)
        line(words.gpuMemory, host.gpuMemory)
        line(words.cpuClock, host.cpuClock)
        line(words.fan, host.fan and (host.fan .. " rpm"))
        line("↓ " .. words.network, host.down)
        line("↑ " .. words.network, host.up)
        local hours = host.uptimeHours
        line(words.uptime, hours and (math.floor(hours / 24) .. " " .. words.daysShort .. " " .. (hours % 24) .. " " .. words.hoursShort))
        if host.os then table.insert(rows, self:text(host.os, 13)) end
    end
    -- One block, so that the card is not split between two columns.
    if #rows == 0 then return end
    local block = { align = "left" }
    for _, row in ipairs(rows) do table.insert(block, row) end
    return data.name or words.computer, { VerticalGroup:new(block) }
end

function BUILD.ai(self, data)
    local words, rows = self.words, {}
    local full = not self.view.brief.ai
    for _, ai in ipairs(data.ai or {}) do
        local lines = {}
        if full then
            table.insert(lines, join{ named(words.session, ai.session), named(words.todayTokens, ai.today) })
            table.insert(lines, join{ named(words.weekTokens, ai.weekTokens), named(words.requests, ai.requests) })
        end
        local name = join({ ai.name or "", full and ai.plan, ai.stale and words.stale }, " · ")
        table.insert(rows, self:quotas(name, ai, lines))
    end
    return words.ai, rows
end

function BUILD.extraAI(self, data)
    local words, rows = self.words, {}
    for _, ai in ipairs(data.extraAI or {}) do
        local lines = { join{ named(words.spent .. " " .. words.todayTokens:lower(), ai.spentToday),
            named(words.spent .. " " .. words.weekTokens:lower(), ai.spentWeek) },
            join{ named(words.balance, ai.balance), named("Token", ai.today) } }
        local name = join({ ai.name or "", not self.view.brief.ai and ai.plan, ai.stale and words.stale }, " · ")
        table.insert(rows, self:quotas(name, ai, lines))
    end
    return words.extraAI, rows
end

function BUILD.servers(self, data)
    local words, rows = self.words, {}
    for _, server in ipairs(data.servers or {}) do
        local lines, rings = {}, nil
        if server.offline then
            lines = { words.offline }
        else
            local list = {}
            for _, value in ipairs({ { "CPU", server.cpu }, { words.memory, server.memory }, { words.disk, server.disk } }) do
                if value[2] then table.insert(list, { label = value[1], value = value[2] }) end
            end
            rings = self:rings(list, 62)
            if not self.view.brief.servers then
                table.insert(lines, join{ server.memorySize and ("RAM " .. server.memorySize),
                    server.diskSize and (words.disk .. " " .. server.diskSize) })
                table.insert(lines, join{ named("↓", server.down), named("↑", server.up) })
                table.insert(lines, named(words.ping, server.ping and (server.ping .. " ms")) or "")
                table.insert(lines, join{ named(words.load, server.load),
                    named(words.uptime, server.uptimeDays and (server.uptimeDays .. " " .. words.daysShort)) })
                table.insert(lines, join{ server.sslDays and words.ssl:format(server.sslDays), server.os })
                table.insert(lines, named(words.running, server.running and table.concat(server.running, ", ")) or "")
            end
            -- A stopped service shows even when the rest is brief.
            table.insert(lines, named(words.stopped, server.stopped and table.concat(server.stopped, ", ")) or "")
        end
        table.insert(rows, self:entry(server.name or "", lines, rings))
    end
    return words.servers, rows
end

function BUILD.events(self, data) return self.words.today, self:items(data.events) end
function BUILD.later(self, data) return self.words.later, self:items(data.later) end
function BUILD.reminders(self, data) return self.words.reminders, self:items(data.reminders) end

-- The days that are left stand out in large figures.
function BUILD.countdowns(self, data)
    local rows = {}
    for _, item in ipairs(data.countdowns or {}) do
        local days = self:text(tostring(item.days or 0), 30, true, math.floor(self.inner * 0.4))
        local unit = self:text(" " .. self.words.daysShort .. "   ", 14)
        local title = item.title ~= "" and item.title or self.words.hidden
        table.insert(rows, HorizontalGroup:new{ days, unit,
            self:text(title, 16, false, self.inner - days:getSize().w - unit:getSize().w) })
    end
    return self.words.countdowns, rows
end

-- A rounded frame around a title and rows. Its content is self.inner wide.
function Board:card(rows)
    local group = { align = "left", HorizontalSpan:new{ width = self.inner } }
    for _, row in ipairs(rows) do table.insert(group, row) end
    return FrameContainer:new{
        background = Blitbuffer.COLOR_WHITE, color = Blitbuffer.COLOR_DARK_GRAY,
        bordersize = Screen:scaleBySize(1), radius = Screen:scaleBySize(10),
        padding = Screen:scaleBySize(9), margin = 0,
        VerticalGroup:new(group),
    }
end

-- What a card adds around its content.
function Board:frame()
    return Screen:scaleBySize(9) + Screen:scaleBySize(1)
end

-- The reader's own battery, as a ring. It shows nothing on a device that
-- cannot tell.
function Board:battery()
    local ok, level, charging = pcall(function()
        local power = Device:getPowerDevice()
        return power:getCapacity(), power:isCharging()
    end)
    if not (ok and level) then return nil end
    local size = Screen:scaleBySize(62)
    local label = self:text(percent(level), 13, true, size)
    -- A bolt above the figure while the reader charges.
    if charging then
        local side = Screen:scaleBySize(17)
        label = VerticalGroup:new{ align = "center",
            ImageWidget:new{ file = self.icons .. "/bolt.svg", width = side, height = side, alpha = true }, label }
    end
    return Ring:new{
        size = size, thick = math.max(4, math.floor(size / 9)), value = level, color = left_color(level), label,
    }
end

-- The clock stands across the top of every page.
function Board:clock()
    local data, words = self.data, self.words
    local weekday = words.weekdays[(data.weekday or 0) + 1] or ""
    local time = self:text(data.time, 50, true)
    local gap = Screen:scaleBySize(14)
    local battery = self:battery()
    local width = self.inner - time:getSize().w - gap
    if battery then width = width - battery:getSize().w - gap end
    local side = { align = "left", self:text(weekday, 18, true, width), self:text(data.date, 17, false, width) }
    if data.lunar and not self.view.brief.lunar then
        table.insert(side, self:text(words.lunar:format(data.lunar .. (data.lunarLeap and words.leap or "")), 14, false, width))
    end
    side = VerticalGroup:new(side)
    local row = { time, HorizontalSpan:new{ width = gap }, side }
    if battery then
        -- The span pushes the battery to the right edge.
        local used = time:getSize().w + gap + side:getSize().w + battery:getSize().w
        table.insert(row, HorizontalSpan:new{ width = math.max(gap, self.inner - used) })
        table.insert(row, battery)
    end
    return self:card({ HorizontalGroup:new(row) })
end

local function height_of(widgets)
    local height = 0
    for _, widget in ipairs(widgets) do height = height + widget:getSize().h end
    return height
end

local function discard_all(widgets)
    for _, widget in ipairs(widgets) do discard(widget) end
end

-- Drops detail lines of an entry that is taller than a whole column, keeping
-- its name, its first line and its last one, which tells what has stopped.
function Board:fit(row, room)
    while row.align and #row > 2 and row:getSize().h > room do
        discard(table.remove(row, math.max(2, #row - 2)))
        -- KOReader remembers the size of a group.
        if row.resetLayout then row:resetLayout() end
    end
end

-- Flows the cards into columns of the given height and width. A section that
-- does not fit goes on in a new card, under its title again.
function Board:flow(height, width)
    local columns = { { used = 0, VerticalGroup:new{ align = "left" } } }
    local column, open = columns[1], nil
    local around, gap = 2 * self:frame(), Screen:scaleBySize(8)
    local function close()
        if not open then return end
        table.insert(column[1], self:card(open.rows))
        table.insert(column[1], self:space(8))
        column.used = column.used + around + open.height + gap
        open = nil
    end
    local function turn()
        close()
        column = { used = 0, VerticalGroup:new{ align = "left" } }
        table.insert(columns, column)
    end
    local function title_of(title)
        return { self:text(title, 17, true), self:space(5) }
    end
    for _, id in ipairs(self.view.order) do
        if BUILD[id] and not self.view.hidden[id] then
            self.inner = width - around
            local title, rows = BUILD[id](self, self.data)
            for _, row in ipairs(rows or {}) do
                local heading = title_of(title)
                local head = height_of(heading)
                self:fit(row, height - around - head - gap)
                local size = row:getSize().h
                if around + head + size + gap > height then
                    -- It fits no column at all.
                    discard(row)
                    discard_all(heading)
                else
                    if open and column.used + around + open.height + size + gap > height then turn() end
                    if open then
                        discard_all(heading)
                    else
                        if column.used + around + head + size + gap > height then turn() end
                        open = { rows = heading, height = head }
                    end
                    table.insert(open.rows, row)
                    open.height = open.height + size
                end
            end
            close()
        end
    end
    return columns
end

function Board:build()
    if self[1] then self[1]:free() end
    local padding, gutter = Screen:scaleBySize(10), Screen:scaleBySize(8)
    local width = self.dimen.w - 2 * padding
    local count = self.view.columns
    local page = VerticalGroup:new{ align = "left" }
    local footer_height = self:text(self.words.close, 14, false, width):getSize().h
    local available = self.dimen.h - 2 * padding - footer_height
    local used = 0

    self.pages = 1
    if self.data then
        if not self.view.hidden.clock then
            self.inner = width - 2 * self:frame()
            local clock = self:clock()
            used = clock:getSize().h + Screen:scaleBySize(8)
            table.insert(page, clock)
            table.insert(page, self:space(8))
        end
        local column_width = math.floor((width - (count - 1) * gutter) / count)
        local columns = self:flow(available - used, column_width)
        self.pages = math.max(1, math.ceil(#columns / count))
        self.index = math.min(math.max(self.index, 1), self.pages)

        local first = (self.index - 1) * count
        local row, tallest = { align = "top" }, 0
        for offset = 1, count do
            local column = columns[first + offset]
            if offset > 1 then table.insert(row, HorizontalSpan:new{ width = gutter }) end
            local group = column and column[1] or VerticalGroup:new{ align = "left" }
            -- Every column takes its full width, so that the next one lines up.
            table.insert(group, HorizontalSpan:new{ width = column_width })
            table.insert(row, group)
            tallest = math.max(tallest, column and column.used or 0)
        end
        for index, column in ipairs(columns) do
            if index <= first or index > first + count then discard(column[1]) end
        end
        table.insert(page, HorizontalGroup:new(row))
        used = used + tallest
        local chosen = false
        for _, id in ipairs(self.view.order) do
            chosen = chosen or not self.view.hidden[id]
        end
        if not chosen then
            local empty = self:text(self.words.nothing, 18, false, width)
            used = used + empty:getSize().h
            table.insert(page, empty)
        end
    end

    local foot = self.note
    if self.pages > 1 then
        foot = join({ self.words.page:format(self.index, self.pages), foot or self.words.turn }, " · ")
    end
    table.insert(page, VerticalSpan:new{ width = math.max(0, available - used) })
    table.insert(page, self:text(foot or self.words.close, 14, false, width))

    self[1] = FrameContainer:new{
        width = self.dimen.w, height = self.dimen.h,
        background = Blitbuffer.COLOR_WHITE, bordersize = 0, margin = 0, padding = padding,
        page,
    }
end

function Board:turn(step)
    self.index = (self.index - 1 + step) % self.pages + 1
    self:build()
    UIManager:setDirty(self, "ui")
end

function Board:onClose()
    UIManager:close(self)
    if self.on_dismiss then self.on_dismiss() end
    return true
end

-- With several pages the sides turn them, and only the middle closes.
function Board:onTap(_, gesture)
    local x = gesture and gesture.pos and gesture.pos.x
    if self.pages > 1 and x then
        if x < self.dimen.w / 3 then
            self:turn(-1)
            return true
        end
        if x > self.dimen.w * 2 / 3 then
            self:turn(1)
            return true
        end
    end
    return self:onClose()
end

function Board:onHold()
    if self.on_settings then self.on_settings() end
    return true
end

local function among(key, group)
    for _, name in ipairs(group or {}) do
        if key and key.key == name then return true end
    end
    return false
end

function Board:onAnyKey(_, key)
    local group = Device.input.group
    if self.pages > 1 and among(key, group.PgFwd) then
        self:turn(1)
    elseif self.pages > 1 and among(key, group.PgBack) then
        self:turn(-1)
    else
        UIManager:close(self)
    end
    return true
end

function Board:onCloseWidget()
    if self.on_close then self.on_close() end
    UIManager:setDirty(nil, "full")
end

local StatHub = WidgetContainer:extend{
    name = "stathub",
    is_doc_only = false,
}

function StatHub:init()
    local ok, config = pcall(dofile, self.path .. "/config.lua")
    self.config = ok and type(config) == "table" and config or {}
    local language = self.config.language or G_reader_settings:readSetting("language") or "en"
    self.language = language:sub(1, 2) == "vi" and "vi" or "en"
    self.words = WORDS[self.language]
    self.tick = function() self:refresh() end
    self.ui.menu:registerToMainMenu(self)
    self:openAtStart()
end

function StatHub:autostart()
    local choice = G_reader_settings:readSetting("stathub_autostart")
    if choice == nil then return self.config.autostart == true end
    return choice
end

-- init runs again for each book and file list, so the page opens only once.
function StatHub:openAtStart()
    local asked = self:openAsked()
    if not asked and (PluginShare.stathub_started or not self:autostart()) then return end
    if not (self:address() and self.config.key) then return end
    -- After the first screen of KOReader, which would cover the page.
    self.opening = function()
        PluginShare.stathub_started = true
        logger.info("StatHub: opening at start", asked and "from its app" or "")
        self:show()
    end
    UIManager:scheduleIn(3, self.opening)
end

-- The StatHub app on the reader leaves this flag before it brings KOReader up.
local OPEN_FLAG = "/tmp/stathub.open"

-- Whether the app asked for the page; the flag is taken away.
function StatHub:openAsked()
    local asked = os.remove(OPEN_FLAG) == true
    if asked then logger.info("StatHub: asked for by its app") end
    return asked
end

-- Whether the StatHub app on the reader started this KOReader. A KOReader that
-- was already running is not, and stays open after the page closes.
function StatHub:isApp()
    return os.getenv("STATHUB_APP") == "1"
end

function StatHub:quit()
    logger.info("StatHub: leaving the app")
    UIManager:scheduleIn(0, function()
        UIManager:broadcastEvent(require("ui/event"):new("Exit"))
    end)
end

function StatHub:address()
    return G_reader_settings:readSetting("stathub_address") or self.config.address
end

function StatHub:save(key, value)
    local saved = saved_view()
    saved[key] = value
    G_reader_settings:saveSetting("stathub_view", saved)
    if self.board then
        self.board.view, self.board.index = view_settings(), 1
        self:draw("full")
    end
end

-- Ticks choose the sections and dragging them sets the order.
function StatHub:editSections()
    local view = view_settings()
    local items, hidden = {}, {}
    for id, value in pairs(view.hidden) do hidden[id] = value end
    local titles = { computer = self.words.computer, ai = self.words.ai, servers = self.words.servers,
        events = self.words.today, reminders = self.words.reminders, countdowns = self.words.countdowns }
    for _, id in ipairs(view.order) do
        table.insert(items, {
            id = id,
            text = titles[id] or self.words[id],
            checked_func = function() return not hidden[id] end,
            callback = function() hidden[id] = not hidden[id] or nil end,
        })
    end
    UIManager:show(SortWidget:new{
        title = self.words.sections,
        item_table = items,
        callback = function()
            local order = {}
            for _, item in ipairs(items) do table.insert(order, item.id) end
            self:save("order", order)
            self:save("hidden", hidden)
        end,
    })
end

function StatHub:detailMenu()
    local menu = {}
    for _, id in ipairs(DETAILS) do
        table.insert(menu, {
            text = self.words["detail_" .. id],
            checked_func = function() return not view_settings().brief[id] end,
            callback = function()
                local brief = view_settings().brief
                brief[id] = not brief[id] or nil
                self:save("brief", brief)
            end,
        })
    end
    return menu
end

function StatHub:layoutMenu()
    local menu = {}
    local function choice(text, key, value, separator)
        table.insert(menu, {
            text = text,
            separator = separator,
            checked_func = function() return view_settings()[key] == value end,
            callback = function() self:save(key, value) end,
        })
    end
    choice(self.words.one_column, "columns", 1)
    choice(self.words.two_columns, "columns", 2, true)
    choice(self.words.small, "size", "small")
    choice(self.words.medium, "size", "medium")
    choice(self.words.large, "size", "large", true)
    table.insert(menu, {
        text = self.words.landscape,
        separator = true,
        checked_func = function() return view_settings().landscape end,
        callback = function() self:save("landscape", not view_settings().landscape) end,
    })
    for _, minutes in ipairs({ 1, 2, 5 }) do
        choice(self.words.every:format(minutes), "minutes", minutes)
    end
    return menu
end

function StatHub:addToMainMenu(menu_items)
    menu_items.stathub = {
        text = "StatHub",
        sorting_hint = "tools",
        sub_item_table = {
            { text = self.words.show, callback = function() self:show() end },
            { text = self.words.sections, keep_menu_open = true, callback = function() self:editSections() end },
            { text = self.words.details, sub_item_table = self:detailMenu() },
            { text = self.words.layout, sub_item_table = self:layoutMenu() },
            { text = self.words.autostart, checked_func = function() return self:autostart() end,
                callback = function() G_reader_settings:saveSetting("stathub_autostart", not self:autostart()) end },
            { text = self.words.awake, checked_func = function() return self:keepsAwake() end,
                callback = function()
                    G_reader_settings:saveSetting("stathub_awake", not self:keepsAwake())
                    self:stayAwake()
                end },
            { text = self.words.address, keep_menu_open = true, callback = function() self:editAddress() end },
        },
    }
end

function StatHub:editAddress()
    local dialog
    dialog = InputDialog:new{
        title = self.words.address,
        input = self:address() or "",
        input_hint = "192.168.1.10:47745",
        buttons = { {
            { text = self.words.cancel, id = "close", callback = function() UIManager:close(dialog) end },
            { text = self.words.save, is_enter_default = true, callback = function()
                local address = dialog:getInputText():gsub("%s", ""):gsub("^http://", ""):gsub("/+$", "")
                if address ~= "" and not address:find(":", 1, true) then
                    address = address .. ":47745"
                end
                if address == "" then
                    G_reader_settings:delSetting("stathub_address")
                else
                    G_reader_settings:saveSetting("stathub_address", address)
                end
                UIManager:close(dialog)
            end },
        } },
    }
    UIManager:show(dialog)
    dialog:onShowKeyboard()
end

-- Returns the Overview, or nil and why it could not be read.
function StatHub:fetch()
    local http = require("socket.http")
    local socketutil = require("socketutil")
    local chunks, size = {}, 0
    socketutil:set_timeout(5, 10)
    local ok, sent, status = pcall(http.request, {
        url = "http://" .. self:address() .. "/api/eink",
        headers = { ["Authorization"] = "Bearer " .. self.config.key },
        redirect = false,
        sink = function(chunk)
            if chunk then
                size = size + #chunk
                if size > BODY_LIMIT then return nil, "too large" end
                table.insert(chunks, chunk)
            end
            return 1
        end,
    })
    socketutil:reset_timeout()
    if not ok or not sent then return nil, self.words.unreachable end
    if status == 401 then return nil, self.words.denied end
    if status == 404 then return nil, self.words.off end
    if status ~= 200 then return nil, self.words.unreachable end
    local decoded, data = pcall(json.decode, table.concat(chunks))
    if not decoded or type(data) ~= "table" or type(data.time) ~= "string" or type(data.date) ~= "string" then
        return nil, self.words.unreachable
    end
    return data
end

function StatHub:draw(refresh_type)
    local board = self.board
    board.data, board.note = self.data, self.note
    board:build()
    UIManager:setDirty(board, refresh_type)
end

function StatHub:refresh()
    UIManager:unschedule(self.tick)
    if not self.board then return end
    -- The PC only collects while somebody asks, and stops after 15 seconds. After
    -- a long pause the first answer is old: it wakes the PC, and the next is shown.
    local minutes = view_settings().minutes
    if minutes > 1 and self.waking and self:fetch() then
        self.waking = false
        UIManager:scheduleIn(10, self.tick)
        return
    end
    local data, problem = self:fetch()
    logger.info("StatHub: reading", problem or "ok")
    if data then
        self.data, self.note = data, nil
    elseif self.data then
        -- Keep the last readings, and say how old they are.
        self.note = self.words.since:format(self.data.time) .. " · " .. problem
    else
        self.note = problem
    end
    self.count = (self.count or 0) + 1
    self:draw(self.count % FULL_REFRESH_EVERY == 0 and "full" or "ui")
    -- The PC starts to collect when it is asked, so the second reading comes soon.
    self.waking = self.count > 1
    UIManager:scheduleIn(self.count == 1 and 10 or minutes * 60, self.tick)
end

-- The PocketBook system has its own timers beside KOReader's: one to sleep and
-- one to power off. The ban on sleep is repeated so that it ends by itself soon
-- after the page closes; the power-off timer is switched back on by hand.
local AWAKE_EVERY, AWAKE_FOR = 30, 90

function StatHub:keepsAwake()
    return G_reader_settings:readSetting("stathub_awake") ~= false
end

-- Calls a function of the PocketBook system library.
function StatHub:inkview(declaration, name, value)
    if not (Device.isPocketBook and Device:isPocketBook()) then return end
    local ok, problem = pcall(function()
        local ffi = require("ffi")
        -- Declaring it twice is an error that does not matter.
        pcall(ffi.cdef, declaration)
        ffi.load("inkview")[name](value)
    end)
    if not ok then logger.info("StatHub: cannot call " .. name, problem) end
end

function StatHub:banSleep(seconds)
    self:inkview("void BanSleep(int sec);", "BanSleep", seconds)
end

function StatHub:autoPowerOff(allowed)
    self:inkview("void SetAutoPowerOff(int en);", "SetAutoPowerOff", allowed and 1 or 0)
end

-- Lets the reader sleep and power off again.
function StatHub:letSleep()
    if self.awake then UIManager:unschedule(self.awake) end
    if self.holding then
        self.holding = false
        self:autoPowerOff(true)
    end
end

function StatHub:stayAwake()
    if not (self.board and self:keepsAwake()) then return self:letSleep() end
    if not self.awake then
        self.awake = function() self:stayAwake() end
    end
    UIManager:unschedule(self.awake)
    self.holding = true
    self:autoPowerOff(false)
    self:banSleep(AWAKE_FOR)
    UIManager:scheduleIn(AWAKE_EVERY, self.awake)
end

function StatHub:show()
    if not self:address() or not self.config.key then
        UIManager:show(InfoMessage:new{ text = self.words.setup })
        return
    end
    if self.board then return end
    -- The reader must stay awake while the page is up.
    local paused = PluginShare.pause_auto_suspend
    PluginShare.pause_auto_suspend = true
    UIManager:preventStandby()
    self.data, self.note, self.count, self.waking = nil, self.words.loading, 0, false
    local view = view_settings()
    local rotation
    if view.landscape and Screen:getWidth() < Screen:getHeight() then
        rotation = Screen:getRotationMode()
        Screen:setRotationMode(Screen.DEVICE_ROTATED_CLOCKWISE)
    end
    self.board = Board:new{
        words = self.words, language = self.language, note = self.note, view = view, icons = self.path .. "/icons",
        on_settings = function() self:editSections() end,
        -- Only when the owner taps the page away, not when KOReader closes it.
        on_dismiss = function() if self:isApp() then self:quit() end end,
        on_close = function()
            logger.info("StatHub: page closed")
            self.board = nil
            UIManager:unschedule(self.tick)
            self:letSleep()
            UIManager:allowStandby()
            PluginShare.pause_auto_suspend = paused
            if rotation then Screen:setRotationMode(rotation) end
        end,
    }
    -- The page goes up before Wi-Fi does: KOReader may not ask for Wi-Fi at all,
    -- or the question may be missed, and then nothing would ever show.
    UIManager:show(self.board, "full")
    logger.info("StatHub: page shown, connected:", NetworkMgr:isConnected())
    UIManager:scheduleIn(0.2, self.tick)
    self:stayAwake()
    if not NetworkMgr:isConnected() then
        NetworkMgr:runWhenConnected(function()
            if not self.board then return end
            UIManager:unschedule(self.tick)
            UIManager:scheduleIn(1, self.tick)
        end)
    end
end

function StatHub:onSuspend()
    UIManager:unschedule(self.tick)
    -- Locked with the power button: let it sleep.
    self:letSleep()
end

function StatHub:onResume()
    -- KOReader was already running when the StatHub app was chosen.
    if self:openAsked() and not self.board then self:show() end
    if self.board then
        -- Wi-Fi needs a moment after waking.
        UIManager:unschedule(self.tick)
        UIManager:scheduleIn(5, self.tick)
        self:stayAwake()
    end
end

function StatHub:onCloseWidget()
    if self.opening then UIManager:unschedule(self.opening) end
    if self.board then UIManager:close(self.board) end
end

return StatHub
