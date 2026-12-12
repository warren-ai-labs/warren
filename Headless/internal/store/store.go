package store

import (
	"bytes"
	"crypto/rand"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"os"
	"os/user"
	"path/filepath"
	"runtime"
	"strings"
	"sync"
	"time"

	"github.com/abcdlsj/warren/Headless/internal/api"
)

type Store struct {
	// mu guards the published state, revision, and change channel. It is held
	// only for the clone of the current state and for the pointer swap that
	// publishes an update, never across disk I/O. Roster snapshots and session
	// lookups read through mu, so holding it during the full state.json rewrite
	// used to starve terminal attaches for seconds after a daemon restart.
	mu sync.RWMutex
	// writeMu serializes writers and their persistence so a slow disk write can
	// neither block readers of mu nor let two writers interleave.
	writeMu       sync.Mutex
	lastSavedJSON []byte
	path          string
	state    api.State
	revision uint64
	changed  chan struct{}
}

const currentSchema = 4

var alreadyChanged = func() <-chan struct{} {
	value := make(chan struct{})
	close(value)
	return value
}()

func Open(path, hostName string) (*Store, error) {
	s := &Store{path: path, changed: make(chan struct{})}
	data, err := os.ReadFile(path)
	if err == nil {
		if err := json.Unmarshal(data, &s.state); err != nil {
			return nil, fmt.Errorf("decode state: %w", err)
		}
		migrated := false
		switch s.state.Schema {
		case 1, 2, 3:
			// The state shape remains compatible across these releases. Bump the
			// marker and preserve every known field instead of forcing a reset.
			// Schema 4 adds Host-owned Pane Groups; a Host that has never served a
			// split simply carries none.
			s.state.Schema = currentSchema
			migrated = true
		case currentSchema:
		default:
			return nil, &StateResetError{Path: path, FoundSchema: s.state.Schema, RequiredSchema: currentSchema}
		}
		if backfillActivity(&s.state) {
			migrated = true
		}
		// The Host is named after the machine, so a renamed machine renames
		// the Host instead of keeping the name it had when the state began.
		if name := ResolveHostName(hostName); name != "" && name != s.state.Host.Name {
			s.state.Host.Name = name
			migrated = true
		}
		if migrated {
			if err := s.save(s.state); err != nil {
				return nil, err
			}
		}
		return s, nil
	}
	if !errors.Is(err, os.ErrNotExist) {
		return nil, fmt.Errorf("read state: %w", err)
	}
	hostName = ResolveHostName(hostName)
	current, _ := user.Current()
	s.state = api.State{
		Schema: currentSchema,
		Host:   api.Host{ID: NewID(), Name: hostName, User: userName(current), OS: runtime.GOOS + "/" + runtime.GOARCH, Version: api.Version},
	}
	if err := s.save(s.state); err != nil {
		return nil, err
	}
	return s, nil
}

// StateResetError is returned for unknown or future state files. Known older
// schemas are upgraded in place because their fields remain compatible.
type StateResetError struct {
	Path           string
	FoundSchema    int
	RequiredSchema int
}

func (e *StateResetError) Error() string {
	if e == nil {
		return "state_reset_required"
	}
	return fmt.Sprintf("state_reset_required: %s has schema %d; create a fresh state file with schema %d", e.Path, e.FoundSchema, e.RequiredSchema)
}

// ResolveHostName returns the Host's display name: the configured one when
// set, otherwise the machine's current host name.
func ResolveHostName(configured string) string {
	if name := strings.TrimSpace(configured); name != "" {
		return name
	}
	name, _ := os.Hostname()
	return strings.TrimSpace(name)
}

// SetHostName renames the Host, leaving the state untouched when the name is
// empty or already current.
func (s *Store) SetHostName(name string) error {
	if name == "" || s.Snapshot().Host.Name == name {
		return nil
	}
	return s.Update(func(state *api.State) error {
		state.Host.Name = name
		return nil
	})
}

func userName(value *user.User) string {
	if value == nil {
		return ""
	}
	return value.Username
}

