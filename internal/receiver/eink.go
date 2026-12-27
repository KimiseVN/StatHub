package receiver

import (
	"cmp"
	"fmt"
	"math"
	"net"
	"net/http"
	"slices"
	"strings"
	"time"

	"syncvoice/internal/overview"
)

// The e-reader turns pages, so these only bound the size of the answer.
const (
	einkEvents     = 12
	einkReminders  = 12
	einkLater      = 12
	einkLaterDays  = 7
	einkCountdowns = 8
	einkServers    = 8
	einkForecast   = 5
)

// einkView is what an e-reader draws. The PC formats dates and times, because
// the clock of a reader is often wrong.
type einkView struct {
	Layout     *EReaderLayout  `json:"layout,omitempty"`
	Time       string          `json:"time"`
	Date       string          `json:"date"`
	Weekday    int             `json:"weekday"` // 0 is Sunday
	Lunar      string          `json:"lunar,omitempty"`
	LunarLeap  bool            `json:"lunarLeap,omitempty"`
	Name       string          `json:"name,omitempty"`
	Unit       string          `json:"unit"` // of every temperature: C or F
	Weather    *einkWeather    `json:"weather,omitempty"`
	Host       *einkHost       `json:"host,omitempty"`
	AI         []einkAI        `json:"ai,omitempty"`
	Servers    []einkServer    `json:"servers,omitempty"`
	Events     []einkItem      `json:"events,omitempty"`
	Reminders  []einkItem      `json:"reminders,omitempty"`
	Countdowns []einkCountdown `json:"countdowns,omitempty"`
	ExtraAI    []einkExtraAI   `json:"extraAI,omitempty"`
	Later      []einkItem      `json:"later,omitempty"` // the coming days
}

type einkWeather struct {
	Place       string    `json:"place,omitempty"`
	Temperature *int      `json:"temperature,omitempty"`
	High        *int      `json:"high,omitempty"`
	Low         *int      `json:"low,omitempty"`
	Code        *int      `json:"code,omitempty"`
	Humidity    *int      `json:"humidity,omitempty"`
	Wind        *int      `json:"wind,omitempty"` // km/h
	UV          *int      `json:"uv,omitempty"`
	Forecast    []einkDay `json:"forecast,omitempty"`
}

type einkDay struct {
	Date    string `json:"date"`
	Weekday int    `json:"weekday"`
	High    *int   `json:"high,omitempty"`
	Low     *int   `json:"low,omitempty"`
	Code    *int   `json:"code,omitempty"`
}

// Percentages are of the part in use.
type einkHost struct {
	CPU         *int `json:"cpu,omitempty"`
	Memory      *int `json:"memory,omitempty"`
	Disk        *int `json:"disk,omitempty"`
	GPU         *int `json:"gpu,omitempty"`
	Temperature *int `json:"temperature,omitempty"` // degrees in the weather unit
	// Temperature is of the CPU when that can be read, else of the GPU.
	TemperatureSource string `json:"temperatureSource,omitempty"`
	GPUTemperature    *int   `json:"gpuTemperature,omitempty"`

	OS          string `json:"os,omitempty"`
	UptimeHours *int   `json:"uptimeHours,omitempty"`
	CPUClock    string `json:"cpuClock,omitempty"`
	MemorySize  string `json:"memorySize,omitempty"`
	DiskSize    string `json:"diskSize,omitempty"`
	GPUMemory   string `json:"gpuMemory,omitempty"`
	Down        string `json:"down,omitempty"`
	Up          string `json:"up,omitempty"`
	Fan         *int   `json:"fan,omitempty"` // RPM
}

// FiveHours and Week are the percentages that are left.
type einkAI struct {
	Name           string `json:"name"`
	Stale          bool   `json:"stale,omitempty"`
	FiveHours      *int   `json:"fiveHours,omitempty"`
	FiveHoursReset string `json:"fiveHoursReset,omitempty"`
	Week           *int   `json:"week,omitempty"`
	WeekReset      string `json:"weekReset,omitempty"`
	Plan           string `json:"plan,omitempty"`
	Session        string `json:"session,omitempty"` // tokens
	Today          string `json:"today,omitempty"`
	WeekTokens     string `json:"weekTokens,omitempty"`
	Requests       string `json:"requests,omitempty"`
}

