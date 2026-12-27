package localnet

import (
	"net"
	"testing"
)

func TestTailscaleAddressNeedsTheAdapterAndTheRange(t *testing.T) {
	address := func(cidr string) []net.Addr {
		ip, network, _ := net.ParseCIDR(cidr)
		return []net.Addr{&net.IPNet{IP: ip, Mask: network.Mask}}
	}
	if ip, ok := tailscaleAddress("Tailscale", address("100.101.102.103/32")); !ok || ip.String() != "100.101.102.103" {
		t.Fatal("Tailscale address not found", ip, ok)
	}
	for _, other := range [][2]string{{"Ethernet", "100.101.102.103/10"}, {"Tailscale", "169.254.10.1/16"}, {"Tailscale", "192.168.1.5/24"}} {
		if _, ok := tailscaleAddress(other[0], address(other[1])); ok {
			t.Fatal("taken as Tailscale:", other)
		}
	}
}
