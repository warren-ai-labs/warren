package agent

import (
	"context"
	"database/sql"
	"net/url"
	"os"
	"path/filepath"
	"sync"
	"time"

	_ "github.com/ncruces/go-sqlite3/driver"
)

type cachedROSQLite struct {
	mu   sync.Mutex
	db   *sql.DB
	info os.FileInfo
}

var roSQLiteCache struct {
	mu      sync.Mutex
	entries map[string]*cachedROSQLite
}

const maxCachedROSQLiteEntries = 16

// withCachedReadOnlySQLite executes fn against a cached read-only SQLite
// connection for path. Because Warren uses WASM-backed ncruces/go-sqlite3,
// opening and closing a fresh *sql.DB on every 500ms/1s poll creates and tears
// down a WASM runtime each tick. Caching the read-only handle (and reopening
// automatically when the underlying file inode changes or a query errors)
// eliminates that recurring overhead while keeping reads strictly query_only.
func withCachedReadOnlySQLite(path string, timeout time.Duration, fn func(context.Context, *sql.DB) error) error {
	clean := filepath.Clean(path)
	stat, err := os.Stat(clean)
	if err != nil {
		return err
	}

	roSQLiteCache.mu.Lock()
	if roSQLiteCache.entries == nil {
		roSQLiteCache.entries = make(map[string]*cachedROSQLite)
	}
	entry := roSQLiteCache.entries[clean]
	if entry == nil {
		if len(roSQLiteCache.entries) >= maxCachedROSQLiteEntries {
			for k, old := range roSQLiteCache.entries {
				delete(roSQLiteCache.entries, k)
				old.mu.Lock()
				if old.db != nil {
					_ = old.db.Close()
					old.db = nil
				}
				old.mu.Unlock()
				break
			}
		}
		entry = &cachedROSQLite{}
		roSQLiteCache.entries[clean] = entry
	}
	roSQLiteCache.mu.Unlock()

	entry.mu.Lock()
	defer entry.mu.Unlock()

	if entry.db != nil && (entry.info == nil || !os.SameFile(entry.info, stat)) {
		_ = entry.db.Close()
		entry.db = nil
		entry.info = nil
	}
	if entry.db == nil {
		uri := url.URL{
			Scheme:   "file",
			Path:     filepath.ToSlash(clean),
			RawQuery: "mode=ro&_pragma=busy_timeout(1000)",
		}
		db, openErr := sql.Open("sqlite3", uri.String())
		if openErr != nil {
			return openErr
		}
		db.SetMaxOpenConns(1)
		ctx, cancel := context.WithTimeout(context.Background(), timeout)
		_, pragmaErr := db.ExecContext(ctx, "PRAGMA query_only = ON")
		cancel()
		if pragmaErr != nil {
			_ = db.Close()
			return pragmaErr
		}
		entry.db = db
		entry.info = stat
	}

	ctx, cancel := context.WithTimeout(context.Background(), timeout)
	defer cancel()
	if err := fn(ctx, entry.db); err != nil {
		// On error (e.g. DB rotated/closed), drop cached handle so next poll
		// gets a fresh connection.
		_ = entry.db.Close()
		entry.db = nil
		entry.info = nil
		return err
	}
	return nil
}