// An extra AI source that was added on the PC.
type einkExtraAI struct {
	Name       string `json:"name"`
	Stale      bool   `json:"stale,omitempty"`
	Plan       string `json:"plan,omitempty"`
	FiveHours  *int   `json:"fiveHours,omitempty"`
	Week       *int   `json:"week,omitempty"`
	Today      string `json:"today,omitempty"` // tokens
	SpentToday string `json:"spentToday,omitempty"`
	SpentWeek  string `json:"spentWeek,omitempty"`
	Balance    string `json:"balance,omitempty"`
}

type einkServer struct {
	Name    string `json:"name"`
	Offline bool   `json:"offline,omitempty"`
	CPU     *int   `json:"cpu,omitempty"`
	Memory  *int   `json:"memory,omitempty"`
	Disk    *int   `json:"disk,omitempty"`

	OS         string   `json:"os,omitempty"`
	UptimeDays *int     `json:"uptimeDays,omitempty"`
	Load       string   `json:"load,omitempty"`
	Ping       *int     `json:"ping,omitempty"` // milliseconds
	MemorySize string   `json:"memorySize,omitempty"`
	DiskSize   string   `json:"diskSize,omitempty"`
	Down       string   `json:"down,omitempty"`
	Up         string   `json:"up,omitempty"`
	Running    []string `json:"running,omitempty"`
	Stopped    []string `json:"stopped,omitempty"`
	SSLDays    *int     `json:"sslDays,omitempty"`
}

// An empty Title means that personal details are hidden.
type einkItem struct {
	When  string `json:"when,omitempty"`
	Title string `json:"title"`
	Place string `json:"place,omitempty"`
}

type einkCountdown struct {
	Title string `json:"title"`
	Days  int    `json:"days"`
}

// eink serves the Overview to an e-reader that holds the key from this PC. It
// only reads, so it needs no session.
func (s *Server) eink(w http.ResponseWriter, r *http.Request) {
	s.mu.Lock()
	closed, options := s.closed, s.options
	s.mu.Unlock()
	var key string
	if options.EReaderKey != nil {
		key = options.EReaderKey()
	}
	switch {
	case closed || key == "" || options.Dashboard == nil:
		writeJSON(w, http.StatusNotFound, errorInfo{"ereader_unavailable"})
	case !sameSecret(key, bearerToken(r)):
		writeJSON(w, http.StatusUnauthorized, errorInfo{"invalid_key"})
	default:
		if options.EReaderSeen != nil {
			address, _, err := net.SplitHostPort(r.RemoteAddr)
			if err != nil {
				address = r.RemoteAddr
			}
			options.EReaderSeen(address)
		}
		var agenda overview.PhoneAgenda
		if options.Calendar.Read != nil {
			agenda = options.Calendar.Read()
		}
		view := newEinkView(options.Dashboard(), agenda, time.Now())
		if options.EReaderLayout != nil {
			layout := options.EReaderLayout().Normalized()
			view.Layout = &layout
		}
		writeJSON(w, http.StatusOK, view)
	}
}

func einkZone(snapshot overview.PhoneDashboard) *time.Location {
	if minutes := snapshot.Display.OffsetMinutes; minutes != nil {
		return time.FixedZone("", *minutes*60)
	}
	name := snapshot.Display.Timezone
	if name == "" && snapshot.Location != nil {
		name = snapshot.Location.Timezone
	}
	if name != "" {
		if zone, err := time.LoadLocation(name); err == nil {
			return zone
		}
	}
	return time.Local
}

