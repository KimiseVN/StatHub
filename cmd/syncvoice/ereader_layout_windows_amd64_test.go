package main

import (
	"os"
	"path/filepath"
	"testing"
	"time"
)

func TestEReaderLayout(t *testing.T) {
	d := &desktop{}
	if err := d.saveEReaderLayout(`{"size":"large"}`); err != nil || d.ereaderLayout().Size != "medium" {
		t.Fatal("a layout without a place to keep it")
	}
	d.ereaderKeyFile = filepath.Join(t.TempDir(), "ereader.key")
	if err := d.saveEReaderLayout(`{"size":"large","aiStyle":"ring","widgets":[{"id":"ai","x":0,"y":0,"w":6,"h":12}]}`); err != nil {
		t.Fatal(err)
	}
	if got := d.ereaderLayout(); got.Size != "large" || got.AIStyle != "ring" || got.Widgets[0].ID != "ai" || got.Widgets[0].W != 6 {
		t.Fatalf("layout = %+v", got)
	}
	for _, bad := range []string{"", "nonsense", `{"size":"` + string(make([]byte, ereaderLayoutLimit)) + `"}`} {
		if d.saveEReaderLayout(bad) == nil {
			t.Fatal("accepted", len(bad))
		}
	}
	if d.ereaderLayout().Size != "large" {
		t.Fatal("a bad value replaced the layout")
	}
	if err := d.saveEReaderLayout("{}"); err != nil || d.ereaderLayout().Size != "medium" {
		t.Fatal("not reset", err)
	}
	os.WriteFile(d.ereaderLayoutPath(), []byte("{broken"), 0o600)
	if d.ereaderLayout().Size != "medium" {
		t.Fatal("a broken file was not ignored")
	}
}

func TestEReaderStatus(t *testing.T) {
	d := &desktop{}
	if got := d.ereaderStatus(time.Now()); got != (studioReader{}) {
		t.Fatalf("never asked: %+v", got)
	}
	d.sawEReader("192.0.2.7")
	if got := d.ereaderStatus(time.Now()); !got.Online || got.Address != "192.0.2.7" || got.At == 0 {
		t.Fatalf("just asked: %+v", got)
	}
	if d.ereaderStatus(time.Now().Add(ereaderAway)).Online {
		t.Fatal("still online long after")
	}
}
