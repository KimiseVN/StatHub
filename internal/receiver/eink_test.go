package receiver

import (
	"encoding/json"
	"net/http"
	"strings"
	"testing"
	"time"

	"syncvoice/internal/overview"
)

func TestEinkNeedsKey(t *testing.T) {
	server := newServer(testAddress, "DESK", nil, nil)
	token := strings.Repeat("s", 32) // as long as a session token
	get := func(key string) int { return request(server, http.MethodGet, "/api/eink", key, "").Code }
	if status := get(token); status != http.StatusNotFound {
		t.Fatal("without a key the page should not exist:", status)
	}
	key := strings.Repeat("k", 43)
	server.options.EReaderKey = func() string { return key }
	server.options.Dashboard = func() overview.PhoneDashboard {
		return overview.PhoneDashboard{Host: overview.PhoneHost{Name: "DESK"}}
	}
	for _, wrong := range []string{"", "nope", token, key + "x"} {
		if status := get(wrong); status != http.StatusUnauthorized {
			t.Errorf("%q: %d", wrong, status)
		}
	}
	res := request(server, http.MethodGet, "/api/eink", key, "")
	assertStatus(t, res, http.StatusOK)
	if got := decodeJSON[einkView](t, res); got.Name != "DESK" || got.Time == "" {
		t.Fatalf("%+v", got)
	}
	// The key only reads this page. It is not a phone session.
	assertStatus(t, request(server, http.MethodGet, "/api/dashboard", key, ""), http.StatusUnauthorized)
}

func TestEinkView(t *testing.T) {
	number := func(v float64) *float64 { return &v }
	offset := 7 * 60
	now := time.Date(2026, 12, 27, 3, 0, 0, 0, time.UTC) // 10:00 at the PC
	later := now.Add(time.Hour)
	snapshot := overview.PhoneDashboard{
		Display: overview.PhoneDisplay{OffsetMinutes: &offset, Fahrenheit: true},
		Host: overview.PhoneHost{Updated: now, CPU: number(12.6), Memory: &overview.PhoneSpace{Used: 1, Total: 4},
			Disk: &overview.PhoneSpace{}},
		Weather: &overview.PhoneWeather{Temperature: number(20)},
		AI: overview.PhoneAI{
			Claude: overview.PhoneUsage{
				FiveHours: &overview.PhoneLimit{Used: number(30), Reset: later.Unix()},
				Week:      &overview.PhoneLimit{Used: number(130), Reset: now.AddDate(0, 0, 3).Unix()},
			},
			Codex: overview.PhoneUsage{FiveHours: &overview.PhoneLimit{Used: number(5), Reset: now.Unix() - 1}},
		},
		VPSList: []overview.PhoneVPS{{Label: "web", Offline: true}},
	}
	agenda := overview.PhoneAgenda{
		Events: []overview.PhoneEvent{
			{Title: "later", Start: now.Add(2 * time.Hour), End: now.Add(3 * time.Hour)},
			{Title: "over", Start: now.Add(-2 * time.Hour), End: now.Add(-time.Hour)},
			{Title: "running", Start: now.Add(-time.Hour), End: later},
			{Title: "tomorrow", Start: now.Add(20 * time.Hour), End: now.Add(21 * time.Hour)},
			{Title: "holiday", Day: "2026-12-26", Days: 2},
			{Title: "ended", Day: "2026-12-26", Days: 1},
		},
		Reminders: []overview.PhoneReminder{
			{Title: "today", Date: "2026-12-27", Time: "09:00"},
			{Title: "done", Date: "2026-12-27", Done: true},
			{Title: "late", Date: "2026-12-20"},
			{Title: "future", Date: "2026-12-28"},
		},
		Countdowns: []overview.Countdown{{Title: "past", Date: "2026-12-01"}, {Title: "new year", Date: "2027-01-01"}},
	}
	view := newEinkView(snapshot, agenda, now)
	if view.Time != "10:00" || view.Date != "27/12/2026" || view.Weekday != 0 {
		t.Error(view.Time, view.Date, view.Weekday)
	}
	if *view.Weather.Temperature != 68 || view.Unit != "F" || *view.Host.CPU != 13 || *view.Host.Memory != 25 || view.Host.Disk != nil {
		t.Errorf("%+v %+v", view.Weather, view.Host)
	}
	if len(view.AI) != 1 || *view.AI[0].FiveHours != 70 || view.AI[0].FiveHoursReset != "11:00" ||
		*view.AI[0].Week != 0 || view.AI[0].WeekReset != "30/12" {
		t.Errorf("%+v", view.AI)
	}
	titles := func(items []einkItem) string {
		var out []string
		for _, item := range items {
			out = append(out, item.When+" "+item.Title)
		}
		return strings.Join(out, ",")
	}
	if got := titles(view.Events); got != " holiday,09:00 running,12:00 later" {
		t.Error(got)
	}
	if got := titles(view.Reminders); got != "09:00 today,20/12 late" {
		t.Error(got)
	}
	if len(view.Countdowns) != 1 || view.Countdowns[0].Days != 5 || len(view.Servers) != 1 || !view.Servers[0].Offline {
		t.Errorf("%+v %+v", view.Countdowns, view.Servers)
	}
	if newEinkView(snapshot, agenda, now.Add(time.Hour)).Host != nil {
		t.Error("old readings were shown")
	}
}