func newEinkView(snapshot overview.PhoneDashboard, agenda overview.PhoneAgenda, now time.Time) einkView {
	now = now.In(einkZone(snapshot))
	clock := "15:04"
	if snapshot.Display.Hour12 {
		clock = "3:04 PM"
	}
	view := einkView{Time: now.Format(clock), Date: now.Format("02/01/2006"), Weekday: int(now.Weekday()), Name: snapshot.Host.Name}

	view.Unit = "C"
	if snapshot.Display.Fahrenheit {
		view.Unit = "F"
	}
	degrees := func(celsius *float64) *int {
		if celsius != nil && snapshot.Display.Fahrenheit {
			value := *celsius*9/5 + 32
			return rounded(&value)
		}
		return rounded(celsius)
	}
	if snapshot.Display.Lunar != "off" {
		day, month, leap := lunarDate(now.Year(), int(now.Month()), now.Day())
		view.Lunar, view.LunarLeap = fmt.Sprintf("%d/%d", day, month), leap
	}

	if weather := snapshot.Weather; weather != nil {
		view.Weather = &einkWeather{Temperature: degrees(weather.Temperature),
			High: degrees(weather.High), Low: degrees(weather.Low), Code: weather.Code}
		view.Weather.Humidity, view.Weather.Wind, view.Weather.UV = rounded(weather.Humidity), rounded(weather.Wind), rounded(weather.UV)
		for _, forecast := range weather.Days {
			date, err := time.Parse(time.DateOnly, forecast.Day)
			if err != nil || forecast.Day < now.Format(time.DateOnly) || len(view.Weather.Forecast) == einkForecast {
				continue
			}
			view.Weather.Forecast = append(view.Weather.Forecast, einkDay{Date: date.Format("02/01"), Weekday: int(date.Weekday()),
				High: degrees(forecast.High), Low: degrees(forecast.Low), Code: forecast.Code})
		}
		if snapshot.Location != nil && !snapshot.Display.Private {
			view.Weather.Place = snapshot.Location.Name
		}
	}

	// Old readings would look current on a screen that only changes each minute.
	if host := snapshot.Host; !host.Updated.IsZero() && now.Sub(host.Updated) < 2*time.Minute {
		view.Host = &einkHost{CPU: rounded(host.CPU), Memory: share(host.Memory), Disk: share(host.Disk),
			GPU: rounded(host.GPU), Temperature: degrees(host.Temperature), OS: host.OS,
			MemorySize: size(host.Memory), DiskSize: size(host.Disk), GPUMemory: size(host.GPUMemory),
			Down: speed(host.Down), Up: speed(host.Up), Fan: rounded(host.FanRPM),
			TemperatureSource: host.TemperatureSource, GPUTemperature: degrees(host.GPUTemperature)}
		if host.UptimeSeconds != nil {
			hours := int(*host.UptimeSeconds / 3600)
			view.Host.UptimeHours = &hours
		}
		if host.CPUClockGHz != nil {
			view.Host.CPUClock = fmt.Sprintf("%.1f GHz", *host.CPUClockGHz)
		}
	}

	for _, ai := range []struct {
		name  string
		usage overview.PhoneUsage
	}{{"Claude", snapshot.AI.Claude}, {"Codex", snapshot.AI.Codex}, {"Antigravity", snapshot.AI.Antigravity}} {
		row := einkAI{Name: ai.name, Stale: ai.usage.Stale, Plan: ai.usage.Plan,
			Session: count(ai.usage.Session), Today: count(ai.usage.Today),
			WeekTokens: count(ai.usage.WeekTokens), Requests: count(ai.usage.Requests)}
		row.FiveHours, row.FiveHoursReset = left(ai.usage.FiveHours, now, clock)
		row.Week, row.WeekReset = left(ai.usage.Week, now, clock)
		if row.FiveHours != nil || row.Week != nil || row.Session != "" || row.Today != "" || row.WeekTokens != "" {
			view.AI = append(view.AI, row)
		}
	}

	for _, extra := range snapshot.ExtraAI {
		usage := extra.Usage
		view.ExtraAI = append(view.ExtraAI, einkExtraAI{Name: extra.Name, Stale: extra.Stale, Plan: usage.Plan,
			FiveHours: rounded(usage.FiveHours.Remaining), Week: rounded(usage.Week.Remaining), Today: count(usage.TodayTokens),
			SpentToday: money(usage.SpentTodayUSD), SpentWeek: money(usage.SpentWeekUSD), Balance: money(usage.RemainingUSD)})
	}

	for _, vps := range snapshot.VPSList {
		if len(view.Servers) == einkServers {
			break
		}
		row := einkServer{Name: vps.Label, Offline: vps.Offline}
		if row.Name == "" && !snapshot.Display.Private {
			row.Name = vps.Name
		}
		if !vps.Offline {
			row.CPU, row.Disk = rounded(vps.CPU), share(vps.Disk)
			if vps.MemoryTotal > 0 {
				memory := &overview.PhoneSpace{Used: vps.MemoryUsed, Total: vps.MemoryTotal}
				row.Memory, row.MemorySize = share(memory), size(memory)
			}
			row.OS, row.DiskSize, row.Ping = vps.OS, size(vps.Disk), rounded(vps.PingMS)
			row.Down, row.Up = speed(vps.Down), speed(vps.Up)
			if vps.UptimeSeconds != nil {
				days := int(*vps.UptimeSeconds / 86400)
				row.UptimeDays = &days
			}
			var load []string
			for _, value := range vps.Load {
				if value != nil {
					load = append(load, fmt.Sprintf("%.2f", *value))
				}
			}
			row.Load = strings.Join(load, " ")
			if services := vps.Services; services != nil {
				for _, service := range []struct {
					name   string
					status *float64
				}{{"nginx", services.Nginx}, {"docker", services.Docker}, {"postgres", services.Postgres},
					{"redis", services.Redis}, {"SSL", services.SSL}} {
					switch {
					case service.status == nil:
					case *service.status == 0:
						row.Stopped = append(row.Stopped, service.name)
					case *service.status == 1:
						row.Running = append(row.Running, service.name)
					}
				}
				if services.SSLExpiry != nil {
					days := int(math.Floor(time.Unix(int64(*services.SSLExpiry), 0).Sub(now).Hours() / 24))
					row.SSLDays = &days
				}
			}
		}
		view.Servers = append(view.Servers, row)
	}

	view.Events = einkAgendaEvents(agenda.Events, now, clock)
	today := now.Format(time.DateOnly)
	reminders := slices.Clone(agenda.Reminders)
	// Today's come first, then the overdue ones from the newest, so that old
	// ones never push today's off the page.
	slices.SortStableFunc(reminders, func(a, b overview.PhoneReminder) int {
		return cmp.Or(strings.Compare(b.Date, a.Date), strings.Compare(a.Time, b.Time))
	})
	for _, reminder := range reminders {
		if reminder.Done || reminder.Date > today || len(view.Reminders) == einkReminders {
			continue
		}
		when := reminder.Time
		if date, err := time.Parse(time.DateOnly, reminder.Date); err == nil && reminder.Date < today {
			when = date.Format("02/01")
		}
		view.Reminders = append(view.Reminders, einkItem{When: when, Title: reminder.Title})
	}
	view.Later = einkComing(agenda, now, clock)

	start, _ := time.Parse(time.DateOnly, today)
	for _, countdown := range agenda.Countdowns {
		date, err := time.Parse(time.DateOnly, countdown.Date)
		if err != nil || date.Before(start) {
			continue
		}
		view.Countdowns = append(view.Countdowns, einkCountdown{countdown.Title, int(date.Sub(start).Hours() / 24)})
	}
	slices.SortStableFunc(view.Countdowns, func(a, b einkCountdown) int { return a.Days - b.Days })
	view.Countdowns = view.Countdowns[:min(len(view.Countdowns), einkCountdowns)]
	return view
}

