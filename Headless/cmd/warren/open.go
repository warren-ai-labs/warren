package main

import (
	"errors"
	"fmt"
	"io"
	"net/url"
	"os/exec"
	"runtime"
	"strings"

	"github.com/abcdlsj/warren/Headless/internal/api"
)

// openExternalURL launches a warren:// deep link on macOS. Replaced in tests.
var openExternalURL = func(link string) error {
	openBin, err := exec.LookPath("open")
	if err != nil {
		return errors.New("macOS open utility not available")
	}
	cmd := exec.Command(openBin, link)
	cmd.Stdout = io.Discard
	cmd.Stderr = io.Discard
	return cmd.Run()
}

type openCommandResult struct {
	Workspace      api.Workspace `json:"workspace"`
	Project        *api.Project  `json:"project,omitempty"`
	Session        *api.Session  `json:"session,omitempty"`
	Created        bool          `json:"created"`
	ProjectCreated bool          `json:"projectCreated,omitempty"`
	TargetDir      string        `json:"targetDir"`
	FilePath       string        `json:"filePath,omitempty"`
	IsScript       bool          `json:"isScript,omitempty"`
	URL            string        `json:"url,omitempty"`
}

func openUsageText() string {
	return `Usage:
  warren open [PATH] [--new-tab] [--split right|down] [--cmd COMMAND] [--headless]

Open a local directory, Git repository, worktree, or script in Warren.

If PATH is omitted, the current working directory is opened.
  - Matches an existing Workspace when PATH is inside one.
  - Auto-registers a Git repository (and linked worktree) when PATH is inside Git.
  - Creates a standalone directory Workspace for non-Git folders.

Options:
  --new-tab              Open a new shell tab in the resolved Workspace
  --split right|down     Split the active pane horizontally (right) or vertically (down)
  --cmd COMMAND          Command to run in the newly opened shell tab or split
  --headless             Resolve via the Host daemon without focusing Warren.app
`
}

func normalizeSplitDirection(raw string) (string, error) {
	switch strings.ToLower(strings.TrimSpace(raw)) {
	case "":
		return "", nil
	case "right", "horizontal", "h":
		return "right", nil
	case "down", "vertical", "v":
		return "down", nil
	default:
		return "", fmt.Errorf("invalid --split value %q: expected right or down", raw)
	}
}

func buildWarrenOpenURL(absPath string, newTab bool, split, cmd string) string {
	query := url.Values{}
	query.Set("path", absPath)
	if newTab {
		query.Set("newTab", "1")
	}
	if split != "" {
		query.Set("split", split)
	}
	if cmd != "" {
		query.Set("cmd", cmd)
	}
	return "warren://open?" + query.Encode()
}

func openCommand(args []string) error {
	params := parseFlags(args, nil)
	if boolValue(params, "help") || boolValue(params, "h") {
		fmt.Print(openUsageText())
		return nil
	}
	pos := positionals(params)
	if len(pos) > 1 {
		return newUsageError("open accepts at most one PATH argument", openUsageText())
	}
	rawPath := "."
	if len(pos) == 1 {
		rawPath = pos[0]
	}
	absPath, err := absoluteProjectPath(rawPath)
	if err != nil {
		return err
	}

	newTab := boolValue(params, "new-tab")
	split, err := normalizeSplitDirection(stringValue(params, "split"))
	if err != nil {
		return newUsageError(err.Error(), openUsageText())
	}
	if newTab && split != "" {
		return newUsageError("--new-tab and --split cannot be combined", openUsageText())
	}
	cmd := strings.TrimSpace(stringValue(params, "cmd"))
	if cmd == "" {
		cmd = strings.TrimSpace(stringValue(params, "command"))
	}
	headless := boolValue(params, "headless")

	remoteTarget := endpointURL != "" || (endpointName != "" && endpointName != defaultEndpointName)
	useHeadless := headless || outputJSON || outputQuiet || remoteTarget || runtime.GOOS != "darwin"
	deepLink := buildWarrenOpenURL(absPath, newTab, split, cmd)

	if !useHeadless {
		if err := openExternalURL(deepLink); err == nil {
			return nil
		}
		// Fall back to direct Host resolution when Warren.app cannot be launched.
	}

	ctx, c, err := connect()
	if err != nil {
		return err
	}
	defer c.Close()

	var resolved api.WorkspaceResolvePathResult
	if err := c.Request(ctx, "workspace.resolvePath", map[string]any{
		"path": absPath,
	}, &resolved); err != nil {
		return err
	}

	result := openCommandResult{
		Workspace:      resolved.Workspace,
		Project:        resolved.Project,
		Created:        resolved.Created,
		ProjectCreated: resolved.ProjectCreated,
		TargetDir:      resolved.TargetDir,
		FilePath:       resolved.FilePath,
		IsScript:       resolved.IsScript,
		URL:            deepLink,
	}

	if newTab || split != "" || cmd != "" {
		sessionParams := map[string]any{
			"workspace": resolved.Workspace.ID,
			"kind":      "shell",
		}
		if cmd != "" {
			sessionParams["command"] = cmd
		}
		var createdSession api.Session
		if err := c.Request(ctx, "session.create", sessionParams, &createdSession); err != nil {
			return err
		}
		result.Session = &createdSession
	}

	if outputQuiet {
		if result.Session != nil {
			fmt.Println(result.Session.ID)
		} else {
			fmt.Println(result.Workspace.ID)
		}
		return nil
	}
	if outputJSON {
		return printValue(result)
	}
	if result.Session != nil {
		fmt.Printf("workspace %s (%s) -> session %s\n", result.Workspace.Name, result.Workspace.ID, result.Session.ID)
	} else {
		fmt.Printf("workspace %s (%s) [%s]\n", result.Workspace.Name, result.Workspace.ID, result.Workspace.Path)
	}
	return nil
}
