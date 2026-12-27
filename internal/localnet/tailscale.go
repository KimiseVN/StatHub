package localnet

import (
	"net"
	"net/netip"
	"strings"
)

// Tailnet holds the addresses Tailscale gives to the devices of one account.
var Tailnet = netip.MustParsePrefix("100.64.0.0/10")

// Tailscale returns this computer's Tailscale address, when Tailscale is on.
// Some internet providers use the same range, so the adapter's name counts too.
func Tailscale() (netip.Addr, bool) {
	interfaces, err := net.Interfaces()
	if err != nil {
		return netip.Addr{}, false
	}
	for _, nic := range interfaces {
		if nic.Flags&net.FlagUp == 0 {
			continue
		}
		addresses, err := nic.Addrs()
		if err != nil {
			continue
		}
		if ip, ok := tailscaleAddress(nic.Name, addresses); ok {
			return ip, true
		}
	}
	return netip.Addr{}, false
}

func tailscaleAddress(name string, addresses []net.Addr) (netip.Addr, bool) {
	if !strings.HasPrefix(strings.ToLower(name), "tailscale") {
		return netip.Addr{}, false
	}
	for _, address := range addresses {
		prefix, err := netip.ParsePrefix(address.String())
		if err == nil && Tailnet.Contains(prefix.Addr()) {
			return prefix.Addr(), true
		}
	}
	return netip.Addr{}, false
}
