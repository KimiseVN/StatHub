package receiver

import (
	"context"
	"errors"
	"net"
	"net/http"
	"net/netip"
	"strconv"
	"strings"

	"syncvoice/internal/localnet"
)

// The outside listener serves the same phones on this PC's Tailscale address, so
// that they can reach it away from home. Tailscale encrypts what goes there and
// decides which devices reach it; a phone still has to pair as it does at home.

type outsideKey struct{}

type outsideListener struct {
	ip      netip.Addr
	address string
	http    *http.Server
}

// ListenOutside opens the listener on the Tailscale address, moves it when the
// address changes and closes it for the zero address. It does nothing over
// HTTPS, whose certificate names one address only.
func (s *Server) ListenOutside(ip netip.Addr) error {
	s.mu.Lock()
	defer s.mu.Unlock()
	if s.closed || s.http == nil || strings.HasPrefix(s.origin, "https://") {
		return nil
	}
	if s.outside != nil && s.outside.ip == ip {
		return nil
	}
	if s.outside != nil {
		s.outside.http.Close()
		s.outside = nil
	}
	if !ip.IsValid() {
		return nil
	}
	if !localnet.Tailnet.Contains(ip) {
		return errors.New("the outside address is not a Tailscale address")
	}
	_, port, err := net.SplitHostPort(s.address)
	if err != nil {
		return err
	}
	number, err := strconv.ParseUint(port, 10, 16)
	if err != nil {
		return err
	}
	listener, err := net.Listen("tcp4", netip.AddrPortFrom(ip, uint16(number)).String())
	if err != nil {
		return err
	}
	address := listener.Addr().String()
	server := &http.Server{
		Handler:           s.outsideHandler(address),
		ReadHeaderTimeout: s.http.ReadHeaderTimeout,
		ReadTimeout:       s.http.ReadTimeout,
		WriteTimeout:      s.http.WriteTimeout,
		IdleTimeout:       s.http.IdleTimeout,
		MaxHeaderBytes:    s.http.MaxHeaderBytes,
	}
	s.outside = &outsideListener{ip: ip, address: address, http: server}
	go server.Serve(listener)
	return nil
}

// Outside is the address for the QR code that works away from home, or "".
func (s *Server) Outside() string {
	s.mu.Lock()
	defer s.mu.Unlock()
	if s.outside == nil {
		return ""
	}
	return "http://" + s.outside.address
}

// outsideHandler lets in only devices of the Tailscale network.
func (s *Server) outsideHandler(address string) http.Handler {
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		if !fromTailnet(r) {
			http.Error(w, "Not from Tailscale", http.StatusForbidden)
			return
		}
		s.ServeHTTP(w, r.WithContext(context.WithValue(r.Context(), outsideKey{}, address)))
	})
}

func fromTailnet(r *http.Request) bool {
	peer, err := netip.ParseAddrPort(r.RemoteAddr)
	return err == nil && localnet.Tailnet.Contains(peer.Addr().Unmap())
}

// outsideAddress returns the address a request came to, if it was from outside.
func outsideAddress(r *http.Request) (string, bool) {
	address, ok := r.Context().Value(outsideKey{}).(string)
	return address, ok
}
