package appdata

import (
	"os"
	"path/filepath"
	"testing"
)

func TestMigrate(t *testing.T) {
	root := t.TempDir()
	if err := migrate(root); err != nil {
		t.Fatal(err)
	}
	if _, err := os.Stat(filepath.Join(root, Name)); !os.IsNotExist(err) {
		t.Fatal("a new install needs no folder")
	}
	old := filepath.Join(root, previous, "https", "ca.pem")
	os.MkdirAll(filepath.Dir(old), 0o700)
	os.WriteFile(old, []byte("one"), 0o600)
	if err := migrate(root); err != nil {
		t.Fatal(err)
	}
	copied := filepath.Join(root, Name, "https", "ca.pem")
	if data, err := os.ReadFile(copied); err != nil || string(data) != "one" {
		t.Fatal("not copied", err)
	}
	if _, err := os.Stat(old); err != nil {
		t.Fatal("the earlier folder must stay")
	}
	// What the owner removed must not come back.
	os.Remove(copied)
	if err := migrate(root); err != nil {
		t.Fatal(err)
	}
	if _, err := os.Stat(copied); !os.IsNotExist(err) {
		t.Fatal("copied a second time")
	}
}
