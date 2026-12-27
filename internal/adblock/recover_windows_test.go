package adblock

import (
	"context"
	"os"
	"testing"
)

func TestRecoverStaleDNS(t *testing.T) {
	saved := []adapterDNS{{Adapter: "a", Family: "IPv4", Effective: []string{"192.0.2.1"}}}
	now := func(server string) []adapterDNS {
		return []adapterDNS{{Adapter: "a", Family: "IPv4", Effective: []string{server}}}
	}
	if stuck, all := stuckDNS(saved, now("127.0.0.1")); len(stuck) != 1 || !all || stuck[0].Effective[0] != "192.0.2.1" {
		t.Fatalf("stuck adapter: %+v %v", stuck, all)
	}
	for _, c := range []struct {
		name    string
		current []adapterDNS
		kept    bool
	}{{"already restored", now("192.0.2.1"), false}, {"adapter away", nil, true}} {
		t.Setenv("APPDATA", t.TempDir())
		f := OpenWindowsFilter()
		if err := f.rememberDNS(saved); err != nil {
			t.Fatal(err)
		}
		f.recoverStale(context.Background(), 0,
			func(context.Context) ([]adapterDNS, error) { return c.current, nil },
			func(uintptr, []adapterDNS) error { t.Fatal(c.name + ": asked to change DNS"); return nil })
		if _, err := os.Stat(f.appliedPath); (err == nil) != c.kept {
			t.Fatalf("%s: record kept = %v", c.name, err == nil)
		}
		f.Close()
	}
}
