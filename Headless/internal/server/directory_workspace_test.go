package server

import (
	"context"
	"log/slog"
	"net/http/httptest"
	"os"
	"path/filepath"
	"strings"
	"testing"

	"github.com/abcdlsj/warren/Headless/internal/api"
)

func TestDirectoryWorkspaceLifecycle(t *testing.T) {
	service := newTaskWorkspaceService(t)
	dir := t.TempDir()

	// Creating a directory workspace without a project succeeds and omits projectID.
	created, err := service.CreateDirectoryWorkspace(dir, "", "", "66666666-6666-4666-8666-666666666666")
	if err != nil {
		t.Fatalf("create directory workspace: %v", err)
	}
	if !created.Created {
		t.Fatal("expected Created=true on first creation")
	}
	if created.GitWorktree {
		t.Fatal("expected GitWorktree=false for directory workspace")
	}
	if created.ProjectID != "" {
		t.Fatalf("expected empty ProjectID, got %q", created.ProjectID)
	}
	if created.Kind != "directory" {
		t.Fatalf("expected Kind=directory, got %q", created.Kind)
	}
	if created.Name != filepath.Base(dir) {
		t.Fatalf("expected default name %q, got %q", filepath.Base(dir), created.Name)
	}

	// Replaying with the same request ID returns the exact first persisted result.
	replayed, err := service.CreateDirectoryWorkspace(dir, "", "", "66666666-6666-4666-8666-666666666666")
	if err != nil {
		t.Fatalf("replay directory workspace: %v", err)
	}
	if replayed.ID != created.ID || !replayed.Created {
		t.Fatalf("unexpected replay result: %+v", replayed)
	}

	// Creating again for the same directory path without requestId reuses the existing workspace.
	reused, err := service.CreateDirectoryWorkspace(dir, "ignored", "", "")
	if err != nil {
		t.Fatalf("reuse directory workspace: %v", err)
	}
	if reused.ID != created.ID || reused.Created {
		t.Fatalf("expected reuse of existing directory workspace, got %+v", reused)
	}

	// Rename, pin, and create a second directory workspace to verify ordering & move.
	if err := service.RenameWorkspace(created.ID, "scratch"); err != nil {
		t.Fatalf("rename directory workspace: %v", err)
	}
	if err := service.SetWorkspacePinned(created.ID, true); err != nil {
		t.Fatalf("pin directory workspace: %v", err)
	}

	dir2 := t.TempDir()
	second, err := service.CreateDirectoryWorkspace(dir2, "second", "", "")
	if err != nil {
		t.Fatalf("create second directory workspace: %v", err)
	}
	if err := service.MoveWorkspace(second.ID, created.ID); err != nil {
		t.Fatalf("move directory workspace: %v", err)
	}

	// Verify roster contains both directory workspaces with empty ProjectID.
	roster := service.Roster(context.Background())
	found := map[string]api.Workspace{}
	for _, ws := range roster.Workspaces {
		found[ws.ID] = ws
	}
	if got := found[created.ID]; got.Name != "scratch" || !got.Pinned || got.ProjectID != "" || got.Kind != "directory" {
		t.Fatalf("unexpected first directory workspace in roster: %+v", got)
	}
	if got := found[second.ID]; got.Order != 0 || got.ProjectID != "" {
		t.Fatalf("unexpected second directory workspace after move: %+v", got)
	}

	// Merge state refresh ignores directory workspaces without error.
	service.refreshMergeStates(context.Background())

	// Removing a directory workspace removes the record without deleting the folder on disk.
	if err := service.RemoveWorkspace(context.Background(), created.ID, RemoveWorkspaceOptions{Force: true, RemoveWorktree: true}); err != nil {
		t.Fatalf("remove directory workspace: %v", err)
	}
	if info, err := os.Stat(dir); err != nil || !info.IsDir() {
		t.Fatalf("directory workspace removal must never delete directory on disk: err=%v", err)
	}
}

func TestDirectoryWorkspaceRequiresExistingDirectory(t *testing.T) {
	service := newTaskWorkspaceService(t)

	if _, err := service.CreateDirectoryWorkspace("", "", "", ""); err == nil || !strings.Contains(err.Error(), "path is required") {
		t.Fatalf("expected path required error, got %v", err)
	}

	missing := filepath.Join(t.TempDir(), "does-not-exist")
	if _, err := service.CreateDirectoryWorkspace(missing, "", "", ""); err == nil || !strings.Contains(err.Error(), "not a directory") {
		t.Fatalf("expected not a directory error, got %v", err)
	}
}

func TestDirectoryWorkspaceViaRPC(t *testing.T) {
	service := newTaskWorkspaceService(t)
	httpServer := httptest.NewServer(NewHTTPServer(service, "secret", slog.Default()).Handler())
	defer httpServer.Close()
	mutator := openAuthenticatedConnection(t, httpServer.URL, "/v1/ws")
	defer mutator.Close()
	dir := t.TempDir()

	created := requestResult[api.WorkspaceCreateResult](t, mutator, "workspace.create", map[string]any{
		"path": dir,
		"name": "notes",
	})
	if !created.Created || created.ProjectID != "" || created.Kind != "directory" || created.Name != "notes" {
		t.Fatalf("unexpected RPC create result: %+v", created)
	}
	if created.GitWorktree {
		t.Fatal("directory workspace must report gitWorktree=false")
	}

	// Ensure a task can aggregate a directory workspace without assigning a project.
	task := requestResult[api.Task](t, mutator, "task.create", map[string]any{
		"name": "daily",
	})
	_ = requestResult[map[string]any](t, mutator, "task.attach", map[string]any{
		"id":        task.ID,
		"workspace": created.ID,
	})

	roster := requestResult[api.State](t, mutator, "roster", map[string]any{})
	var found *api.Workspace
	for i := range roster.Workspaces {
		if roster.Workspaces[i].ID == created.ID {
			found = &roster.Workspaces[i]
			break
		}
	}
	if found == nil || found.TaskID != task.ID || found.ProjectID != "" {
		t.Fatalf("expected directory workspace attached to task with empty project, got %+v", found)
	}
}
