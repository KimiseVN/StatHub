package main

import (
	"os"
	"path/filepath"
	"strings"
	"testing"
)

func TestEReaderKey(t *testing.T) {
	d := &desktop{}
	if d.ereaderKey() != "" || d.needsListener() || d.forgetEReader() != nil {
		t.Fatal("the feature should be off without a path")
	}
	d.ereaderKeyFile = filepath.Join(t.TempDir(), "ereader.key")
	if d.ereaderKey() != "" || d.forgetEReader() != nil {
		t.Fatal("the feature should be off without a file")
	}
	key := strings.Repeat("k", 43)
	for content, want := range map[string]string{
		key + "\r\n":                         key,
		"short":                              "",
		strings.Repeat("k", ereaderKeyMax+1): "",
		"":                                   "",
	} {
		if err := os.WriteFile(d.ereaderKeyFile, []byte(content), 0o600); err != nil {
			t.Fatal(err)
		}
		if got := d.ereaderKey(); got != want {
			t.Errorf("%d bytes: %q", len(content), got)
		}
	}
	os.WriteFile(d.ereaderKeyFile, []byte(key), 0o600)
	if !d.needsListener() {
		t.Fatal("a key should start the receiver")
	}
	if err := d.forgetEReader(); err != nil || d.ereaderKey() != "" {
		t.Fatal(err)
	}
}
