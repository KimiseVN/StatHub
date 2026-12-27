// Package appdata names the folder where StatHub keeps its settings and keys,
// and brings over what an earlier install kept under the name SyncVoice.
package appdata

import (
	"errors"
	"io/fs"
	"os"
	"path/filepath"
)

const (
	// Name is the folder under the user's configuration folder.
	Name     = "StatHub"
	previous = "SyncVoice"
)

// Migrate copies the earlier folder to the new one, once. It does nothing when
// the new folder exists. The earlier folder stays as a backup.
func Migrate() error {
	root, err := os.UserConfigDir()
	if err != nil {
		return err
	}
	return migrate(root)
}

func migrate(root string) error {
	target, source := filepath.Join(root, Name), filepath.Join(root, previous)
	if _, err := os.Lstat(target); !errors.Is(err, fs.ErrNotExist) {
		return err
	}
	if info, err := os.Lstat(source); errors.Is(err, fs.ErrNotExist) || err == nil && !info.IsDir() {
		return nil
	} else if err != nil {
		return err
	}
	// Copy beside the target first, so a copy that stops half way is not taken
	// for the settings.
	stage := target + ".migrating"
	if err := os.RemoveAll(stage); err != nil {
		return err
	}
	if err := os.CopyFS(stage, os.DirFS(source)); err != nil {
		return err
	}
	return os.Rename(stage, target)
}
