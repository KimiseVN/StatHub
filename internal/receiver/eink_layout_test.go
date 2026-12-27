package receiver

import (
	"slices"
	"testing"
)

func checkEReaderLayout(t *testing.T, l EReaderLayout) {
	t.Helper()
	if len(l.Widgets) != len(eReaderDefaults()) {
		t.Fatalf("%d widgets", len(l.Widgets))
	}
	for i, w := range l.Widgets {
		if !w.inside() || slices.ContainsFunc(l.Widgets[:i], w.covers) {
			t.Fatalf("bad place: %+v", w)
		}
	}
}

func TestEReaderLayoutNormalized(t *testing.T) {
	first := EReaderLayout{}.Normalized()
	checkEReaderLayout(t, first)
	if !slices.Equal(first.Widgets, eReaderDefaults()) || first.Size != "medium" || first.AIStyle != "bar" {
		t.Fatalf("first layout = %+v", first)
	}
	got := EReaderLayout{Widgets: []EReaderWidget{
		{ID: "servers", X: 0, Y: 0, W: 6, H: 4, Size: "large"},
		{ID: "gone", X: 0, Y: 0, W: 2, H: 2},
		{ID: "servers", X: 0, Y: 6, W: 2, H: 2},
		{ID: "ai", X: 1, Y: 1, W: 3, H: 3, Size: "huge"}, // overlaps
		{ID: "weather", X: 5, Y: 0, W: 3, H: 3},          // leaves the grid
	}, Size: "large", AIStyle: "ring", HideAI: []string{"codex", "x", "codex"}, HideComputer: []string{"fan"}}.Normalized()
	checkEReaderLayout(t, got)
	if got.Widgets[0].Size != "large" || got.Widgets[1].ID != "ai" || got.Widgets[1].Y < 4 && got.Widgets[1].Page == 0 || got.Widgets[1].Size != "" {
		t.Fatalf("widgets = %+v", got.Widgets[:2])
	}
	if got.Size != "large" || got.AIStyle != "ring" || !slices.Equal(got.HideAI, []string{"codex"}) || !slices.Equal(got.HideComputer, []string{"fan"}) {
		t.Fatalf("layout = %+v", got)
	}
	var crowded []EReaderWidget
	for _, w := range eReaderDefaults() {
		crowded = append(crowded, EReaderWidget{ID: w.ID, W: 6, H: 12})
	}
	full := EReaderLayout{Widgets: crowded}.Normalized()
	checkEReaderLayout(t, full)
	if !full.Widgets[len(full.Widgets)-1].Hidden {
		t.Fatal("a card without room stays shown")
	}
}
