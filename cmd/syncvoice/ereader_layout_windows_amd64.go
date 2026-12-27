package main

import (
	"encoding/json"
	"errors"
	"io"
	"os"
	"path/filepath"

	"syncvoice/internal/receiver"
)

// The layout is a few cards; anything larger is not one.
const ereaderLayoutLimit = 8 << 10

// The layout of the e-reader is kept beside its key.
func (d *desktop) ereaderLayoutPath() string {
	if d.ereaderKeyFile == "" {
		return ""
	}
	return filepath.Join(filepath.Dir(d.ereaderKeyFile), "ereader-layout.json")
}

// ereaderLayout reads the file on each call; it runs on request goroutines.
func (d *desktop) ereaderLayout() receiver.EReaderLayout {
	var layout receiver.EReaderLayout
	if file, err := os.Open(d.ereaderLayoutPath()); err == nil {
		defer file.Close()
		if body, err := io.ReadAll(io.LimitReader(file, ereaderLayoutLimit)); err == nil && json.Unmarshal(body, &layout) != nil {
			layout = receiver.EReaderLayout{}
		}
	}
	return layout.Normalized()
}

// saveEReaderLayout keeps the layout that the page of the PC sent. An empty
// object restores the first one.
func (d *desktop) saveEReaderLayout(value string) error {
	path := d.ereaderLayoutPath()
	if path == "" {
		return nil
	}
	var layout receiver.EReaderLayout
	if len(value) > ereaderLayoutLimit {
		return errors.New("the e-reader layout is too large")
	}
	if err := json.Unmarshal([]byte(value), &layout); err != nil {
		return err
	}
	body, err := json.Marshal(layout.Normalized())
	if err != nil {
		return err
	}
	return os.WriteFile(path, body, 0o600)
}
