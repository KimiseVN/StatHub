package main

import (
	"errors"
	"io"
	"os"
	"path/filepath"
	"strings"
	"sync"
	"time"
)

// The e-reader has no session. It holds a key that scripts/install-koreader.ps1
// writes to this PC and to the reader. Without the file the feature is off.

const ereaderKeyMin, ereaderKeyMax = 32, 128

func ereaderKeyPath() string {
	if dir, err := os.UserConfigDir(); err == nil {
		return filepath.Join(dir, "StatHub", "ereader.key")
	}
	return ""
}

// ereaderKey reads the file on each call, so that a new or removed key counts
// without a restart. It runs on request goroutines.
func (d *desktop) ereaderKey() string {
	if d.ereaderKeyFile == "" {
		return ""
	}
	file, err := os.Open(d.ereaderKeyFile)
	if err != nil {
		return ""
	}
	defer file.Close()
	body, err := io.ReadAll(io.LimitReader(file, ereaderKeyMax+3))
	key := strings.TrimSpace(string(body))
	if err != nil || len(key) < ereaderKeyMin || len(key) > ereaderKeyMax {
		return ""
	}
	return key
}

func (d *desktop) forgetEReader() error {
	if d.ereaderKeyFile == "" {
		return nil
	}
	if err := os.Remove(d.ereaderKeyFile); err != nil && !errors.Is(err, os.ErrNotExist) {
		return err
	}
	return nil
}

// needsListener reports whether something may connect without a new QR code.
func (d *desktop) needsListener() bool { return d.hasRememberedPhones() || d.ereaderKey() != "" }

// The reader asks once a minute; after this long without a question it is away.
const ereaderAway = 150 * time.Second

// ereaderSighting is when and from where the reader last asked.
type ereaderSighting struct {
	mu      sync.Mutex
	at      time.Time
	address string
}

// studioReader is what the Devices page says about the e-reader.
type studioReader struct {
	Online  bool
	Address string
	At      int64 // Unix milliseconds, 0 before the first question
}

func (d *desktop) sawEReader(address string) {
	d.ereaderSeen.mu.Lock()
	defer d.ereaderSeen.mu.Unlock()
	d.ereaderSeen.at, d.ereaderSeen.address = time.Now(), address
}

func (d *desktop) ereaderStatus(now time.Time) studioReader {
	d.ereaderSeen.mu.Lock()
	defer d.ereaderSeen.mu.Unlock()
	if d.ereaderSeen.at.IsZero() {
		return studioReader{}
	}
	return studioReader{Online: now.Sub(d.ereaderSeen.at) < ereaderAway, Address: d.ereaderSeen.address,
		At: d.ereaderSeen.at.UnixMilli()}
}