// einkAgendaEvents lists what is left of today: all-day events first, then the
// others by their start.
func einkAgendaEvents(events []overview.PhoneEvent, now time.Time, clock string) []einkItem {
	today := now.Format(time.DateOnly)
	midnight := time.Date(now.Year(), now.Month(), now.Day()+1, 0, 0, 0, 0, now.Location())
	var allDay, timed []overview.PhoneEvent
	for _, event := range events {
		if event.Day != "" {
			first, err := time.Parse(time.DateOnly, event.Day)
			if err == nil && event.Day <= today && today < first.AddDate(0, 0, max(event.Days, 1)).Format(time.DateOnly) {
				allDay = append(allDay, event)
			}
			continue
		}
		end := event.End
		if end.Before(event.Start) {
			end = event.Start
		}
		if event.Start.Before(midnight) && end.After(now) {
			timed = append(timed, event)
		}
	}
	slices.SortStableFunc(timed, func(a, b overview.PhoneEvent) int { return a.Start.Compare(b.Start) })
	var out []einkItem
	for _, event := range append(allDay, timed...) {
		if len(out) == einkEvents {
			break
		}
		item := einkItem{Title: event.Title, Place: event.Place}
		if event.Day == "" {
			item.When = event.Start.In(now.Location()).Format(clock)
		}
		out = append(out, item)
	}
	return out
}