func TestLunarDate(t *testing.T) {
	// The same days that the calendar page is tested with.
	for _, c := range []struct {
		year, month, day, wantDay, wantMonth int
		leap                                 bool
	}{
		{2025, 1, 29, 1, 1, false},
		{2026, 2, 17, 1, 1, false},
		{2027, 2, 6, 1, 1, false},
		{2025, 7, 25, 1, 6, true},
		{2026, 9, 25, 15, 8, false},
	} {
		day, month, leap := lunarDate(c.year, c.month, c.day)
		if day != c.wantDay || month != c.wantMonth || leap != c.leap {
			t.Errorf("%d-%d-%d: %d/%d %v", c.year, c.month, c.day, day, month, leap)
		}
	}
}

func TestEinkDetails(t *testing.T) {
	number := func(v float64) *float64 { return &v }
	tokens := int64(1_250_000)
	now := time.Date(2026, 12, 27, 3, 0, 0, 0, time.UTC)
	offset := 7 * 60
	snapshot := overview.PhoneDashboard{
		Display: overview.PhoneDisplay{OffsetMinutes: &offset},
		Host:    overview.PhoneHost{Updated: now, Down: number(1500), UptimeSeconds: number(7300), Memory: &overview.PhoneSpace{Used: 1 << 30, Total: 4 << 30}},
		Weather: &overview.PhoneWeather{Humidity: number(70.4), Days: []overview.PhoneWeatherDay{{Day: "2026-12-26"}, {Day: "2026-12-28", High: number(21)}}},
		AI:      overview.PhoneAI{Codex: overview.PhoneUsage{Today: &tokens}},
		ExtraAI: []overview.PhoneExtraAI{{Name: "Router", Usage: overview.AdditionalAIUsage{SpentTodayUSD: number(1.5)}}},
		VPSList: []overview.PhoneVPS{{Label: "web", VPSStats: overview.VPSStats{Load: [3]*float64{number(0.5), nil, nil},
			Services: &overview.VPSServices{Nginx: number(1), Redis: number(0), SSLExpiry: number(float64(now.Unix() + 10*86400))}}}},
	}
	agenda := overview.PhoneAgenda{
		Events:    []overview.PhoneEvent{{Title: "meet", Start: now.Add(24 * time.Hour)}, {Title: "far", Start: now.AddDate(0, 0, 30)}},
		Reminders: []overview.PhoneReminder{{Title: "pay", Date: "2026-12-28", Time: "08:00"}},
	}
	view := newEinkView(snapshot, agenda, now)
	if view.Lunar == "" || *view.Weather.Humidity != 70 || len(view.Weather.Forecast) != 1 || view.Weather.Forecast[0].Date != "28/12" {
		t.Errorf("%q %+v", view.Lunar, view.Weather)
	}
	if view.Host.Down != "1.5 kB/s" || *view.Host.UptimeHours != 2 || view.Host.MemorySize != "1.0/4.0 GB" {
		t.Errorf("%+v", view.Host)
	}
	if len(view.AI) != 1 || view.AI[0].Today != "1.2M" || view.ExtraAI[0].SpentToday != "$1.50" {
		t.Errorf("%+v %+v", view.AI, view.ExtraAI)
	}
	server := view.Servers[0]
	if server.Load != "0.50" || strings.Join(server.Running, ",") != "nginx" || strings.Join(server.Stopped, ",") != "redis" || *server.SSLDays != 10 {
		t.Errorf("%+v", server)
	}
	if len(view.Later) != 2 || view.Later[0].Title != "pay" || view.Later[0].When != "28/12 08:00" || view.Later[1].Title != "meet" {
		t.Errorf("%+v", view.Later)
	}
}

func TestEinkPrivate(t *testing.T) {
	now := time.Date(2026, 12, 27, 3, 0, 0, 0, time.UTC)
	snapshot := overview.PhoneDashboard{
		Display:  overview.PhoneDisplay{Private: true},
		Location: &overview.DashboardLocation{Name: "secret-town"},
		Weather:  &overview.PhoneWeather{},
		Host:     overview.PhoneHost{Name: "secret-pc", Updated: now},
		AI:       overview.PhoneAI{Claude: overview.PhoneUsage{Plan: "secret-plan", Today: new(int64)}},
		ExtraAI:  []overview.PhoneExtraAI{{Name: "gateway", Usage: overview.AdditionalAIUsage{Plan: "secret-tier"}}},
		VPSList:  []overview.PhoneVPS{{VPSStats: overview.VPSStats{Name: "secret-vps"}}},
	}
	agenda := overview.PhoneAgenda{
		Events:     []overview.PhoneEvent{{Title: "secret-meet", Place: "secret-room", Start: now.Add(time.Hour), End: now.Add(2 * time.Hour)}},
		Reminders:  []overview.PhoneReminder{{Title: "secret-task", Date: "2026-12-28"}},
		Countdowns: []overview.Countdown{{Title: "secret-day", Date: "2027-01-01"}},
	}
	// The same redaction that the PC applies before a phone or a reader sees them.
	out, err := json.Marshal(newEinkView(snapshot.WithoutPersonalInfo(), agenda.WithoutTitles(), now))
	if err != nil || strings.Contains(string(out), "secret") {
		t.Fatal(err, string(out))
	}
}