func (s *Store) Snapshot() api.State {
	state, _ := s.SnapshotVersion()
	return state
}

func (s *Store) SnapshotVersion() (api.State, uint64) {
	s.mu.RLock()
	defer s.mu.RUnlock()
	return clone(s.state), s.revision
}

// Revision returns the current monotonic state revision without cloning state.
func (s *Store) Revision() uint64 {
	s.mu.RLock()
	defer s.mu.RUnlock()
	return s.revision
}

// HostInfo returns the Host identity metadata without cloning the full state.
func (s *Store) HostInfo() api.Host {
	s.mu.RLock()
	defer s.mu.RUnlock()
	return s.state.Host
}

// GhostlineMigration returns a shallow copy of the current migration record, if any.
func (s *Store) GhostlineMigration() *api.GhostlineMigration {
	s.mu.RLock()
	defer s.mu.RUnlock()
	if s.state.GhostlineMigration == nil {
		return nil
	}
	copyValue := *s.state.GhostlineMigration
	return &copyValue
}

func (s *Store) ChangesSince(revision uint64) <-chan struct{} {
	s.mu.RLock()
	defer s.mu.RUnlock()
	if revision != s.revision {
		return alreadyChanged
	}
	return s.changed
}

func (s *Store) Update(fn func(*api.State) error) error {
	// Writers are serialized by writeMu while mu is only taken for the clone
	// and the publish below. Snapshot, SnapshotVersion, and ChangesSince
	// therefore never wait for the state.json rewrite or for another writer.
	s.writeMu.Lock()
	defer s.writeMu.Unlock()

	s.mu.RLock()
	next := clone(s.state)
	s.mu.RUnlock()

	if err := fn(&next); err != nil {
		return err
	}
	// s.state only changes under writeMu, which this writer holds.
	stampActivity(&s.state, &next, time.Now().UTC())
	// Persist before publishing so a failed write leaves the in-memory state
	// untouched, matching the previous rollback contract.
	written, err := s.saveIfChanged(next)
	if err != nil {
		return err
	}
	if !written {
		return nil
	}

	s.mu.Lock()
	s.state = next
	s.revision++
	close(s.changed)
	s.changed = make(chan struct{})
	s.mu.Unlock()
	return nil
}

// save persists value to disk unconditionally (used during Open/migrations).
func (s *Store) save(value api.State) error {
	_, err := s.saveBytes(value, false)
	return err
}

// saveIfChanged persists value to disk only when its serialized JSON differs
// from the last durable snapshot written by this Store.
func (s *Store) saveIfChanged(value api.State) (bool, error) {
	return s.saveBytes(value, true)
}

func (s *Store) saveBytes(value api.State, skipUnchanged bool) (bool, error) {
	data, err := json.Marshal(value)
	if err != nil {
		return false, err
	}
	data = append(data, '\n')
	if skipUnchanged && len(s.lastSavedJSON) > 0 && bytes.Equal(data, s.lastSavedJSON) {
		return false, nil
	}
	temporary := s.path + ".tmp"
	if err := os.WriteFile(temporary, data, 0o600); err != nil {
		if errors.Is(err, os.ErrNotExist) {
			if mkErr := os.MkdirAll(filepath.Dir(s.path), 0o700); mkErr != nil {
				return false, fmt.Errorf("create state directory: %w", mkErr)
			}
			err = os.WriteFile(temporary, data, 0o600)
		}
		if err != nil {
			return false, fmt.Errorf("write state: %w", err)
		}
	}
	if err := os.Rename(temporary, s.path); err != nil {
		return false, fmt.Errorf("commit state: %w", err)
	}
	s.lastSavedJSON = data
	return true, nil
}

// Read executes fn with a read-only view of the current state under RLock
// without deep-cloning slices or pointer graphs. Callers must not retain or
// mutate slices/pointers inside state after fn returns.
func (s *Store) Read(fn func(api.State)) {
	s.mu.RLock()
	defer s.mu.RUnlock()
	fn(s.state)
}

