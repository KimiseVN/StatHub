package main

import (
	"strings"

	"syncvoice/internal/localnet"
)

// listenOutside follows Tailscale: the receiver also listens on its address
// while it is on.
func (d *desktop) listenOutside() {
	if d.server == nil {
		return
	}
	before := d.server.Outside()
	ip, _ := localnet.Tailscale()
	if err := d.server.ListenOutside(ip); err != nil {
		d.logger().Warn("not listening on Tailscale", "error", err)
		return
	}
	if after := d.server.Outside(); after != before {
		d.logger().Info("Tailscale listener changed", "on", after != "")
	}
}

// outsidePairing moves a pairing link to the Tailscale address when the owner
// chose a code that also works away from home.
func (d *desktop) outsidePairing(address string) string {
	outside := d.server.Outside()
	at := strings.Index(address, "/#")
	if !d.pairOutside || outside == "" || at < 0 {
		return address
	}
	return outside + address[at:]
}

// setPairOutside replaces a visible code, like the choice of access.
func (d *desktop) setPairOutside(outside bool) {
	if d.pairOutside == outside {
		return
	}
	d.pairOutside = outside
	d.reloadNetworks()
}
