package server

import (
	"errors"
	"fmt"
	"os"
	"path/filepath"
	"strings"

	"github.com/abcdlsj/warren/Headless/internal/api"
)

// ResolveWorkspacePath maps a local filesystem path (directory or file) to an
// existing or newly registered Workspace:
//
//  1. An exact path match against any existing Workspace wins immediately.
//  2. If the target directory is inside a Git repository, locate or register
//     the owning Project and its matching root/linked-worktree Workspace.
//  3. Otherwise, longest-prefix match against existing non-broad Workspaces
//     (never letting `/` or `$HOME` swallow arbitrary subdirectories), or
//     create a standalone `"directory"` Workspace at the target directory.
func (s *Service) ResolveWorkspacePath(rawPath string) (api.WorkspaceResolvePathResult, error) {
	trimmed := strings.TrimSpace(rawPath)
	if trimmed == "" {
		return api.WorkspaceResolvePathResult{}, errors.New("path is required")
	}
	absPath, err := filepath.Abs(expandHome(trimmed))
	if err != nil {
		return api.WorkspaceResolvePathResult{}, fmt.Errorf("resolve path: %w", err)
	}
	absPath = filepath.Clean(absPath)

	info, err := os.Stat(absPath)
	if err != nil {
		return api.WorkspaceResolvePathResult{}, fmt.Errorf("path does not exist: %s", absPath)
	}

	targetDir := absPath
	filePath := ""
	isScript := false
	if !info.IsDir() {
		targetDir = filepath.Dir(absPath)
		filePath = absPath
		isScript = isExecutableScriptFile(absPath, info)
	}
	targetKey := normalizedPathKey(targetDir)

	// 1. Exact match against any existing workspace.
	state := s.Store.Snapshot()
	if ws, found := findExactWorkspaceByPath(state.Workspaces, targetKey); found {
		return api.WorkspaceResolvePathResult{
			Workspace: ws,
			Project:   findProjectPointer(state.Projects, ws.ProjectID),
			Created:   false,
			TargetDir: targetDir,
			FilePath:  filePath,
			IsScript:  isScript,
		}, nil
	}

	// 2. Inside a Git repository (main checkout or linked worktree).
	if worktrees, gitErr := listGitWorktrees(targetDir); gitErr == nil && len(worktrees) > 0 {
		matchedWorktree := bestMatchingWorktree(worktrees, targetKey)
		wtKey := normalizedPathKey(matchedWorktree.Path)

		// Check if a registered workspace already covers targetDir within this worktree.
		if ws, found := findLongestPrefixWorkspace(state.Workspaces, targetKey, func(candidate api.Workspace) bool {
			candKey := normalizedPathKey(candidate.Path)
			return candKey == wtKey || isPathWithin(candKey, wtKey)
		}); found {
			return api.WorkspaceResolvePathResult{
				Workspace: ws,
				Project:   findProjectPointer(state.Projects, ws.ProjectID),
				Created:   false,
				TargetDir: targetDir,
				FilePath:  filePath,
				IsScript:  isScript,
			}, nil
		}

		mainRoot := filepath.Clean(worktrees[0].Path)
		project, projectCreated, err := s.ensureProjectForPath(mainRoot)
		if err != nil {
			return api.WorkspaceResolvePathResult{}, err
		}

		// Re-check workspaces after project registration (AddProject creates
		// the root workspace and may auto-import linked worktrees).
		state = s.Store.Snapshot()
		if ws, found := findExactWorkspaceByPath(state.Workspaces, wtKey); found {
			return api.WorkspaceResolvePathResult{
				Workspace:      ws,
				Project:        findProjectPointer(state.Projects, ws.ProjectID),
				Created:        projectCreated,
				ProjectCreated: projectCreated,
				TargetDir:      targetDir,
				FilePath:       filePath,
				IsScript:       isScript,
			}, nil
		}

		// Import the specific linked worktree checkout without touching disk.
		imported, err := s.ImportProjectWorktrees(project.ID, []string{matchedWorktree.Path})
		if err == nil && len(imported) > 0 {
			ws := imported[0]
			proj := project
			return api.WorkspaceResolvePathResult{
				Workspace:      ws,
				Project:        &proj,
				Created:        true,
				ProjectCreated: projectCreated,
				TargetDir:      targetDir,
				FilePath:       filePath,
				IsScript:       isScript,
			}, nil
		}
		// Race fallback: another caller may have imported it concurrently.
		state = s.Store.Snapshot()
		if ws, found := findExactWorkspaceByPath(state.Workspaces, wtKey); found {
			return api.WorkspaceResolvePathResult{
				Workspace:      ws,
				Project:        findProjectPointer(state.Projects, ws.ProjectID),
				Created:        projectCreated,
				ProjectCreated: projectCreated,
				TargetDir:      targetDir,
				FilePath:       filePath,
				IsScript:       isScript,
			}, nil
		}
		if err != nil {
			return api.WorkspaceResolvePathResult{}, err
		}
	}

	// 3. Longest-prefix match against non-broad existing workspaces.
	homeKey := ""
	if home, err := os.UserHomeDir(); err == nil && home != "" {
		homeKey = normalizedPathKey(home)
	}
	if ws, found := findLongestPrefixWorkspace(state.Workspaces, targetKey, func(candidate api.Workspace) bool {
		candKey := normalizedPathKey(candidate.Path)
		if candKey == string(os.PathSeparator) || (homeKey != "" && candKey == homeKey) {
			return false
		}
		return true
	}); found {
		return api.WorkspaceResolvePathResult{
			Workspace: ws,
			Project:   findProjectPointer(state.Projects, ws.ProjectID),
			Created:   false,
			TargetDir: targetDir,
			FilePath:  filePath,
			IsScript:  isScript,
		}, nil
	}

	// 4. Standalone directory workspace.
	created, err := s.CreateDirectoryWorkspace(targetDir, "", "", "")
	if err != nil {
		return api.WorkspaceResolvePathResult{}, err
	}
	return api.WorkspaceResolvePathResult{
		Workspace: created.Workspace,
		Created:   created.Created,
		TargetDir: targetDir,
		FilePath:  filePath,
		IsScript:  isScript,
	}, nil
}

