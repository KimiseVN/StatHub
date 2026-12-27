package receiver

import "slices"

// The page of an e-reader is a grid under the clock, which stays on top and
// holds the close button.
const (
	EReaderColumns = 6
	EReaderRows    = 12
	EReaderPages   = 3
)

// What each card can leave out.
var (
	eReaderAI       = []string{"claude", "codex", "antigravity"}
	eReaderStats    = []string{"short", "week", "session", "today", "tokens", "requests"}
	eReaderComputer = []string{"cpu", "ram", "disk", "gpu", "cputemp", "gputemp", "fan", "network", "uptime"}
	eReaderWeather  = []string{"details", "place"}
)

// EReaderWidget is a card and its place on the grid.
type EReaderWidget struct {
	ID     string `json:"id"`
	Page   int    `json:"page"`
	X      int    `json:"x"`
	Y      int    `json:"y"`
	W      int    `json:"w"`
	H      int    `json:"h"`
	Hidden bool   `json:"hidden"`
	Size   string `json:"size"` // of its text: "" for that of the page, small, medium or large
}

// EReaderLayout is how the owner arranged the e-reader on the PC.
type EReaderLayout struct {
	Widgets      []EReaderWidget `json:"widgets"`
	Size         string          `json:"size"`    // of the text: small, medium or large
	AIStyle      string          `json:"aiStyle"` // quotas as bar or ring
	HideAI       []string        `json:"hideAI"`
	HideStats    []string        `json:"hideStats"`
	HideComputer []string        `json:"hideComputer"`
	HideWeather  []string        `json:"hideWeather"`
}

// eReaderDefaults holds every card once, in its first place.
func eReaderDefaults() []EReaderWidget {
	return []EReaderWidget{
		{ID: "weather", X: 0, Y: 0, W: 3, H: 3},
		{ID: "ai", X: 0, Y: 3, W: 3, H: 9},
		{ID: "computer", X: 3, Y: 0, W: 3, H: 7},
		{ID: "events", X: 3, Y: 7, W: 3, H: 3},
		{ID: "reminders", X: 3, Y: 10, W: 3, H: 2},
		{ID: "forecast", Page: 1, X: 0, Y: 0, W: 3, H: 3},
		{ID: "countdowns", Page: 1, X: 0, Y: 3, W: 3, H: 3},
		{ID: "extraAI", Page: 1, X: 0, Y: 6, W: 3, H: 6},
		{ID: "later", Page: 1, X: 3, Y: 0, W: 3, H: 4},
		{ID: "servers", Page: 1, X: 3, Y: 4, W: 3, H: 8},
	}
}

func (w EReaderWidget) inside() bool {
	return w.Page >= 0 && w.Page < EReaderPages && w.W >= 2 && w.H >= 2 &&
		w.X >= 0 && w.Y >= 0 && w.X+w.W <= EReaderColumns && w.Y+w.H <= EReaderRows
}

func (w EReaderWidget) covers(o EReaderWidget) bool {
	return !w.Hidden && !o.Hidden && w.Page == o.Page &&
		w.X < o.X+o.W && o.X < w.X+w.W && w.Y < o.Y+o.H && o.Y < w.Y+w.H
}

func textSize(size, or string) string {
	if size == "small" || size == "medium" || size == "large" {
		return size
	}
	return or
}

func kept(values, known []string) []string {
	out := []string{}
	for _, id := range known {
		if slices.Contains(values, id) {
			out = append(out, id)
		}
	}
	return out
}

// Normalized keeps what is known and possible, and adds the rest: a saved
// layout may come from another version. The zero layout becomes the first one.
// Every card appears once, and two that are shown never overlap.
func (l EReaderLayout) Normalized() EReaderLayout {
	out := EReaderLayout{Widgets: []EReaderWidget{}, Size: textSize(l.Size, "medium"), AIStyle: "bar",
		HideAI: kept(l.HideAI, eReaderAI), HideStats: kept(l.HideStats, eReaderStats),
		HideComputer: kept(l.HideComputer, eReaderComputer), HideWeather: kept(l.HideWeather, eReaderWeather)}
	if l.AIStyle == "ring" {
		out.AIStyle = "ring"
	}
	defaults := eReaderDefaults()
	seen := map[string]bool{}
	add := func(w EReaderWidget) {
		at := slices.IndexFunc(defaults, func(d EReaderWidget) bool { return d.ID == w.ID })
		if at < 0 || seen[w.ID] {
			return
		}
		seen[w.ID] = true
		if !w.inside() {
			hidden, size := w.Hidden, w.Size
			w = defaults[at]
			w.Hidden, w.Size = hidden, size
		}
		w.Size = textSize(w.Size, "")
		if slices.ContainsFunc(out.Widgets, w.covers) {
			w = free(w, out.Widgets)
		}
		out.Widgets = append(out.Widgets, w)
	}
	for _, w := range l.Widgets {
		add(w)
	}
	for _, w := range defaults {
		add(w)
	}
	return out
}

// free moves a card to the first empty place that takes it, or hides it.
func free(w EReaderWidget, others []EReaderWidget) EReaderWidget {
	at := w
	for at.Page = 0; at.Page < EReaderPages; at.Page++ {
		for at.Y = 0; at.Y+at.H <= EReaderRows; at.Y++ {
			for at.X = 0; at.X+at.W <= EReaderColumns; at.X++ {
				if !slices.ContainsFunc(others, at.covers) {
					return at
				}
			}
		}
	}
	w.Hidden = true
	return w
}
