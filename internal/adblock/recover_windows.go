package adblock

import (
	"context"
	"encoding/json"
	"net"
	"net/netip"
	"os"
	"slices"
	"time"
)

// While filtering is on, a file holds the DNS settings of before. If StatHub and
// its guard are both stopped without restoring them, the PC keeps asking an
// address where nothing answers. The next start finds the file and restores them.

func (f *WindowsFilter) rememberDNS(entries []adapterDNS) error {
	if f.appliedPath == "" {
		return nil
	}
	data, err := json.Marshal(entries)
	if err != nil {
		return err
	}
	return saveDNSSetting(f.appliedPath, string(data))
}

func (f *WindowsFilter) forgetDNS() {
	if f.appliedPath != "" {
		_ = os.Remove(f.appliedPath)
	}
}

func loopbackOf(family string) string {
	if family == "IPv6" {
		return "::1"
	}
	return "127.0.0.1"
}

// stuckDNS returns the saved entries whose adapter still points at this PC, and
// whether every saved adapter could be looked at.
func stuckDNS(saved, current []adapterDNS) (stuck []adapterDNS, seenAll bool) {
	seenAll = true
	for _, entry := range saved {
		i := slices.IndexFunc(current, func(now adapterDNS) bool {
			return now.Adapter == entry.Adapter && now.Family == entry.Family
		})
		switch {
		case i < 0:
			seenAll = false
		case len(current[i].Effective) == 1 && current[i].Effective[0] == loopbackOf(entry.Family):
			stuck = append(stuck, entry)
		}
	}
	return stuck, seenAll
}

// answered reports whether a program holds the DNS port of the address.
func answered(address string) bool {
	port, err := net.ListenPacket("udp", netip.AddrPortFrom(netip.MustParseAddr(address), 53).String())
	if err != nil {
		return true
	}
	_ = port.Close()
	return false
}

// recoverStale restores DNS that an earlier run left pointing at this PC. It
// leaves alone an address where another program answers.
func (f *WindowsFilter) recoverStale(ctx context.Context, owner uintptr,
	inspect func(context.Context) ([]adapterDNS, error), restore func(uintptr, []adapterDNS) error) {
	f.operation.Lock()
	defer f.operation.Unlock()
	f.mu.Lock()
	idle := !f.closed && f.guard == nil
	f.mu.Unlock()
	if !idle || f.appliedPath == "" {
		return
	}
	data, err := os.ReadFile(f.appliedPath)
	if err != nil {
		return
	}
	var saved []adapterDNS
	if json.Unmarshal(data, &saved) != nil {
		f.forgetDNS()
		return
	}
	ctx, cancel := context.WithTimeout(ctx, 14*time.Second)
	defer cancel()
	current, err := inspect(ctx)
	if err != nil {
		return
	}
	stuck, seenAll := stuckDNS(saved, current)
	if len(stuck) == 0 {
		// An adapter that is away may still be stuck when it comes back.
		if seenAll {
			f.forgetDNS()
		}
		return
	}
	if slices.ContainsFunc(stuck, func(entry adapterDNS) bool { return answered(loopbackOf(entry.Family)) }) {
		return
	}
	if err := restore(owner, stuck); err != nil {
		f.mu.Lock()
		f.problem = err
		f.mu.Unlock()
		return
	}
	f.forgetDNS()
}