func (s *Service) ensureProjectForPath(mainRoot string) (api.Project, bool, error) {
	mainKey := normalizedPathKey(mainRoot)
	state := s.Store.Snapshot()
	for _, project := range state.Projects {
		if normalizedPathKey(project.Path) == mainKey {
			return project, false, nil
		}
	}
	project, err := s.AddProject(mainRoot, "")
	if err == nil {
		return project, true, nil
	}
	// Handle concurrent creation gracefully.
	state = s.Store.Snapshot()
	for _, existing := range state.Projects {
		if normalizedPathKey(existing.Path) == mainKey {
			return existing, false, nil
		}
	}
	return api.Project{}, false, err
}

func findExactWorkspaceByPath(workspaces []api.Workspace, targetKey string) (api.Workspace, bool) {
	for _, ws := range workspaces {
		if normalizedPathKey(ws.Path) == targetKey {
			return ws, true
		}
	}
	return api.Workspace{}, false
}

func findLongestPrefixWorkspace(
	workspaces []api.Workspace,
	targetKey string,
	accept func(api.Workspace) bool,
) (api.Workspace, bool) {
	var best api.Workspace
	bestLen := -1
	for _, ws := range workspaces {
		if accept != nil && !accept(ws) {
			continue
		}
		wsKey := normalizedPathKey(ws.Path)
		if !isPathWithin(targetKey, wsKey) {
			continue
		}
		if len(wsKey) > bestLen {
			best = ws
			bestLen = len(wsKey)
		}
	}
	if bestLen < 0 {
		return api.Workspace{}, false
	}
	return best, true
}

func bestMatchingWorktree(worktrees []gitWorktree, targetKey string) gitWorktree {
	best := worktrees[0]
	bestLen := -1
	for _, wt := range worktrees {
		wtKey := normalizedPathKey(wt.Path)
		if isPathWithin(targetKey, wtKey) && len(wtKey) > bestLen {
			best = wt
			bestLen = len(wtKey)
		}
	}
	return best
}

func isPathWithin(pathKey, ancestorKey string) bool {
	if pathKey == ancestorKey {
		return true
	}
	if ancestorKey == string(os.PathSeparator) {
		return strings.HasPrefix(pathKey, ancestorKey)
	}
	return strings.HasPrefix(pathKey, ancestorKey+string(os.PathSeparator))
}

func findProjectPointer(projects []api.Project, projectID string) *api.Project {
	if projectID == "" {
		return nil
	}
	for i := range projects {
		if projects[i].ID == projectID {
			copyProject := projects[i]
			return &copyProject
		}
	}
	return nil
}

func isExecutableScriptFile(path string, info os.FileInfo) bool {
	ext := strings.ToLower(filepath.Ext(path))
	switch ext {
	case ".command", ".sh", ".bash", ".zsh":
		return true
	}
	return info.Mode()&0o111 != 0
}
