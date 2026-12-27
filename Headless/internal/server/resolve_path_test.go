package server

import (
	"log/slog"
	"net/http/httptest"
	"os"
	"os/exec"
	"path/filepath"
	"testing"

	"github.com/abcdlsj/warren/Headless/internal/api"
)

func initTestGitRepo(t *testing.T, dir string) {
	t.Helper()
	if err := os.MkdirAll(dir, 0o755); err != nil {
		t.Fatalf("mkdir git repo: %v", err)
	}
	runGit := func(args ...string) {
		t.Helper()
		cmd := exec.Command("git", append([]string{"-C", dir}, args...)...)
		cmd.Env = append(os.Environ(),
			"GIT_AUTHOR_NAME=Test",
			"GIT_AUTHOR_EMAIL=test@example.com",
			"GIT_COMMITTER_NAME=Test",
			"GIT_COMMITTER_EMAIL=test@example.com",
		)
		if out, err := cmd.CombinedOutput(); err != nil {
			t.Fatalf("git %v: %s: %v", args, string(out), err)
		}
	}
	runGit("init", "-b", "main")
	if err := os.WriteFile(filepath.Join(dir, "README.md"), []byte("hello\n"), 0o644); err != nil {
		t.Fatalf("write README: %v", err)
	}
	runGit("add", "README.md")
	runGit("commit", "-m", "init")
}

func TestResolveWorkspacePathDirectoryAndSubdir(t *testing.T) {
	service := newTaskWorkspaceService(t)
	dir := filepath.Join(t.TempDir(), "notes")
	sub := filepath.Join(dir, "daily")
	if err := os.MkdirAll(sub, 0o755); err != nil {
		t.Fatalf("mkdir: %v", err)
	}

	first, err := service.ResolveWorkspacePath(dir)
	if err != nil {
		t.Fatalf("ResolveWorkspacePath(dir): %v", err)
	}
	if !first.Created || first.Workspace.Kind != "directory" || first.Workspace.ProjectID != "" {
		t.Fatalf("unexpected first result: %+v", first)
	}

	again, err := service.ResolveWorkspacePath(dir)
	if err != nil {
		t.Fatalf("ResolveWorkspacePath(dir again): %v", err)
	}
	if again.Created || again.Workspace.ID != first.Workspace.ID {
		t.Fatalf("expected reuse of directory workspace, got %+v", again)
	}

	nested, err := service.ResolveWorkspacePath(sub)
	if err != nil {
		t.Fatalf("ResolveWorkspacePath(sub): %v", err)
	}
	if nested.Created || nested.Workspace.ID != first.Workspace.ID {
		t.Fatalf("expected subdir to match parent workspace, got %+v", nested)
	}
	if !samePath(nested.TargetDir, sub) {
		t.Fatalf("TargetDir = %q, want %q", nested.TargetDir, sub)
	}
}

func TestResolveWorkspacePathGitRepoAndLinkedWorktree(t *testing.T) {
	service := newTaskWorkspaceService(t)
	root := t.TempDir()
	repo := filepath.Join(root, "alpha")
	initTestGitRepo(t, repo)

	sub := filepath.Join(repo, "pkg", "core")
	if err := os.MkdirAll(sub, 0o755); err != nil {
		t.Fatalf("mkdir subdir: %v", err)
	}

	res, err := service.ResolveWorkspacePath(sub)
	if err != nil {
		t.Fatalf("ResolveWorkspacePath(git subdir): %v", err)
	}
	if !res.ProjectCreated || res.Project == nil || res.Workspace.ProjectID == "" {
		t.Fatalf("expected auto-registered git project, got %+v", res)
	}
	if res.Workspace.Kind != "root" || !samePath(res.TargetDir, sub) {
		t.Fatalf("unexpected git workspace resolution: %+v", res)
	}

	// Create an external linked worktree and resolve it.
	wtPath := filepath.Join(root, "alpha-feature")
	cmd := exec.Command("git", "-C", repo, "worktree", "add", "-b", "feature/open", wtPath)
	if out, err := cmd.CombinedOutput(); err != nil {
		t.Fatalf("git worktree add: %s: %v", string(out), err)
	}

	wtRes, err := service.ResolveWorkspacePath(wtPath)
	if err != nil {
		t.Fatalf("ResolveWorkspacePath(linked worktree): %v", err)
	}
	if wtRes.ProjectCreated {
		t.Fatalf("expected existing project reuse, got ProjectCreated=true")
	}
	if !wtRes.Created || wtRes.Workspace.ProjectID != res.Project.ID || wtRes.Workspace.ID == res.Workspace.ID {
		t.Fatalf("expected newly imported linked worktree workspace, got %+v", wtRes)
	}
	if !samePath(wtRes.Workspace.Path, wtPath) {
		t.Fatalf("worktree path = %q, want %q", wtRes.Workspace.Path, wtPath)
	}
}

func TestResolveWorkspacePathScriptFileAndRPC(t *testing.T) {
	service := newTaskWorkspaceService(t)
	dir := filepath.Join(t.TempDir(), "scripts")
	if err := os.MkdirAll(dir, 0o755); err != nil {
		t.Fatalf("mkdir scripts: %v", err)
	}
	script := filepath.Join(dir, "deploy.command")
	if err := os.WriteFile(script, []byte("#!/bin/sh\necho hi\n"), 0o755); err != nil {
		t.Fatalf("write script: %v", err)
	}

	httpServer := httptest.NewServer(NewHTTPServer(service, "secret", slog.Default()).Handler())
	defer httpServer.Close()

	conn := openAuthenticatedConnection(t, httpServer.URL, "/v1/ws")
	defer conn.Close()

	resolved := requestResult[api.WorkspaceResolvePathResult](t, conn, "workspace.resolvePath", map[string]any{
		"path": script,
	})
	if !resolved.IsScript || !samePath(resolved.FilePath, script) || !samePath(resolved.TargetDir, dir) {
		t.Fatalf("unexpected script resolution: %+v", resolved)
	}
	if resolved.Workspace.Kind != "directory" || !samePath(resolved.Workspace.Path, dir) {
		t.Fatalf("unexpected script workspace: %+v", resolved.Workspace)
	}

	if _, err := service.ResolveWorkspacePath(filepath.Join(dir, "missing")); err == nil {
		t.Fatal("expected error for nonexistent path")
	}
}