func NewID() string {
	var raw [16]byte
	if _, err := rand.Read(raw[:]); err != nil {
		panic(err)
	}
	raw[6] = (raw[6] & 0x0f) | 0x40
	raw[8] = (raw[8] & 0x3f) | 0x80
	value := hex.EncodeToString(raw[:])
	return value[0:8] + "-" + value[8:12] + "-" + value[12:16] + "-" + value[16:20] + "-" + value[20:32]
}

func clone(value api.State) api.State {
	result := value
	if len(value.Tasks) > 0 {
		result.Tasks = make([]api.Task, len(value.Tasks))
		copy(result.Tasks, value.Tasks)
	} else {
		result.Tasks = nil
	}
	if len(value.Projects) > 0 {
		result.Projects = make([]api.Project, len(value.Projects))
		copy(result.Projects, value.Projects)
	} else {
		result.Projects = nil
	}
	if len(value.Workspaces) > 0 {
		result.Workspaces = make([]api.Workspace, len(value.Workspaces))
		copy(result.Workspaces, value.Workspaces)
	} else {
		result.Workspaces = nil
	}
	// A Pane Group's tree is a pointer graph. Copying the slice element alone
	// would leave every snapshot sharing the nodes with the published state, so
	// an in-place edit would be invisible to a before/after comparison and a
	// reader could observe a half-applied arrangement.
	if len(value.PaneGroups) > 0 {
		result.PaneGroups = make([]api.PaneGroup, len(value.PaneGroups))
		for index, group := range value.PaneGroups {
			group.Tree = *clonePaneNode(&group.Tree)
			result.PaneGroups[index] = group
		}
	} else {
		result.PaneGroups = nil
	}
	if len(value.Sessions) > 0 {
		result.Sessions = make([]api.Session, len(value.Sessions))
		copy(result.Sessions, value.Sessions)
		endedCount := 0
		for index := range value.Sessions {
			if value.Sessions[index].EndedAt != nil {
				endedCount++
			}
		}
		var endedPool []time.Time
		if endedCount > 0 {
			endedPool = make([]time.Time, endedCount)
		}
		endedIdx := 0
		for index := range result.Sessions {
			if caps := value.Sessions[index].AgentCapabilities; caps != nil {
				copied := make([]string, len(caps))
				copy(copied, caps)
				result.Sessions[index].AgentCapabilities = copied
			}
			if value.Sessions[index].EndedAt != nil {
				endedPool[endedIdx] = *value.Sessions[index].EndedAt
				result.Sessions[index].EndedAt = &endedPool[endedIdx]
				endedIdx++
			}
		}
	} else {
		result.Sessions = nil
	}
	if value.GhostlineMigration != nil {
		migration := *value.GhostlineMigration
		migration.SkippedSessions = append([]string(nil), value.GhostlineMigration.SkippedSessions...)
		if value.GhostlineMigration.SkipReasons != nil {
			migration.SkipReasons = make(map[string]string, len(value.GhostlineMigration.SkipReasons))
			for key, reason := range value.GhostlineMigration.SkipReasons {
				migration.SkipReasons[key] = reason
			}
		}
		result.GhostlineMigration = &migration
	}
	if len(value.Operations) > 0 {
		result.Operations = make([]api.OperationAudit, len(value.Operations))
		copy(result.Operations, value.Operations)
		revertedCount := 0
		for index := range value.Operations {
			if value.Operations[index].RevertedAt != nil {
				revertedCount++
			}
		}
		var revertedPool []time.Time
		if revertedCount > 0 {
			revertedPool = make([]time.Time, revertedCount)
		}
		revertedIdx := 0
		for index := range result.Operations {
			if value.Operations[index].RevertedAt != nil {
				revertedPool[revertedIdx] = *value.Operations[index].RevertedAt
				result.Operations[index].RevertedAt = &revertedPool[revertedIdx]
				revertedIdx++
			}
		}
	} else {
		result.Operations = nil
	}
	return result
}

func clonePaneNode(node *api.PaneNode) *api.PaneNode {
	if node == nil {
		return nil
	}
	cloned := *node
	cloned.First = clonePaneNode(node.First)
	cloned.Second = clonePaneNode(node.Second)
	return &cloned
}
