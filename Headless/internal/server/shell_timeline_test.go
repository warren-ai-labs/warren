package server

import (
	"context"
	"fmt"
	"strings"
	"testing"
	"time"

	"github.com/abcdlsj/warren/Headless/internal/api"
	"github.com/abcdlsj/warren/Headless/internal/output"
)

func TestShellTimelineParsesSplitChunksAndCapturesOutput(t *testing.T) {
	timeline := newShellTimeline()
	base := time.Date(2026, 12, 27, 8, 0, 0, 0, time.UTC)

	stream := "" +
		"\x1b]7;file://host/Users/dev/project\x07" +
		"\x1b]133;A\x1b\\" +
		"prompt% " +
		"\x1b]133;B\x1b\\" +
		"go test ./...\r\n" +
		"\x1b]133;C\x1b\\" +
		"\x1b[32mPASS\x1b[0m\r\n" +
		"progress 50%\rprogress 100%\r\n" +
		"ok  \tpkg/foo\t0.12s\r\n" +
		"\x1b]133;D;0\x1b\\" +
		"\x1b]133;A\x07" +
		"prompt% " +
		"\x1b]133;B\x07" +
		"swift test\r\n" +
		"\x1b]133;C\x07" +
		"\x1b[31merror: assertion failed\x1b[0m\r\n" +
		"\x1b]133;D;1\x07"

	// Feed 1 byte at a time to stress every escape-sequence split boundary.
	for i := 0; i < len(stream); i++ {
		timeline.observe([]byte{stream[i]}, base.Add(time.Duration(i)*10*time.Millisecond))
	}

	if !timeline.seen || !timeline.atPrompt {
		t.Fatalf("seen=%v atPrompt=%v; want true, true", timeline.seen, timeline.atPrompt)
	}
	if len(timeline.history) != 2 {
		t.Fatalf("history len = %d; want 2", len(timeline.history))
	}

	first := timeline.history[0]
	if first.command != "go test ./..." {
		t.Fatalf("first command = %q; want %q", first.command, "go test ./...")
	}
	if first.directory != "/Users/dev/project" {
		t.Fatalf("first directory = %q; want /Users/dev/project", first.directory)
	}
	if first.exitCode == nil || *first.exitCode != 0 {
		t.Fatalf("first exitCode = %v; want 0", first.exitCode)
	}
	if first.durationMs == nil || *first.durationMs <= 0 {
		t.Fatalf("first durationMs = %v; want > 0", first.durationMs)
	}
	wantFirstOut := "PASS\nprogress 100%\nok  \tpkg/foo\t0.12s"
	if got := sanitizeCommandOutput(first.rawOutput); got != wantFirstOut {
		t.Fatalf("first output = %q; want %q", got, wantFirstOut)
	}

	second := timeline.history[1]
	if second.command != "swift test" {
		t.Fatalf("second command = %q; want swift test", second.command)
	}
	if second.exitCode == nil || *second.exitCode != 1 {
		t.Fatalf("second exitCode = %v; want 1", second.exitCode)
	}
	if got := sanitizeCommandOutput(second.rawOutput); got != "error: assertion failed" {
		t.Fatalf("second output = %q; want %q", got, "error: assertion failed")
	}
}

func TestShellTimelineRingAndOutputTruncation(t *testing.T) {
	timeline := newShellTimeline()
	base := time.Date(2026, 12, 27, 8, 10, 0, 0, time.UTC)

	for i := 1; i <= shellTimelineMaxRecords+10; i++ {
		timeline.observe([]byte(fmt.Sprintf("\x1b]133;C;cmdline=cmd-%d\x07output-%d\n\x1b]133;D;0\x07", i, i)), base.Add(time.Duration(i)*time.Second))
	}
	if len(timeline.history) != shellTimelineMaxRecords {
		t.Fatalf("history len = %d; want %d", len(timeline.history), shellTimelineMaxRecords)
	}
	if timeline.history[0].command != "cmd-11" {
		t.Fatalf("oldest retained command = %q; want cmd-11", timeline.history[0].command)
	}

	// Verify output exceeding 64 KB retains the tail and sets OutputTruncated.
	bigHead := strings.Repeat("A", shellTimelineMaxOutputBytes)
	tail := "TAIL_FAILURE_LINE\n"
	timeline.observe([]byte("\x1b]133;C;cmdline=big-build\x07"+bigHead+tail+"\x1b]133;D;2\x07"), base.Add(time.Hour))
	latest := timeline.history[len(timeline.history)-1]
	if !latest.outputTruncated {
		t.Fatalf("expected outputTruncated=true")
	}
	out := sanitizeCommandOutput(latest.rawOutput)
	if !strings.HasSuffix(out, "TAIL_FAILURE_LINE") {
		t.Fatalf("truncated output did not retain tail: suffix=%q", out[max(0, len(out)-32):])
	}
}

