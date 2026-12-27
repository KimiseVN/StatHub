package receiver

import (
	"net/http"
	"net/http/httptest"
	"net/netip"
	"testing"
)

func TestOutsideAcceptsOnlyTailscaleDevicesAtItsOwnAddress(t *testing.T) {
	server := newServer("192.168.1.10:47745", "PC", func(string) Delivery { return Sent }, nil)
	server.options.RemoteLAN = netip.MustParsePrefix("192.168.1.0/24")
	var inLAN bool
	server.mux.HandleFunc("GET /probe", func(w http.ResponseWriter, r *http.Request) { inLAN = server.remoteRequestInLAN(r) })
	handler := server.outsideHandler("100.100.0.1:47745")
	get := func(peer, host, origin string) int {
		r := httptest.NewRequest(http.MethodGet, "http://"+host+"/probe", nil)
		r.RemoteAddr = peer
		if origin != "" {
			r.Header.Set("Origin", origin)
		}
		w := httptest.NewRecorder()
		handler.ServeHTTP(w, r)
		return w.Code
	}
	if code := get("100.90.1.2:5000", "100.100.0.1:47745", "http://100.100.0.1:47745"); code != http.StatusOK || !inLAN {
		t.Fatal("a Tailscale device is refused", code, inLAN)
	}
	for _, refused := range [][3]string{
		{"192.168.1.20:5000", "100.100.0.1:47745", ""},
		{"203.0.113.9:5000", "100.100.0.1:47745", ""},
		{"100.90.1.2:5000", "192.168.1.10:47745", ""},
		{"100.90.1.2:5000", "evil.example:47745", ""},
		{"100.90.1.2:5000", "100.100.0.1:47745", "http://evil.example"},
	} {
		if code := get(refused[0], refused[1], refused[2]); code == http.StatusOK {
			t.Fatal("accepted", refused)
		}
	}
	// The local listener still takes only the local network.
	r := httptest.NewRequest(http.MethodGet, "http://192.168.1.10:47745/probe", nil)
	r.RemoteAddr = "100.90.1.2:5000"
	server.ServeHTTP(httptest.NewRecorder(), r)
	if inLAN {
		t.Fatal("a Tailscale address counts as local on the local listener")
	}
}

func TestListenOutsideRefusesOtherAddresses(t *testing.T) {
	server := newServer("127.0.0.1:47745", "PC", func(string) Delivery { return Sent }, nil)
	server.http = &http.Server{}
	if server.ListenOutside(netip.MustParseAddr("0.0.0.0")) == nil || server.ListenOutside(netip.MustParseAddr("192.168.1.10")) == nil {
		t.Fatal("listened outside Tailscale")
	}
	if server.Outside() != "" || server.ListenOutside(netip.Addr{}) != nil {
		t.Fatal("unexpected outside listener")
	}
}

// A receiver that is really serving must try to open the listener. Go gives a
// plain HTTP server a TLS setting once it serves, so that cannot tell HTTPS.
func TestListenOutsideTriesOnAServingReceiver(t *testing.T) {
	server, err := Listen(netip.MustParseAddr("127.0.0.1"), "PC", func(string) Delivery { return Sent }, nil, SendOptions{})
	if err != nil {
		t.Fatal(err)
	}
	defer server.Close()
	response, err := http.Get(server.Origin() + "/")
	if err != nil {
		t.Fatal(err)
	}
	response.Body.Close()
	// No adapter here has this address, so opening it must fail.
	if server.ListenOutside(netip.MustParseAddr("100.100.100.100")) == nil {
		t.Fatal("the listener was never opened")
	}
}