// einkComing lists the events and reminders of the next days, in order of time.
func einkComing(agenda overview.PhoneAgenda, now time.Time, clock string) []einkItem {
	type coming struct {
		at   string // sorts by day and time
		item einkItem
	}
	first := now.AddDate(0, 0, 1).Format(time.DateOnly)
	last := now.AddDate(0, 0, einkLaterDays).Format(time.DateOnly)
	var found []coming
	add := func(at time.Time, timed bool, title string) {
		day := at.Format(time.DateOnly)
		if day < first || day > last {
			return
		}
		item := einkItem{When: at.Format("02/01"), Title: title}
		if timed {
			item.When += " " + at.Format(clock)
			day += at.Format(" 15:04")
		}
		found = append(found, coming{day, item})
	}
	for _, event := range agenda.Events {
		if event.Day != "" {
			if at, err := time.Parse(time.DateOnly, event.Day); err == nil {
				add(at, false, event.Title)
			}
			continue
		}
		add(event.Start.In(now.Location()), true, event.Title)
	}
	for _, reminder := range agenda.Reminders {
		if reminder.Done {
			continue
		}
		if at, err := time.Parse(time.DateOnly+" 15:04", reminder.Date+" "+reminder.Time); err == nil {
			add(at, true, reminder.Title)
		} else if at, err := time.Parse(time.DateOnly, reminder.Date); err == nil {
			add(at, false, reminder.Title)
		}
	}
	slices.SortStableFunc(found, func(a, b coming) int { return strings.Compare(a.at, b.at) })
	var out []einkItem
	for _, next := range found[:min(len(found), einkLater)] {
		out = append(out, next.item)
	}
	return out
}

// count writes a number of tokens or requests briefly.
func count(value *int64) string {
	switch {
	case value == nil:
		return ""
	case *value >= 1e9:
		return fmt.Sprintf("%.1fB", float64(*value)/1e9)
	case *value >= 1e6:
		return fmt.Sprintf("%.1fM", float64(*value)/1e6)
	case *value >= 1e4:
		return fmt.Sprintf("%.0fk", float64(*value)/1e3)
	}
	return fmt.Sprint(*value)
}

func money(value *float64) string {
	if value == nil {
		return ""
	}
	return fmt.Sprintf("$%.2f", *value)
}

func size(space *overview.PhoneSpace) string {
	if space == nil || space.Total == 0 {
		return ""
	}
	return fmt.Sprintf("%.1f/%.1f GB", float64(space.Used)/(1<<30), float64(space.Total)/(1<<30))
}

func speed(bytes *float64) string {
	switch {
	case bytes == nil || *bytes < 0 || math.IsNaN(*bytes) || math.IsInf(*bytes, 0):
		return ""
	case *bytes >= 1e6:
		return fmt.Sprintf("%.1f MB/s", *bytes/1e6)
	case *bytes >= 1e3:
		return fmt.Sprintf("%.1f kB/s", *bytes/1e3)
	}
	return fmt.Sprintf("%.0f B/s", *bytes)
}

func rounded(value *float64) *int {
	if value == nil || math.IsNaN(*value) || math.IsInf(*value, 0) {
		return nil
	}
	out := int(math.Round(*value))
	return &out
}

func share(space *overview.PhoneSpace) *int {
	if space == nil || space.Total == 0 {
		return nil
	}
	value := float64(space.Used) / float64(space.Total) * 100
	return rounded(&value)
}

// left turns a used quota into the part that remains, with the time of its
// reset. A limit whose reset has passed is out of date.
func left(limit *overview.PhoneLimit, now time.Time, clock string) (*int, string) {
	if limit == nil || limit.Used == nil {
		return nil, ""
	}
	value := max(0, min(100, 100-*limit.Used))
	if limit.Reset == 0 {
		return rounded(&value), ""
	}
	reset := time.Unix(limit.Reset, 0).In(now.Location())
	if !reset.After(now) {
		return nil, ""
	}
	format := "02/01"
	if reset.Format(time.DateOnly) == now.Format(time.DateOnly) {
		format = clock
	}
	return rounded(&value), reset.Format(format)
}