func TestServiceShellCommandsAndRequirePromptGuard(t *testing.T) {
	svc := newTaskWorkspaceService(t)
	ctx := context.Background()

	ws, err := svc.CreateDirectoryWorkspace(t.TempDir(), "scratch", "", "")
	if err != nil {
		t.Fatalf("create directory workspace: %v", err)
	}
	sess, err := svc.CreateSession(ctx, ws.ID, "", "shell", "Shell", "")
	if err != nil {
		t.Fatalf("create session: %v", err)
	}
	outSess, err := svc.ensureOutput(ctx, sess)
	if err != nil {
		t.Fatalf("ensureOutput: %v", err)
	}
	if outSess.ring == nil {
		outSess.ring = output.NewRing(1, 64, 65536, 0)
	}

	// Start a running command (AtPrompt becomes false).
	svc.recordOutput(sess.ID, []byte("\x1b]133;A\x1b\\\x1b]133;B\x1b\\sleep 30\x1b]133;C\x1b\\working...\r\n"))

	// Roster should expose StartedAt and AtPrompt=false.
	roster := svc.Roster(ctx)
	var found *api.Session
	for i := range roster.Sessions {
		if roster.Sessions[i].ID == sess.ID {
			found = &roster.Sessions[i]
			break
		}
	}
	if found == nil || found.Shell == nil {
		t.Fatalf("expected session.Shell in roster, got %+v", found)
	}
	if found.Shell.AtPrompt {
		t.Fatalf("expected AtPrompt=false while command is running")
	}
	if found.Shell.StartedAt == nil {
		t.Fatalf("expected StartedAt to be populated while command is running")
	}
	if found.Shell.RunningCommand != "sleep 30" {
		t.Fatalf("RunningCommand = %q; want sleep 30", found.Shell.RunningCommand)
	}

	// RequirePrompt must refuse while running.
	err = svc.TypeSessionDraft(ctx, api.SessionDraftRequest{
		Session:       sess.ID,
		Text:          "echo unsafe",
		Submit:        true,
		RequirePrompt: true,
	})
	if err == nil || !strings.Contains(err.Error(), "busy") {
		t.Fatalf("expected busy error with RequirePrompt while running, got %v", err)
	}

	// Finish command with exit code 1.
	svc.recordOutput(sess.ID, []byte("boom: exit failure\r\n\x1b]133;D;1\x1b\\\x1b]133;A\x1b\\"))

	roster = svc.Roster(ctx)
	found = nil
	for i := range roster.Sessions {
		if roster.Sessions[i].ID == sess.ID {
			found = &roster.Sessions[i]
			break
		}
	}
	if found == nil || found.Shell == nil {
		t.Fatalf("expected session.Shell after completion")
	}
	if !found.Shell.AtPrompt {
		t.Fatalf("expected AtPrompt=true after 133;D")
	}
	if found.Shell.LastExitCode == nil || *found.Shell.LastExitCode != 1 {
		t.Fatalf("LastExitCode = %v; want 1", found.Shell.LastExitCode)
	}
	if found.Shell.LastDurationMs == nil {
		t.Fatalf("expected LastDurationMs after 133;D")
	}

	// List commands and fetch output slice.
	list, err := svc.ShellCommands(sess.ID, 10)
	if err != nil {
		t.Fatalf("ShellCommands: %v", err)
	}
	if len(list.Commands) != 1 || list.Commands[0].Command != "sleep 30" {
		t.Fatalf("unexpected commands list: %+v", list.Commands)
	}
	outRes, err := svc.ShellCommandOutput(sess.ID, "")
	if err != nil {
		t.Fatalf("ShellCommandOutput: %v", err)
	}
	if outRes.Record.ID != list.Commands[0].ID {
		t.Fatalf("output record id = %q; want %q", outRes.Record.ID, list.Commands[0].ID)
	}
	if outRes.Output != "working...\nboom: exit failure" {
		t.Fatalf("output = %q; want %q", outRes.Output, "working...\nboom: exit failure")
	}

	// RequirePrompt must now succeed when AtPrompt is true.
	if err := svc.TypeSessionDraft(ctx, api.SessionDraftRequest{
		Session:       sess.ID,
		Text:          "echo safe",
		Submit:        true,
		RequirePrompt: true,
	}); err != nil {
		t.Fatalf("expected RequirePrompt to succeed at prompt, got %v", err)
	}
}
