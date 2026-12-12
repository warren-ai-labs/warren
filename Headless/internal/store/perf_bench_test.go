package store

import (
	"context"
	"fmt"
	"path/filepath"
	"testing"
	"time"

	"github.com/abcdlsj/warren/Headless/internal/api"
)

func seedBenchmarkStore(b *testing.B) *Store {
	b.Helper()
	s, err := Open(filepath.Join(b.TempDir(), "state.json"), "bench-host")
	if err != nil {
		b.Fatal(err)
	}
	err = s.Update(func(state *api.State) error {
		for p := 0; p < 20; p++ {
			projectID := NewID()
			state.Projects = append(state.Projects, api.Project{
				ID: projectID, Name: fmt.Sprintf("project-%d", p), Path: "/work/project",
			})
			for w := 0; w < 3; w++ {
				workspaceID := NewID()
				state.Workspaces = append(state.Workspaces, api.Workspace{
					ID: workspaceID, ProjectID: projectID, Name: fmt.Sprintf("ws-%d", w), Path: "/work/project/wt",
				})
				for sess := 0; sess < 2; sess++ {
					state.Sessions = append(state.Sessions, api.Session{
						ID:          NewID(),
						WorkspaceID: workspaceID,
						Runtime:     "warren_session",
						Lifecycle:   "running",
					})
				}
			}
		}
		return nil
	})
	if err != nil {
		b.Fatal(err)
	}
	return s
}

func BenchmarkStoreUpdate(b *testing.B) {
	s := seedBenchmarkStore(b)
	b.ReportAllocs()
	b.ResetTimer()
	for i := 0; i < b.N; i++ {
		if err := s.Update(func(state *api.State) error {
			state.Sessions[0].Title = fmt.Sprintf("title-%d", i)
			return nil
		}); err != nil {
			b.Fatal(err)
		}
	}
}

func BenchmarkStoreUpdateNoOp(b *testing.B) {
	s := seedBenchmarkStore(b)
	b.ReportAllocs()
	b.ResetTimer()
	for i := 0; i < b.N; i++ {
		if err := s.Update(func(state *api.State) error {
			return nil
		}); err != nil {
			b.Fatal(err)
		}
	}
}

func BenchmarkAppendCanonicalEventsSingle(b *testing.B) {
	s, err := OpenAgentEventStore(filepath.Join(b.TempDir(), "events.db"))
	if err != nil {
		b.Fatal(err)
	}
	defer s.Close()
	ctx := context.Background()
	now := time.Now().UTC()
	b.ReportAllocs()
	b.ResetTimer()
	for i := 0; i < b.N; i++ {
		evt := api.CanonicalAgentEvent{
			EventID:    fmt.Sprintf("evt-%d", i),
			Type:       "message.delta",
			Origin:     api.AgentEventOrigin{Kind: "provider", Provider: "codex", Confidence: "native"},
			Payload:    map[string]any{"role": "assistant", "delta": "hello world token chunk"},
			OccurredAt: now,
		}
		if _, err := s.AppendCanonicalEvents(ctx, "stream-1", "exec-1", []api.CanonicalAgentEvent{evt}); err != nil {
			b.Fatal(err)
		}
	}
}

func BenchmarkAppendCanonicalEventsBatch50(b *testing.B) {
	s, err := OpenAgentEventStore(filepath.Join(b.TempDir(), "events.db"))
	if err != nil {
		b.Fatal(err)
	}
	defer s.Close()
	ctx := context.Background()
	now := time.Now().UTC()
	batch := make([]api.CanonicalAgentEvent, 50)
	b.ReportAllocs()
	b.ResetTimer()
	for i := 0; i < b.N; i++ {
		for j := range batch {
			batch[j] = api.CanonicalAgentEvent{
				EventID:    fmt.Sprintf("evt-%d-%d", i, j),
				Type:       "message.delta",
				Origin:     api.AgentEventOrigin{Kind: "provider", Provider: "codex", Confidence: "native"},
				Payload:    map[string]any{"role": "assistant", "delta": "hello world token chunk"},
				OccurredAt: now,
			}
		}
		if _, err := s.AppendCanonicalEvents(ctx, "stream-1", "exec-1", batch); err != nil {
			b.Fatal(err)
		}
	}
}
