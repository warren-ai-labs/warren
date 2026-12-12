package agent

import (
	"bufio"
	"context"
	"database/sql"
	"encoding/json"
	"os"
	"path/filepath"
	"strings"
	"sync"
	"testing"
	"time"

	"github.com/abcdlsj/warren/Headless/internal/api"
)

func writeLines(t *testing.T, path string, lines ...string) {
	t.Helper()
	if err := os.MkdirAll(filepath.Dir(path), 0o755); err != nil {
		t.Fatal(err)
	}
	data := strings.Join(lines, "\n") + "\n"
	if err := os.WriteFile(path, []byte(data), 0o600); err != nil {
		t.Fatal(err)
	}
}

func appendLine(t *testing.T, path, line string) {
	t.Helper()
	file, err := os.OpenFile(path, os.O_APPEND|os.O_WRONLY, 0o600)
	if err != nil {
		t.Fatal(err)
	}
	defer file.Close()
	if _, err := file.WriteString(line + "\n"); err != nil {
		t.Fatal(err)
	}
}

func TestReadNewNormalizesCodexTranscript(t *testing.T) {
	path := filepath.Join(t.TempDir(), "rollout-test.jsonl")
	writeLines(t, path,
		`{"timestamp":"2026-08-16T10:00:00Z","type":"session_meta","payload":{"id":"thread-1","cwd":"/work"}}`,
		`{"timestamp":"2026-08-16T10:00:01Z","type":"response_item","payload":{"type":"message","role":"assistant","content":[{"type":"output_text","text":"Hello"}]}}`,
		`{"timestamp":"2026-08-16T10:00:02Z","type":"response_item","payload":{"type":"function_call","call_id":"call-1","name":"Bash","arguments":"{\"command\":\"ls\"}"}}`,
		`{"timestamp":"2026-08-16T10:00:03Z","type":"response_item","payload":{"type":"function_call_output","call_id":"call-1","output":"file.txt\n"}}`,
		`{"timestamp":"2026-08-16T10:00:04Z","type":"response_item","payload":{"type":"message","role":"user","content":[{"type":"input_text","text":"Do it"}]}}`,
	)

	events, next, err := readNew(path, 0, newParser("codex"))
	if err != nil {
		t.Fatal(err)
	}
	if next <= 0 {
		t.Fatalf("offset did not advance: %d", next)
	}
	var kinds []string
	for _, event := range events {
		kinds = append(kinds, event.Type)
	}
	if got, want := strings.Join(kinds, ","), "assistant,tool_call,tool_output,user"; got != want {
		t.Fatalf("event kinds = %q, want %q", got, want)
	}
	if events[0].Content != "Hello" || events[1].ToolName != "shell" || events[2].Output != "file.txt\n" {
		t.Fatalf("normalized events = %#v", events)
	}
}

func TestReadNewTrackedRestartsAfterAtomicReplacement(t *testing.T) {
	directory := t.TempDir()
	path := filepath.Join(directory, "session.jsonl")
	writeLines(t, path, `{"type":"user","uuid":"u1","message":{"role":"user","content":"old"}}`)
	parser := newParser("claude")
	first, offset, info, err := readNewTracked(path, 0, parser, nil)
	if err != nil || len(first) != 1 || info == nil {
		t.Fatalf("initial tracked read = events %v, offset %d, info %v, err %v", first, offset, info, err)
	}
	temporary := filepath.Join(directory, "session.new")
	writeLines(t, temporary, `{"type":"user","uuid":"u2","message":{"role":"user","content":"new content after replacement"}}`)
	if err := os.Rename(temporary, path); err != nil {
		t.Fatal(err)
	}
	second, next, replacementInfo, err := readNewTracked(path, offset, parser, info)
	if err != nil {
		t.Fatal(err)
	}
	if replacementInfo == nil || os.SameFile(info, replacementInfo) {
		t.Fatal("atomic replacement must expose a new file identity")
	}
	if next <= offset || len(second) != 1 || second[0].Content != "new content after replacement" {
		t.Fatalf("replacement read = events %v, offset %d (previous %d)", second, next, offset)
	}
}

func TestContentStringLimitBoundsBlockAssembly(t *testing.T) {
	large := strings.Repeat("x", maxEventContent*2)
	value, err := json.Marshal([]map[string]any{
		{"text": "prefix"},
		{"text": large},
		{"text": large},
	})
	if err != nil {
		t.Fatal(err)
	}

	got := contentStringLimit(value, 16)
	want := "prefix\n" + strings.Repeat("x", 9) + "…"
	if got != want {
		t.Fatalf("limited content = %q, want %q", got, want)
	}
}

func TestContentStringLimitKeepsFullReadAndNestedContent(t *testing.T) {
	value := json.RawMessage(`[{"text":"hello"},{"type":"image"},{"content":"nested content"}]`)
	if got, want := contentStringLimit(value, 0), "hello\n[image]\nnested content"; got != want {
		t.Fatalf("full content = %q, want %q", got, want)
	}
	if got, want := contentStringLimit(value, 8), "hello\n[i…"; got != want {
		t.Fatalf("limited content = %q, want %q", got, want)
	}
}

func TestTruncatePreservesRuneLimit(t *testing.T) {
	for _, test := range []struct {
		value string
		limit int
		want  string
	}{
		{value: "abcdef", limit: 3, want: "abc…"},
		{value: "ééé", limit: 2, want: "éé…"},
		{value: "éé", limit: 3, want: "éé"},
	} {
		if got := truncate(test.value, test.limit); got != test.want {
			t.Errorf("truncate(%q, %d) = %q, want %q", test.value, test.limit, got, test.want)
		}
	}
}

func TestCodexDeveloperAndInjectedContextCollapseToSystemInstructions(t *testing.T) {
	path := filepath.Join(t.TempDir(), "rollout-instructions.jsonl")
	writeLines(t, path,
		`{"timestamp":"2026-08-16T10:00:00Z","type":"response_item","payload":{"type":"message","role":"developer","content":[{"type":"input_text","text":"<permissions instructions> long policy"}]}}`,
		`{"timestamp":"2026-08-16T10:00:01Z","type":"response_item","payload":{"type":"message","role":"user","content":[{"type":"input_text","text":"<environment_context>\n  <cwd>/work</cwd>\n</environment_context>"}]}}`,
		`{"timestamp":"2026-08-16T10:00:02Z","type":"response_item","payload":{"type":"message","role":"user","content":[{"type":"input_text","text":"Real question"}]}}`,
	)
	events, _, err := readNew(path, 0, newParser("codex"))
	if err != nil {
		t.Fatal(err)
	}
	var kinds []string
	for _, event := range events {
		kinds = append(kinds, event.Type)
	}
	if got, want := strings.Join(kinds, ","), "system_instructions,system_instructions,user"; got != want {
		t.Fatalf("event kinds = %q, want %q", got, want)
	}
	if events[2].Content != "Real question" {
		t.Fatalf("last user content = %q", events[2].Content)
	}
}

func TestCodexWebSearchAndStreamingMessagesNormalize(t *testing.T) {
	path := filepath.Join(t.TempDir(), "rollout-web.jsonl")
	writeLines(t, path,
		`{"timestamp":"2026-08-16T10:00:00Z","type":"response_item","payload":{"type":"web_search_call","id":"call-1","status":"completed","action":{"type":"search","queries":["site:example.com codex"]}}}`,
		`{"timestamp":"2026-08-16T10:00:01Z","type":"response_item","payload":{"type":"web_search_call","id":"call-2","status":"failed","action":{"type":"open_page","url":"https://example.com/a"}}}`,
		`{"timestamp":"2026-08-16T10:00:02Z","type":"event_msg","payload":{"type":"agent_message","message":"Let me look at that file"}}`,
		`{"timestamp":"2026-08-16T10:00:03Z","type":"event_msg","payload":{"type":"agent_reasoning","text":"Checking read scope"}}`,
		`{"timestamp":"2026-08-16T10:00:04Z","type":"response_item","payload":{"type":"plan","id":"plan-1","content":[{"type":"output_text","text":"Proposed plan"}]}}`,
	)
	events, _, err := readNew(path, 0, newParser("codex"))
	if err != nil {
		t.Fatal(err)
	}
	var kinds []string
	for _, event := range events {
		kinds = append(kinds, event.Type)
	}
	if got, want := strings.Join(kinds, ","), "tool_call,tool_call,assistant,reasoning,plan"; got != want {
		t.Fatalf("event kinds = %q, want %q", got, want)
	}
	if events[0].ToolName != "web_search" || events[0].ToolStatus != "success" {
		t.Fatalf("web search success = %#v", events[0])
	}
	if events[1].ToolStatus != "error" {
		t.Fatalf("web search failure = %#v", events[1])
	}
	if events[2].Content != "Let me look at that file" || events[3].Content != "Checking read scope" {
		t.Fatalf("streaming events = %#v", events[2:4])
	}
	if events[4].ID != "plan-1" || events[4].Payload["planId"] != "plan-1" {
		t.Fatalf("plan identity = %#v", events[4])
	}
	if events[4].Content != "Proposed plan" || events[4].Payload["summary"] != "Proposed plan" {
		t.Fatalf("plan summary = %#v", events[4])
	}
	if events[4].Payload["state"] != "in_progress" {
		t.Fatalf("plan state = %#v", events[4].Payload["state"])
	}
}

func TestCodexPlanResponseItemNormalizesStructuredSteps(t *testing.T) {
	line := []byte(`{"timestamp":"2026-08-16T10:00:00Z","type":"response_item","payload":{"type":"plan","id":"plan-steps","plan":[{"step":"Inspect the stream","status":"in_progress"},{"step":"Render the card","status":"pending"}]}}`)
	events := newParser("codex").Parse(line)
	if len(events) != 1 || events[0].Type != "plan" {
		t.Fatalf("expected one plan event, got %#v", events)
	}
	items, ok := events[0].Payload["items"].([]map[string]any)
	if !ok || len(items) != 2 {
		t.Fatalf("plan items = %#v", events[0].Payload["items"])
	}
	if items[0]["label"] != "Inspect the stream" || items[0]["state"] != "in_progress" {
		t.Fatalf("first plan item = %#v", items[0])
	}
	if events[0].Payload["state"] != "in_progress" {
		t.Fatalf("plan state = %#v", events[0].Payload["state"])
	}
}

func TestCodexDeduplicatesTwinStreamingEvents(t *testing.T) {
	path := filepath.Join(t.TempDir(), "rollout-twin.jsonl")
	writeLines(t, path,
		`{"timestamp":"2026-08-16T10:00:00Z","type":"response_item","payload":{"type":"reasoning","content":[{"type":"reasoning","text":"Think once"}]}}`,
		`{"timestamp":"2026-08-16T10:00:01Z","type":"event_msg","payload":{"type":"agent_reasoning","text":"Think once"}}`,
		`{"timestamp":"2026-08-16T10:00:02Z","type":"response_item","payload":{"type":"message","role":"assistant","content":[{"type":"output_text","text":"Reply once"}]}}`,
		`{"timestamp":"2026-08-16T10:00:03Z","type":"event_msg","payload":{"type":"agent_message","message":"Reply once"}}`,
		`{"timestamp":"2026-08-16T10:00:04Z","type":"event_msg","payload":{"type":"token_count","info":{"last_token_usage":{"input_tokens":1,"output_tokens":2,"total_tokens":3}}}}`,
		`{"timestamp":"2026-08-16T10:00:05Z","type":"response_item","payload":{"type":"function_call","call_id":"call-1","name":"Bash","arguments":"{\"command\":\"ls\"}"}}`,
		`{"timestamp":"2026-08-16T10:00:06Z","type":"event_msg","payload":{"type":"token_count","info":{"last_token_usage":{"input_tokens":4,"output_tokens":5,"total_tokens":9}}}}`,
	)
	events, _, err := readNew(path, 0, newParser("codex"))
	if err != nil {
		t.Fatal(err)
	}
	var kinds []string
	for _, event := range events {
		kinds = append(kinds, event.Type)
	}
	// Reasoning and assistant appear once. Usage events stay in the stream;
	// the web client decides where to surface them.
	if got, want := strings.Join(kinds, ","), "reasoning,assistant,usage,tool_call,usage"; got != want {
		t.Fatalf("event kinds = %q, want %q", got, want)
	}
}

func TestCodexApprovedPrefixNoticeIsHidden(t *testing.T) {
	path := filepath.Join(t.TempDir(), "rollout-approved.jsonl")
	writeLines(t, path,
		`{"timestamp":"2026-08-16T10:00:00Z","type":"response_item","payload":{"type":"message","role":"developer","content":[{"type":"input_text","text":"Approved command prefix saved:\n- [\"glab\", \"mr\", \"view\"]"}]}}`,
		`{"timestamp":"2026-08-16T10:00:01Z","type":"response_item","payload":{"type":"message","role":"user","content":[{"type":"input_text","text":"Real user turn"}]}}`,
	)
	events, _, err := readNew(path, 0, newParser("codex"))
	if err != nil {
		t.Fatal(err)
	}
	if len(events) != 1 || events[0].Type != "user" {
		t.Fatalf("events = %#v, want only the real user turn", events)
	}
}

func TestClaudeHookAttachmentIsSuppressed(t *testing.T) {
	path := filepath.Join(t.TempDir(), "session-hooks.jsonl")
	writeLines(t, path,
		`{"type":"attachment","uuid":"a1","timestamp":"2026-08-16T10:00:00Z","attachment":{"type":"hook_success","hookName":"SessionStart:startup","hookEvent":"SessionStart","content":"","stdout":"done"}}`,
	)
	events, _, err := readNew(path, 0, newParser("claude"))
	if err != nil {
		t.Fatal(err)
	}
	if len(events) != 0 {
		t.Fatalf("hook attachment produced events = %#v, want none", events)
	}
}

func TestClaudeSkillListingStaysAsSystemInstructions(t *testing.T) {
	path := filepath.Join(t.TempDir(), "session-skill-listing.jsonl")
	writeLines(t, path,
		`{"type":"attachment","uuid":"a1","timestamp":"2026-08-16T10:00:00Z","attachment":{"type":"skill_listing","content":"- skill: demo"}}`,
	)
	events, _, err := readNew(path, 0, newParser("claude"))
	if err != nil {
		t.Fatal(err)
	}
	if len(events) != 1 || events[0].Type != "system_instructions" || events[0].Content != "- skill: demo" {
		t.Fatalf("skill listing = %#v", events)
	}
}

func TestReadNewNormalizesClaudeTranscript(t *testing.T) {
	path := filepath.Join(t.TempDir(), "session.jsonl")
	writeLines(t, path,
		`{"type":"summary","summary":"fixture","leafUuid":null}`,
		`{"type":"user","uuid":"u1","timestamp":"2026-08-16T10:00:00Z","message":{"role":"user","content":"Hello"}}`,
		`{"type":"assistant","uuid":"a1","timestamp":"2026-08-16T10:00:01Z","message":{"role":"assistant","content":[{"type":"text","text":"Hi"},{"type":"tool_use","id":"toolu_1","name":"Bash","input":{"command":"ls"}}]}}`,
	)

	events, _, err := readNew(path, 0, newParser("claude"))
	if err != nil {
		t.Fatal(err)
	}
	var kinds []string
	for _, event := range events {
		kinds = append(kinds, event.Type)
	}
	if got, want := strings.Join(kinds, ","), "user,assistant,tool_call"; got != want {
		t.Fatalf("event kinds = %q, want %q", got, want)
	}
	if events[0].Content != "Hello" || events[1].Content != "Hi" || events[2].ToolName != "shell" {
		t.Fatalf("normalized events = %#v", events)
	}
}

func TestWatcherTailsNewLines(t *testing.T) {
	path := filepath.Join(t.TempDir(), "rollout-live.jsonl")
	writeLines(t, path, `{"timestamp":"2026-08-16T10:00:00Z","type":"response_item","payload":{"type":"message","role":"assistant","content":[{"type":"output_text","text":"Hello"}]}}`)

	var mu sync.Mutex
	var seen []api.AgentEvent
	watcher := Start("session-1", "codex", path, func(events []api.AgentEvent, _ api.AgentStatus) {
		mu.Lock()
		seen = append(seen, events...)
		mu.Unlock()
	}, nil, nil)
	defer watcher.Close()

	deadline := time.Now().Add(3 * time.Second)
	for {
		mu.Lock()
		count := len(seen)
		mu.Unlock()
		if count >= 1 {
			break
		}
		if time.Now().After(deadline) {
			t.Fatalf("initial event never arrived")
		}
		time.Sleep(10 * time.Millisecond)
	}

	appendLine(t, path, `{"timestamp":"2026-08-16T10:00:01Z","type":"response_item","payload":{"type":"message","role":"user","content":[{"type":"input_text","text":"live"}]}}`)
	deadline = time.Now().Add(3 * time.Second)
	for {
		mu.Lock()
		count := len(seen)
		var contents []string
		var sequences []uint64
		for _, event := range seen {
			contents = append(contents, event.Content)
			sequences = append(sequences, event.Sequence)
		}
		mu.Unlock()
		if count >= 2 {
			if contents[1] != "live" {
				t.Fatalf("live event content = %q, want live", contents[1])
			}
			if sequences[0] != 1 || sequences[1] != 2 {
				t.Fatalf("event sequences = %d,%d, want 1,2", sequences[0], sequences[1])
			}
			return
		}
		if time.Now().After(deadline) {
			t.Fatalf("live event never arrived: %#v", contents)
		}
		time.Sleep(10 * time.Millisecond)
	}
}

func TestWatcherPreservesFastTurnBoundaries(t *testing.T) {
	path := filepath.Join(t.TempDir(), "rollout-fast-turn.jsonl")
	writeLines(t, path, `{"timestamp":"2026-08-16T10:00:00Z","type":"response_item","payload":{"type":"message","role":"assistant","content":[{"type":"output_text","text":"ready"}]}}`)

	type observedTurns struct {
		turns  []api.AgentTurn
		replay bool
	}
	turns := make(chan observedTurns, 2)
	initial := make(chan struct{}, 1)
	watcher := Start("session-1", "codex", path, func([]api.AgentEvent, api.AgentStatus) {
		initial <- struct{}{}
	}, nil, func(value []api.AgentTurn, replay bool) {
		turns <- observedTurns{turns: value, replay: replay}
	})
	defer watcher.Close()
	select {
	case <-initial:
	case <-time.After(3 * time.Second):
		t.Fatal("timed out waiting for initial transcript read")
	}

	file, err := os.OpenFile(path, os.O_APPEND|os.O_WRONLY, 0o600)
	if err != nil {
		t.Fatal(err)
	}
	_, err = file.WriteString(strings.Join([]string{
		`{"timestamp":"2026-08-16T10:00:01Z","type":"event_msg","payload":{"type":"task_started"}}`,
		`{"timestamp":"2026-08-16T10:00:02Z","type":"event_msg","payload":{"type":"task_complete"}}`,
	}, "\n") + "\n")
	closeErr := file.Close()
	if err != nil {
		t.Fatal(err)
	}
	if closeErr != nil {
		t.Fatal(closeErr)
	}

	select {
	case observed := <-turns:
		got := observed.turns
		if observed.replay || len(got) != 2 || got[0] != (api.AgentTurn{ID: 1, Status: api.AgentTurnStarted}) ||
			got[1] != (api.AgentTurn{ID: 1, Status: api.AgentTurnCompleted}) {
			t.Fatalf("turns = %#v, want fast turn boundaries", got)
		}
	case <-time.After(3 * time.Second):
		t.Fatal("timed out waiting for turn boundaries")
	}
}

func TestFinderPicksNewestMatchingCodex(t *testing.T) {
	root := filepath.Join(t.TempDir(), "sessions")
	older := filepath.Join(root, "2026", "08", "16", "rollout-old.jsonl")
	newer := filepath.Join(root, "2026", "08", "16", "rollout-new.jsonl")
	writeLines(t, older, `{"timestamp":"2026-08-16T10:00:00Z","type":"session_meta","payload":{"id":"old","cwd":"/work/warren"}}`)
	writeLines(t, newer, `{"timestamp":"2026-08-16T11:00:00Z","type":"session_meta","payload":{"id":"new","cwd":"/work/warren"}}`)
	writeLines(t, filepath.Join(root, "2026", "08", "16", "rollout-other.jsonl"),
		`{"timestamp":"2026-08-16T11:10:00Z","type":"session_meta","payload":{"id":"other","cwd":"/elsewhere"}}`)

	finder := DefaultFinder{CodexRoot: root}
	path, err := finder.Find(context.Background(), "codex", "/work/warren", time.Time{})
	if err != nil {
		t.Fatal(err)
	}
	if filepath.Base(path) != "rollout-new.jsonl" {
		t.Fatalf("finder picked %q, want rollout-new.jsonl", path)
	}
}

func TestHistoricalUsageTranscriptsListsAllProviderFiles(t *testing.T) {
	root := t.TempDir()
	codexPath := filepath.Join(root, "codex", "2026", "rollout-one.jsonl")
	claudePath := filepath.Join(root, "claude", "project", "session.jsonl")
	piPath := filepath.Join(root, "pi", "session", "2026_pi.jsonl")
	writeLines(t, codexPath, `{"timestamp":"2026-08-19T10:00:00Z","type":"session_meta","payload":{"cwd":"/work/codex"}}`)
	writeLines(t, claudePath, `{"type":"user","cwd":"/work/claude","message":{"content":"hi"}}`)
	writeLines(t, piPath, `{"type":"session","id":"pi-1","timestamp":"2026-08-19T10:00:00Z","cwd":"/work/pi"}`)

	transcripts, err := (DefaultFinder{
		CodexRoot:  filepath.Join(root, "codex"),
		ClaudeRoot: filepath.Join(root, "claude"),
		PiRoot:     filepath.Join(root, "pi"),
	}).HistoricalUsageTranscripts(context.Background())
	if err != nil {
		t.Fatal(err)
	}
	// Every provider that reports tokens has to be enumerable, because the
	// rebuild replaces exactly what this returns.
	if len(transcripts) != 3 {
		t.Fatalf("transcripts = %#v, want every measured provider's file", transcripts)
	}
	if transcripts[0].Provider != "claude" || transcripts[0].Path != claudePath || transcripts[0].WorkspacePath != "/work/claude" {
		t.Fatalf("claude transcript = %#v", transcripts[0])
	}
	if transcripts[1].Provider != "codex" || transcripts[1].Path != codexPath || transcripts[1].WorkspacePath != "/work/codex" {
		t.Fatalf("codex transcript = %#v", transcripts[1])
	}
	if transcripts[2].Provider != "pi" || transcripts[2].Path != piPath || transcripts[2].WorkspacePath != "/work/pi" {
		t.Fatalf("pi transcript = %#v", transcripts[2])
	}
}

func TestFindCodexFallsBackToProfileHomesOnlyOnAMiss(t *testing.T) {
	home := t.TempDir()
	sessions := filepath.Join(home, "sessions")
	primary := filepath.Join(sessions, "2026", "rollout-primary.jsonl")
	writeLines(t, primary, `{"timestamp":"2026-08-19T10:00:00Z","type":"session_meta","payload":{"cwd":"/work/primary"}}`)
	profile := filepath.Join(home, "profiles", "isolated", "sessions", "2026", "rollout-profile.jsonl")
	writeLines(t, profile, `{"timestamp":"2026-08-19T11:00:00Z","type":"session_meta","payload":{"cwd":"/work/profile"}}`)
	// Profile roots are resolved, so the transcript is named by its real path.
	// That is what the watcher tails and what the "already taken" check compares,
	// and it is stable per file, which is all those two require.
	profile = resolvedPath(profile)

	finder := DefaultFinder{CodexRoot: sessions}
	// A session under a profile-specific CODEX_HOME gets a live transcript, which
	// it previously never did: nothing outside the primary root was searched.
	found, err := finder.Find(context.Background(), "codex", "/work/profile", time.Time{})
	if err != nil {
		t.Fatal(err)
	}
	if found != profile {
		t.Fatalf("found = %q, want the isolated profile's rollout %q", found, profile)
	}
	// The primary root still answers on its own, so the common case never reaches
	// the profile scan.
	found, err = finder.Find(context.Background(), "codex", "/work/primary", time.Time{})
	if err != nil {
		t.Fatal(err)
	}
	if found != primary {
		t.Fatalf("found = %q, want the primary rollout %q", found, primary)
	}
	// An unrelated workspace must still adopt nothing rather than the newest file
	// from whichever home happened to be scanned last.
	found, err = finder.Find(context.Background(), "codex", "/work/elsewhere", time.Time{})
	if err != nil {
		t.Fatal(err)
	}
	if found != "" {
		t.Fatalf("found = %q, want no transcript for an unrelated workspace", found)
	}
}

func TestHistoricalUsageTranscriptsIncludesIsolatedCodexProfilesOnce(t *testing.T) {
	// The layout codex-alias produces: one CODEX_HOME per profile under
	// <home>/profiles/<name>, where a profile either links its sessions back to
	// the source home or keeps its own. Both shapes exist on a real machine, and
	// each fails differently -- the linked one by reading every rollout twice,
	// the isolated one by never reading it at all.
	home := t.TempDir()
	sessions := filepath.Join(home, "sessions")
	shared := filepath.Join(sessions, "2026", "rollout-shared.jsonl")
	writeLines(t, shared, `{"timestamp":"2026-08-19T10:00:00Z","type":"session_meta","payload":{"cwd":"/work/shared"}}`)

	own := filepath.Join(home, "profiles", "isolated", "sessions", "2026", "rollout-own.jsonl")
	writeLines(t, own, `{"timestamp":"2026-08-19T11:00:00Z","type":"session_meta","payload":{"cwd":"/work/isolated"}}`)

	linked := filepath.Join(home, "profiles", "linked")
	if err := os.MkdirAll(linked, 0o755); err != nil {
		t.Fatal(err)
	}
	if err := os.Symlink(sessions, filepath.Join(linked, "sessions")); err != nil {
		t.Fatal(err)
	}

	transcripts, err := (DefaultFinder{
		CodexRoot:  sessions,
		ClaudeRoot: filepath.Join(home, "absent-claude"),
		PiRoot:     filepath.Join(home, "absent-pi"),
	}).HistoricalUsageTranscripts(context.Background())
	if err != nil {
		t.Fatal(err)
	}
	if len(transcripts) != 2 {
		t.Fatalf("transcripts = %#v, want the shared rollout once and the isolated one", transcripts)
	}
	// Counting the shared rollout twice would inflate that profile's spend by
	// exactly 2x, and the durable call keys cannot help: they are what makes the
	// second read a no-op only if it reaches the same key, which it does -- so
	// the waste is a full extra pass over the tree, not a wrong number.
	paths := map[string]int{}
	for _, transcript := range transcripts {
		if transcript.Provider != "codex" {
			t.Fatalf("unexpected provider in %#v", transcript)
		}
		paths[filepath.Base(transcript.Path)]++
	}
	if paths["rollout-shared.jsonl"] != 1 {
		t.Errorf("shared rollout listed %d times, want once", paths["rollout-shared.jsonl"])
	}
	if paths["rollout-own.jsonl"] != 1 {
		t.Errorf("isolated profile rollout listed %d times, want once", paths["rollout-own.jsonl"])
	}
	for _, transcript := range transcripts {
		if filepath.Base(transcript.Path) == "rollout-own.jsonl" &&
			transcript.WorkspacePath != "/work/isolated" {
			t.Errorf("isolated transcript = %#v, want its own cwd for attribution", transcript)
		}
	}
}

func TestFinderMatchesCodexTranscriptEvenWhenFileIsLarge(t *testing.T) {
	root := filepath.Join(t.TempDir(), "sessions")
	path := filepath.Join(root, "2026", "08", "19", "rollout-large.jsonl")
	if err := os.MkdirAll(filepath.Dir(path), 0o755); err != nil {
		t.Fatal(err)
	}
	first := `{"timestamp":"2026-08-19T10:00:00Z","type":"session_meta","payload":{"id":"large","cwd":"/work/warren"}}` + "\n"
	data := append([]byte(first), []byte(strings.Repeat("x", 2*1024*1024))...)
	if err := os.WriteFile(path, data, 0o600); err != nil {
		t.Fatal(err)
	}
	found, err := (DefaultFinder{CodexRoot: root}).Find(context.Background(), "codex", "/work/warren", time.Time{})
	if err != nil {
		t.Fatal(err)
	}
	if found != path {
		t.Fatalf("finder picked %q, want %q", found, path)
	}
}

func TestFinderSkipsSymlinkTranscripts(t *testing.T) {
	root := filepath.Join(t.TempDir(), "sessions")
	outside := filepath.Join(t.TempDir(), "rollout-outside.jsonl")
	if err := os.WriteFile(outside, []byte(`{"timestamp":"2026-08-19T10:00:00Z","type":"session_meta","payload":{"cwd":"/work/warren"}}`+"\n"), 0o600); err != nil {
		t.Fatal(err)
	}
	link := filepath.Join(root, "rollout-link.jsonl")
	if err := os.MkdirAll(root, 0o755); err != nil {
		t.Fatal(err)
	}
	if err := os.Symlink(outside, link); err != nil {
		t.Skipf("symlinks unavailable: %v", err)
	}
	found, err := (DefaultFinder{CodexRoot: root}).Find(context.Background(), "codex", "/work/warren", time.Time{})
	if err != nil {
		t.Fatal(err)
	}
	if found != "" {
		t.Fatalf("finder adopted symlink transcript %q", found)
	}
}

func TestFinderIgnoresTranscriptsBeforeSessionStart(t *testing.T) {
	root := filepath.Join(t.TempDir(), "sessions")
	path := filepath.Join(root, "2026", "08", "16", "rollout-old.jsonl")
	writeLines(t, path, `{"timestamp":"2026-08-16T10:00:00Z","type":"session_meta","payload":{"id":"old","cwd":"/work/warren"}}`)
	finder := DefaultFinder{CodexRoot: root}
	future := time.Now().Add(time.Hour)
	found, err := finder.Find(context.Background(), "codex", "/work/warren", future)
	if err != nil {
		t.Fatal(err)
	}
	if found != "" {
		t.Fatalf("finder adopted a transcript older than the session: %q", found)
	}
}

func TestFinderMatchesClaudeCwd(t *testing.T) {
	root := filepath.Join(t.TempDir(), "projects")
	path := filepath.Join(root, "-work-warren", "session.jsonl")
	writeLines(t, path,
		`{"type":"summary","summary":"x","leafUuid":null}`,
		`{"type":"user","uuid":"u1","cwd":"/work/warren","message":{"role":"user","content":"hi"}}`,
	)

	finder := DefaultFinder{ClaudeRoot: root}
	found, err := finder.Find(context.Background(), "claude", "/work/warren", time.Time{})
	if err != nil {
		t.Fatal(err)
	}
	if found != path {
		t.Fatalf("finder picked %q, want %q", found, path)
	}
}

func TestCodexToolOutputAttributionAndStatus(t *testing.T) {
	path := filepath.Join(t.TempDir(), "rollout-tools.jsonl")
	writeLines(t, path,
		`{"timestamp":"2026-08-16T10:00:00Z","type":"response_item","payload":{"type":"function_call","call_id":"call-1","name":"Bash","arguments":"{\"command\":\"false\"}"}}`,
		`{"timestamp":"2026-08-16T10:00:01Z","type":"response_item","payload":{"type":"function_call_output","call_id":"call-1","output":"{\"output\":\"boom\",\"metadata\":{\"exit_code\":1,\"error\":\"command failed\"}}"}}`,
	)
	parser := newParser("codex")
	events, _, err := readNew(path, 0, parser)
	if err != nil {
		t.Fatal(err)
	}
	if len(events) != 2 {
		t.Fatalf("events = %#v, want 2", events)
	}
	call := events[0]
	output := events[1]
	if call.ToolName != "shell" || output.ToolName != "shell" || output.CallID != "call-1" {
		t.Fatalf("tool attribution = %#v / %#v", call, output)
	}
	if output.ToolStatus != "error" || output.Error != "command failed" || output.Output != "boom" {
		t.Fatalf("tool status = %#v", output)
	}
}

func TestCodexTokenUsageEvent(t *testing.T) {
	path := filepath.Join(t.TempDir(), "rollout-tokens.jsonl")
	writeLines(t, path,
		`{"timestamp":"2026-08-16T10:00:00Z","type":"turn_context","payload":{"model":"gpt-5","effort":"high"}}`,
		`{"timestamp":"2026-08-16T10:00:01Z","type":"event_msg","payload":{"type":"token_count","info":{"last_token_usage":{"input_tokens":10,"cached_input_tokens":4,"output_tokens":20,"reasoning_output_tokens":5,"total_tokens":30},"model_context_window":272000}}}`,
	)
	parser := newParser("codex")
	events, _, err := readNew(path, 0, parser)
	if err != nil {
		t.Fatal(err)
	}
	if len(events) != 2 {
		t.Fatalf("events = %#v, want config and usage events", events)
	}
	cfg := events[0]
	if cfg.Type != "config" || cfg.Payload["model"] != "gpt-5" || cfg.Payload["reasoningEffort"] != "high" {
		t.Fatalf("config event = %#v", cfg)
	}
	usage := events[1]
	if usage.Type != "usage" || usage.Model != "gpt-5" || usage.Usage == nil {
		t.Fatalf("usage event = %#v", usage)
	}
	if usage.Usage.InputTokens != 10 || usage.Usage.CacheReadInputTokens != 4 ||
		usage.Usage.OutputTokens != 20 || usage.Usage.ReasoningOutputTokens != 5 ||
		usage.Usage.TotalTokens != 30 {
		t.Fatalf("usage details = %#v", usage.Usage)
	}
}

func TestCodexDropsRepeatedTokenCountForOtherRateLimitLane(t *testing.T) {
	// Codex reports the same measurement once per rate-limit lane. The repeat is
	// the same billable call, so only the first may become a usage event.
	path := filepath.Join(t.TempDir(), "rollout-lanes.jsonl")
	usage := `{"input_tokens":240291,"cached_input_tokens":229120,"cache_write_input_tokens":0,"output_tokens":317,"reasoning_output_tokens":154,"total_tokens":240608}`
	writeLines(t, path,
		`{"timestamp":"2026-08-16T10:00:00Z","type":"turn_context","payload":{"model":"gpt-5","effort":"high"}}`,
		`{"timestamp":"2026-08-16T10:00:01Z","type":"event_msg","payload":{"type":"token_count","info":{"last_token_usage":`+usage+`,"total_token_usage":`+usage+`},"rate_limits":{"limit_id":"base_model_inference"}}}`,
		`{"timestamp":"2026-08-16T10:00:02Z","type":"event_msg","payload":{"type":"token_count","info":{"last_token_usage":`+usage+`,"total_token_usage":`+usage+`},"rate_limits":{"limit_id":"codex"}}}`,
	)
	events, _, err := readNew(path, 0, newParser("codex"))
	if err != nil {
		t.Fatal(err)
	}
	var usageEvents []api.AgentEvent
	for _, event := range events {
		if event.Type == "usage" {
			usageEvents = append(usageEvents, event)
		}
	}
	if len(usageEvents) != 1 {
		t.Fatalf("usage events = %d, want 1", len(usageEvents))
	}
	if usageEvents[0].Usage.InputTokens != 240291 {
		t.Fatalf("usage = %#v", usageEvents[0].Usage)
	}
}

func TestCodexKeepsDistinctTokenCounts(t *testing.T) {
	// Consecutive calls advance the cumulative counter, so their signatures
	// differ and both must be counted even when the per-call amounts match.
	path := filepath.Join(t.TempDir(), "rollout-distinct.jsonl")
	writeLines(t, path,
		`{"timestamp":"2026-08-16T10:00:00Z","type":"turn_context","payload":{"model":"gpt-5","effort":"high"}}`,
		`{"timestamp":"2026-08-16T10:00:01Z","type":"event_msg","payload":{"type":"token_count","info":{"last_token_usage":{"input_tokens":100,"output_tokens":10,"total_tokens":110},"total_token_usage":{"input_tokens":100,"output_tokens":10,"total_tokens":110}}}}`,
		`{"timestamp":"2026-08-16T10:00:02Z","type":"event_msg","payload":{"type":"token_count","info":{"last_token_usage":{"input_tokens":100,"output_tokens":10,"total_tokens":110},"total_token_usage":{"input_tokens":200,"output_tokens":20,"total_tokens":220}}}}`,
	)
	events, _, err := readNew(path, 0, newParser("codex"))
	if err != nil {
		t.Fatal(err)
	}
	counted := 0
	for _, event := range events {
		if event.Type == "usage" {
			counted++
		}
	}
	if counted != 2 {
		t.Fatalf("usage events = %d, want 2", counted)
	}
}

func TestCodexIgnoresTokenCountWithoutPerCallUsage(t *testing.T) {
	// total_token_usage is session-cumulative and resets mid-session, so it must
	// never be read as a per-call amount.
	path := filepath.Join(t.TempDir(), "rollout-total-only.jsonl")
	writeLines(t, path,
		`{"timestamp":"2026-08-16T10:00:00Z","type":"turn_context","payload":{"model":"gpt-5","effort":"high"}}`,
		`{"timestamp":"2026-08-16T10:00:01Z","type":"event_msg","payload":{"type":"token_count","info":{"total_token_usage":{"input_tokens":9999,"output_tokens":888,"total_tokens":10887}}}}`,
	)
	events, _, err := readNew(path, 0, newParser("codex"))
	if err != nil {
		t.Fatal(err)
	}
	for _, event := range events {
		if event.Type == "usage" {
			t.Fatalf("cumulative-only token_count must not become usage: %#v", event.Usage)
		}
	}
}

func TestCodexReadsCacheWriteTokens(t *testing.T) {
	// Codex spells cache creation cache_write_input_tokens. Missing it would let
	// those tokens price at the input rate instead of the higher cache rate.
	path := filepath.Join(t.TempDir(), "rollout-cache-write.jsonl")
	writeLines(t, path,
		`{"timestamp":"2026-08-16T10:00:00Z","type":"turn_context","payload":{"model":"gpt-5","effort":"high"}}`,
		`{"timestamp":"2026-08-16T10:00:01Z","type":"event_msg","payload":{"type":"token_count","info":{"last_token_usage":{"input_tokens":33410,"cached_input_tokens":22389,"cache_write_input_tokens":7623,"output_tokens":495,"reasoning_output_tokens":1,"total_tokens":33905}}}}`,
	)
	events, _, err := readNew(path, 0, newParser("codex"))
	if err != nil {
		t.Fatal(err)
	}
	for _, event := range events {
		if event.Type != "usage" {
			continue
		}
		if event.Usage.CacheCreationInputTokens != 7623 {
			t.Fatalf("cache creation = %d, want 7623", event.Usage.CacheCreationInputTokens)
		}
		return
	}
	t.Fatal("no usage event produced")
}

func TestClaudeToolResultErrorAndFiles(t *testing.T) {
	path := filepath.Join(t.TempDir(), "claude-tools.jsonl")
	writeLines(t, path,
		`{"type":"user","uuid":"u1","timestamp":"2026-08-16T10:00:00Z","isSidechain":false,"message":{"role":"user","content":[{"type":"tool_result","tool_use_id":"toolu_1","content":"cannot read file","is_error":true}]},"toolUseResult":{"filePath":"/work/warren/main.go","interrupted":false}}`,
	)
	parser := newParser("claude")
	events, _, err := readNew(path, 0, parser)
	if err != nil {
		t.Fatal(err)
	}
	if len(events) != 1 {
		t.Fatalf("events = %#v, want 1", events)
	}
	event := events[0]
	if event.Type != "tool_output" || event.CallID != "toolu_1" ||
		event.ToolStatus != "error" || event.Error != "cannot read file" ||
		len(event.Files) != 1 || event.Files[0] != "/work/warren/main.go" {
		t.Fatalf("tool result = %#v", event)
	}
}

func TestClaudeDeniedQuestionResolvesWithStringToolResult(t *testing.T) {
	// Claude serializes toolUseResult as an object for healthy results but as a
	// plain string when the user denies the request. Decoding that string into
	// the object shape used to fail the entire record, dropping the tool_result
	// and leaving the Question pending forever in every client.
	path := filepath.Join(t.TempDir(), "claude-denied-question.jsonl")
	writeLines(t, path,
		`{"type":"assistant","uuid":"a1","timestamp":"2026-08-16T10:00:00Z","isSidechain":false,"message":{"role":"assistant","content":[{"type":"tool_use","id":"toolu_ask","name":"AskUserQuestion","input":{"questions":[{"question":"Continue?","header":"Continue","options":[{"label":"Yes"},{"label":"No"}]}]}}]}}`,
		`{"type":"user","uuid":"u1","timestamp":"2026-08-16T10:00:05Z","isSidechain":false,"message":{"role":"user","content":[{"type":"tool_result","tool_use_id":"toolu_ask","content":"The user doesn't want to proceed with this tool use.","is_error":true}]},"toolUseResult":"Error: The user doesn't want to proceed with this tool use."}`,
	)
	parser := newParser("claude")
	events, _, err := readNew(path, 0, parser)
	if err != nil {
		t.Fatal(err)
	}
	if len(events) != 2 {
		t.Fatalf("events = %#v, want requested + resolved", events)
	}
	if events[0].Type != "question" || events[0].Payload["state"] != "pending" {
		t.Fatalf("requested = %#v", events[0])
	}
	resolved := events[1]
	if resolved.Type != "question" || resolved.ID != "toolu_ask" ||
		resolved.Payload["state"] != "cancelled" {
		t.Fatalf("resolved = %#v", resolved)
	}
}

func TestClaudeAssistantCarriesModelUsage(t *testing.T) {
	path := filepath.Join(t.TempDir(), "claude-assistant.jsonl")
	writeLines(t, path,
		`{"type":"assistant","uuid":"a1","timestamp":"2026-08-16T10:00:00Z","isSidechain":false,"message":{"id":"msg_1","model":"claude-opus-4-7","role":"assistant","content":[{"type":"text","text":"top-level reply"}],"stop_reason":"end_turn","usage":{"input_tokens":100,"output_tokens":50}}}`,
	)
	parser := newParser("claude")
	events, _, err := readNew(path, 0, parser)
	if err != nil {
		t.Fatal(err)
	}
	if len(events) != 1 {
		t.Fatalf("events = %#v, want 1", events)
	}
	event := events[0]
	if event.Type != "assistant" || event.Sidechain || event.Model != "claude-opus-4-7" ||
		event.StopReason != "end_turn" || event.Usage == nil ||
		event.Usage.InputTokens != 100 || event.Usage.OutputTokens != 50 {
		t.Fatalf("assistant event = %#v", event)
	}
}

func TestClaudeCountsMessageUsageOnceAcrossLines(t *testing.T) {
	// Claude splits one API response across a line per content block and repeats
	// the identical usage object on each. Only the first may carry the count, or
	// a single billable call is billed as many times as it has blocks.
	path := filepath.Join(t.TempDir(), "claude-split-response.jsonl")
	writeLines(t, path,
		`{"type":"assistant","uuid":"a1","timestamp":"2026-08-16T10:00:00Z","message":{"id":"msg_split","model":"claude-opus-5","role":"assistant","content":[{"type":"thinking","thinking":"weighing options"}],"usage":{"input_tokens":15739,"cache_creation_input_tokens":19484,"cache_read_input_tokens":0,"output_tokens":79}}}`,
		`{"type":"assistant","uuid":"a2","timestamp":"2026-08-16T10:00:01Z","message":{"id":"msg_split","model":"claude-opus-5","role":"assistant","content":[{"type":"tool_use","id":"call_1","name":"Read","input":{"file_path":"/tmp/x"}}],"usage":{"input_tokens":15739,"cache_creation_input_tokens":19484,"cache_read_input_tokens":0,"output_tokens":79}}}`,
	)
	events, _, err := readNew(path, 0, newParser("claude"))
	if err != nil {
		t.Fatal(err)
	}
	if len(events) != 2 {
		t.Fatalf("events = %d, want 2", len(events))
	}
	if events[0].Usage == nil || events[0].Usage.InputTokens != 15739 {
		t.Fatalf("first event must carry the usage: %#v", events[0].Usage)
	}
	if events[1].Usage != nil {
		t.Fatalf("repeat of msg_split must not carry usage again: %#v", events[1].Usage)
	}
}

func TestClaudeDropsThinkingWithoutText(t *testing.T) {
	// Claude Code writes thinking as a signature with an empty text. Such a
	// block has nothing to read and must not become a placeholder reasoning
	// row; the response's usage moves to the block that follows it.
	path := filepath.Join(t.TempDir(), "claude-empty-thinking.jsonl")
	writeLines(t, path,
		`{"type":"assistant","uuid":"a1","timestamp":"2026-08-16T10:00:00Z","message":{"id":"msg_sig","model":"claude-opus-5","role":"assistant","content":[{"type":"thinking","thinking":"","signature":"sig"}],"usage":{"input_tokens":120,"output_tokens":40}}}`,
		`{"type":"assistant","uuid":"a2","timestamp":"2026-08-16T10:00:01Z","message":{"id":"msg_sig","model":"claude-opus-5","role":"assistant","content":[{"type":"text","text":"done"}],"usage":{"input_tokens":120,"output_tokens":40}}}`,
	)
	events, _, err := readNew(path, 0, newParser("claude"))
	if err != nil {
		t.Fatal(err)
	}
	if len(events) != 1 || events[0].Type != "assistant" {
		t.Fatalf("events = %#v, want only the assistant text", events)
	}
	if events[0].Usage == nil || events[0].Usage.InputTokens != 120 {
		t.Fatalf("assistant event must carry the usage: %#v", events[0].Usage)
	}
}

func TestClaudeCountsUsageOncePerMultiBlockLine(t *testing.T) {
	// The same rule within one line: every block shares the response's usage.
	path := filepath.Join(t.TempDir(), "claude-multi-block.jsonl")
	writeLines(t, path,
		`{"type":"assistant","uuid":"a1","timestamp":"2026-08-16T10:00:00Z","message":{"id":"msg_multi","model":"claude-opus-5","role":"assistant","content":[{"type":"text","text":"reply"},{"type":"tool_use","id":"call_1","name":"Read","input":{"file_path":"/tmp/x"}}],"usage":{"input_tokens":200,"output_tokens":30}}}`,
	)
	events, _, err := readNew(path, 0, newParser("claude"))
	if err != nil {
		t.Fatal(err)
	}
	if len(events) != 2 {
		t.Fatalf("events = %d, want 2", len(events))
	}
	counted := 0
	for _, event := range events {
		if event.Usage != nil {
			counted++
		}
	}
	if counted != 1 {
		t.Fatalf("usage carried by %d of %d events, want exactly 1", counted, len(events))
	}
}

func TestClaudeDistinctMessagesEachCountUsage(t *testing.T) {
	// Dedupe must not suppress a genuine second call that happens to consume an
	// identical number of tokens.
	path := filepath.Join(t.TempDir(), "claude-distinct.jsonl")
	writeLines(t, path,
		`{"type":"assistant","uuid":"a1","timestamp":"2026-08-16T10:00:00Z","message":{"id":"msg_1","model":"claude-opus-5","role":"assistant","content":[{"type":"text","text":"first"}],"usage":{"input_tokens":100,"output_tokens":10}}}`,
		`{"type":"assistant","uuid":"a2","timestamp":"2026-08-16T10:00:01Z","message":{"id":"msg_2","model":"claude-opus-5","role":"assistant","content":[{"type":"text","text":"second"}],"usage":{"input_tokens":100,"output_tokens":10}}}`,
	)
	events, _, err := readNew(path, 0, newParser("claude"))
	if err != nil {
		t.Fatal(err)
	}
	if len(events) != 2 || events[0].Usage == nil || events[1].Usage == nil {
		t.Fatalf("both distinct messages must carry usage: %#v", events)
	}
}

func TestClaudeReleasesUsageWhenEveryBlockIsFiltered(t *testing.T) {
	// A line whose blocks all fail the emit filter produces no event, so the
	// count must stay claimable by the next line for that message instead of
	// disappearing with the dropped blocks.
	path := filepath.Join(t.TempDir(), "claude-empty-then-real.jsonl")
	writeLines(t, path,
		`{"type":"assistant","uuid":"a1","timestamp":"2026-08-16T10:00:00Z","message":{"id":"msg_late","model":"claude-opus-5","role":"assistant","content":[{"type":"text","text":""}],"usage":{"input_tokens":300,"output_tokens":40}}}`,
		`{"type":"assistant","uuid":"a2","timestamp":"2026-08-16T10:00:01Z","message":{"id":"msg_late","model":"claude-opus-5","role":"assistant","content":[{"type":"text","text":"actual reply"}],"usage":{"input_tokens":300,"output_tokens":40}}}`,
	)
	events, _, err := readNew(path, 0, newParser("claude"))
	if err != nil {
		t.Fatal(err)
	}
	if len(events) != 1 {
		t.Fatalf("events = %#v, want 1", events)
	}
	if events[0].Usage == nil || events[0].Usage.InputTokens != 300 {
		t.Fatalf("usage must survive the filtered line: %#v", events[0].Usage)
	}
}

func TestClaudeApiErrorBecomesErrorEvent(t *testing.T) {
	path := filepath.Join(t.TempDir(), "claude-error.jsonl")
	writeLines(t, path,
		`{"type":"system","subtype":"api_error","uuid":"s1","timestamp":"2026-08-16T10:00:00Z","content":"upstream timeout"}`,
	)
	parser := newParser("claude")
	events, _, err := readNew(path, 0, parser)
	if err != nil {
		t.Fatal(err)
	}
	if len(events) != 1 || events[0].Type != "error" || events[0].Error != "upstream timeout" {
		t.Fatalf("error event = %#v", events)
	}
}

func TestClaudeUserInterruptSetsStopReason(t *testing.T) {
	parser := newParser("claude")
	events := parser.parse([]byte(`{"type":"user","uuid":"u1","timestamp":"2026-08-16T10:00:00Z","isSidechain":false,"message":{"role":"user","content":[{"type":"text","text":"[Request interrupted by user]"}]}}`))
	if len(events) != 1 || events[0].Type != "system" || events[0].StopReason != "interrupted" {
		t.Fatalf("interrupt event = %#v, want Type=system StopReason=interrupted", events)
	}
	if got := parser.Activity(); got != api.AgentActivityReady {
		t.Fatalf("activity after Claude interrupt = %q, want ready", got)
	}
}

func TestCanonicalTurnAbortedMarkupBecomesInterruptedSystemEvent(t *testing.T) {
	parser := newParser("qoder")
	events := parser.parse([]byte(`{"type":"user","uuid":"u-abort","message":{"role":"user","content":"<turn_aborted>"}}`))
	if len(events) != 1 || events[0].Type != "system" || events[0].StopReason != "interrupted" {
		t.Fatalf("turn aborted event = %#v, want system interruption", events)
	}
	if got := parser.Activity(); got != api.AgentActivityReady {
		t.Fatalf("activity after turn aborted = %q, want ready", got)
	}
}

func TestCodexTaskCompleteErrorBecomesErrorEvent(t *testing.T) {
	parser := newParser("codex")
	parser.parse([]byte(`{"timestamp":"2026-08-16T10:00:00Z","type":"event_msg","payload":{"type":"task_started"}}`))
	events := parser.parse([]byte(`{"timestamp":"2026-08-16T10:00:01Z","type":"event_msg","payload":{"type":"task_complete","error":{"message":"unexpected status 403 Forbidden: quota exceeded","codex_error_info":"other"}}}`))
	if len(events) != 1 || events[0].Type != "error" ||
		events[0].Error != "unexpected status 403 Forbidden: quota exceeded" {
		t.Fatalf("error event = %#v", events)
	}
	if got := parser.Activity(); got != api.AgentActivityFailed {
		t.Fatalf("activity after 403 task_complete = %q, want failed", got)
	}
}

func TestCodexLegacyEventMsgErrorStaysFailedAfterTaskComplete(t *testing.T) {
	parser := newParser("codex")
	parser.parse([]byte(`{"timestamp":"2026-08-16T10:00:00Z","type":"event_msg","payload":{"type":"task_started"}}`))
	events := parser.parse([]byte(`{"timestamp":"2026-08-16T10:00:01Z","type":"event_msg","payload":{"type":"error","message":"unexpected status 502 Bad Gateway: nginx","codex_error_info":"other"}}`))
	if len(events) != 1 || events[0].Type != "error" {
		t.Fatalf("legacy error event = %#v", events)
	}
	if got := parser.Activity(); got != api.AgentActivityFailed {
		t.Fatalf("activity after legacy error = %q, want failed", got)
	}

	events = parser.parse([]byte(`{"timestamp":"2026-08-16T10:00:02Z","type":"event_msg","payload":{"type":"task_complete"}}`))
	if len(events) != 0 {
		t.Fatalf("task_complete after error emitted %#v, want none", events)
	}
	if got := parser.Activity(); got != api.AgentActivityFailed {
		t.Fatalf("activity after legacy task_complete = %q, want failed", got)
	}
}

func TestCodexNon200ErrorsAllFail(t *testing.T) {
	for _, message := range []string{
		"unexpected status 401 Unauthorized: no auth available",
		"unexpected status 403 Forbidden: insufficient balance",
		"unexpected status 404 Not Found: missing route",
		"unexpected status 413 Payload Too Large: request too big",
		"exceeded retry limit, last status: 429 Too Many Requests",
		"unexpected status 502 Bad Gateway: nginx",
		"unexpected status 503 Service Unavailable: backend down",
		"stream disconnected before completion: stream closed before response.completed",
	} {
		parser := newParser("codex")
		parser.parse([]byte(`{"timestamp":"2026-08-16T10:00:00Z","type":"event_msg","payload":{"type":"task_started"}}`))
		events := parser.parse([]byte(`{"timestamp":"2026-08-16T10:00:01Z","type":"event_msg","payload":{"type":"task_complete","error":{"message":"` + message + `","codex_error_info":"other"}}}`))
		if len(events) != 1 || events[0].Error != message {
			t.Fatalf("error event for %q = %#v", message, events)
		}
		if got := parser.Activity(); got != api.AgentActivityFailed {
			t.Fatalf("activity for %q = %q, want failed", message, got)
		}
	}
}

func TestCodexTurnAbortedAfterErrorReturnsReady(t *testing.T) {
	parser := newParser("codex")
	parser.parse([]byte(`{"timestamp":"2026-08-16T10:00:00Z","type":"event_msg","payload":{"type":"task_started"}}`))
	parser.parse([]byte(`{"timestamp":"2026-08-16T10:00:01Z","type":"event_msg","payload":{"type":"task_complete","error":{"message":"unexpected status 403 Forbidden: quota exceeded","codex_error_info":"other"}}}`))
	parser.parse([]byte(`{"timestamp":"2026-08-16T10:00:02Z","type":"event_msg","payload":{"type":"turn_aborted","reason":"interrupted"}}`))
	if got := parser.Activity(); got != api.AgentActivityReady {
		t.Fatalf("activity after Esc = %q, want ready", got)
	}

	parser.parse([]byte(`{"timestamp":"2026-08-16T10:00:03Z","type":"event_msg","payload":{"type":"task_started"}}`))
	parser.parse([]byte(`{"timestamp":"2026-08-16T10:00:04Z","type":"event_msg","payload":{"type":"task_complete"}}`))
	if got := parser.Activity(); got != api.AgentActivityReady {
		t.Fatalf("activity after next clean turn = %q, want ready", got)
	}
}

func TestCodexApplyPatchExtractsFiles(t *testing.T) {
	path := filepath.Join(t.TempDir(), "rollout-patch.jsonl")
	arguments := `{\"patch\":\"*** Add File: src/a.go\\n+package a\\n*** Update File: src/b.go\\n- old\\n+ new\"}`
	writeLines(t, path,
		`{"timestamp":"2026-08-16T10:00:00Z","type":"response_item","payload":{"type":"function_call","call_id":"call-1","name":"apply_patch","arguments":"`+arguments+`"}}`,
	)
	parser := newParser("codex")
	events, _, err := readNew(path, 0, parser)
	if err != nil {
		t.Fatal(err)
	}
	if len(events) != 1 || len(events[0].Files) != 2 ||
		events[0].Files[0] != "src/a.go" || events[0].Files[1] != "src/b.go" {
		t.Fatalf("patch files = %#v", events)
	}
}

func TestCodexCustomToolCallNormalizes(t *testing.T) {
	path := filepath.Join(t.TempDir(), "rollout-custom-tool.jsonl")
	patch := "*** Begin Patch\n*** Update File: src/a.go\n- old\n+ new\n*** Add File: src/b.go\n+package b"
	input, err := json.Marshal(patch)
	if err != nil {
		t.Fatal(err)
	}
	writeLines(t, path,
		`{"timestamp":"2026-08-16T10:00:00Z","type":"response_item","payload":{"type":"custom_tool_call","id":"item-1","call_id":"call-1","status":"completed","name":"apply_patch","input":`+string(input)+`}}`,
		`{"timestamp":"2026-08-16T10:00:01Z","type":"response_item","payload":{"type":"custom_tool_call_output","call_id":"call-1","output":"patched"}}`,
	)
	parser := newParser("codex")
	events, _, err := readNew(path, 0, parser)
	if err != nil {
		t.Fatal(err)
	}
	if len(events) != 2 {
		t.Fatalf("events = %#v, want tool_call and tool_output", events)
	}
	call := events[0]
	if call.Type != "tool_call" || call.ToolName != "apply_patch" ||
		call.CallID != "call-1" || call.ToolStatus != "success" {
		t.Fatalf("custom tool call = %#v", call)
	}
	inputMap, ok := call.ToolInput.(map[string]any)
	if !ok || inputMap["patch"] != patch {
		t.Fatalf("custom tool input = %#v, want patch map", call.ToolInput)
	}
	if len(call.Files) != 2 || call.Files[0] != "src/a.go" || call.Files[1] != "src/b.go" {
		t.Fatalf("custom tool files = %#v", call.Files)
	}
	output := events[1]
	if output.Type != "tool_output" || output.CallID != "call-1" ||
		output.ToolName != "apply_patch" || output.Output != "patched" {
		t.Fatalf("custom tool output = %#v", output)
	}
}

func TestClaudeEditToolCarriesFilePath(t *testing.T) {
	path := filepath.Join(t.TempDir(), "claude-edit.jsonl")
	writeLines(t, path,
		`{"type":"assistant","uuid":"a1","timestamp":"2026-08-16T10:00:00Z","message":{"role":"assistant","content":[{"type":"tool_use","id":"toolu_1","name":"Edit","input":{"file_path":"/work/warren/main.go","old_string":"a","new_string":"b"}}]}}`,
	)
	parser := newParser("claude")
	events, _, err := readNew(path, 0, parser)
	if err != nil {
		t.Fatal(err)
	}
	if len(events) != 1 || len(events[0].Files) != 1 || events[0].Files[0] != "/work/warren/main.go" {
		t.Fatalf("edit files = %#v", events)
	}
}

func TestCanonicalToolName(t *testing.T) {
	cases := []struct {
		provider string
		raw      string
		want     string
	}{
		{"claude", "Bash", "shell"},
		{"claude", "Read", "read"},
		{"claude", "Edit", "edit"},
		{"claude", "Write", "write"},
		{"claude", "Grep", "grep"},
		{"claude", "Glob", "glob"},
		{"claude", "WebSearch", "web_search"},
		{"claude", "WebFetch", "fetch"},
		{"claude", "Task", "subagent"},
		{"claude", "AskUserQuestion", "ask_user_question"},
		{"claude", "PermissionRequest", "permission_request"},
		{"codex", "local_shell_call", "shell"},
		{"codex", "exec", "shell"},
		{"codex", "web_search_call", "web_search"},
		{"codex", "apply_patch", "apply_patch"},
		{"codex", "read_file", "read"},
		{"antigravity", "run_command", "shell"},
		{"antigravity", "replace_file_content", "edit"},
		{"opencode", "bash", "shell"},
		{"opencode", "edit", "edit"},
		{"opencode", "task", "subagent"},
		{"opencode", "web_search", "web_search"},
		// unknown names are passed through lowercased
		{"claude", "SomeUnknownTool", "someunknowntool"},
		{"codex", "CustomFutureTool", "customfuturetool"},
		// empty / whitespace
		{"claude", "", ""},
		{"claude", "   ", ""},
	}
	for _, test := range cases {
		if got := canonicalToolName(test.provider, test.raw); got != test.want {
			t.Errorf("canonicalToolName(%q, %q) = %q, want %q", test.provider, test.raw, got, test.want)
		}
	}
}

func TestEventIsRenderable(t *testing.T) {
	cases := []struct {
		name  string
		event api.AgentEvent
		want  bool
	}{
		{"empty", api.AgentEvent{}, false},
		{"system with content", api.AgentEvent{Type: "system", Content: "hello"}, true},
		{"tool output with output", api.AgentEvent{Type: "tool_output", Output: "result"}, true},
		{"error with error", api.AgentEvent{Type: "error", Error: "boom"}, true},
		{"usage with payload", api.AgentEvent{Type: "usage", Usage: &api.AgentUsage{InputTokens: 1}}, true},
		{"tool call with input", api.AgentEvent{Type: "tool_call", ToolName: "shell", ToolInput: map[string]any{"cmd": "ls"}}, true},
		{"tool call with name only", api.AgentEvent{Type: "tool_call", ToolName: "shell"}, true},
		{"tool output bare", api.AgentEvent{Type: "tool_output"}, true},
		{"canonical tool started bare", api.AgentEvent{Type: "tool_started"}, true},
		{"canonical tool failed bare", api.AgentEvent{Type: "tool_failed"}, true},
		{"question structured", api.AgentEvent{Type: "question", Payload: map[string]any{"x": 1}}, true},
		{"compaction bare", api.AgentEvent{Type: "compaction"}, true},
		{"subagent bare", api.AgentEvent{Type: "subagent"}, true},
		{"attachment with content", api.AgentEvent{Type: "attachment", Content: "x"}, true},
		{"attachment empty", api.AgentEvent{Type: "attachment"}, false},
		{"system_instructions bare", api.AgentEvent{Type: "system_instructions"}, false},
		{"unknown bare", api.AgentEvent{Type: "unknown"}, false},
		{"whitespace only", api.AgentEvent{Type: "system", Content: "   \n\t  "}, false},
	}
	for _, test := range cases {
		if got := eventIsRenderable(test.event); got != test.want {
			t.Errorf("%s: eventIsRenderable(%#v) = %v, want %v", test.name, test.event, got, test.want)
		}
	}
}

func TestClaudeEmptyAttachmentIsSuppressed(t *testing.T) {
	path := filepath.Join(t.TempDir(), "claude-empty-attach.jsonl")
	writeLines(t, path,
		`{"type":"attachment","uuid":"a1","timestamp":"2026-08-16T10:00:00Z","attachment":{"type":"file","content":""}}`,
		`{"type":"attachment","uuid":"a2","timestamp":"2026-08-16T10:00:01Z","attachment":{"type":"file","content":"   "}}`,
	)
	events, _, err := readNew(path, 0, newParser("claude"))
	if err != nil {
		t.Fatal(err)
	}
	if len(events) != 0 {
		t.Fatalf("empty attachments produced events = %#v, want none", events)
	}
}

func TestClaudeNonEmptyAttachmentPreserved(t *testing.T) {
	path := filepath.Join(t.TempDir(), "claude-attach.jsonl")
	writeLines(t, path,
		`{"type":"attachment","uuid":"a1","timestamp":"2026-08-16T10:00:00Z","attachment":{"type":"file","content":"aGVsbG8gd29ybGQ="}}`,
	)
	events, _, err := readNew(path, 0, newParser("claude"))
	if err != nil {
		t.Fatal(err)
	}
	if len(events) != 1 || events[0].Type != "attachment" || events[0].Content != "aGVsbG8gd29ybGQ=" {
		t.Fatalf("attachment = %#v", events)
	}
}

func TestClaudeToolOutputCarriesToolName(t *testing.T) {
	// Claude tool_result blocks don't carry the originating tool name. The
	// parser must look it up via the assistant tool_use block's callID so a
	// standalone tool_output card (one whose activity group has flushed) can
	// still display "Shell" rather than "Tool".
	parser := newParser("claude")
	parser.parse([]byte(`{"type":"assistant","uuid":"a1","timestamp":"2026-08-16T10:00:00Z","message":{"role":"assistant","content":[{"type":"tool_use","id":"toolu_1","name":"Bash","input":{"command":"ls"}}]}}`))
	events := parser.parse([]byte(`{"type":"user","uuid":"u1","timestamp":"2026-08-16T10:00:01Z","message":{"role":"user","content":[{"type":"tool_result","tool_use_id":"toolu_1","content":"file.txt"}]}}`))
	if len(events) != 1 || events[0].Type != "tool_output" || events[0].ToolName != "shell" {
		t.Fatalf("tool output = %#v, want ToolName=shell", events)
	}
}

func TestCodexCompactedEventPromotedToCompaction(t *testing.T) {
	parser := newParser("codex")
	events := parser.parse([]byte(`{"timestamp":"2026-08-16T10:00:00Z","type":"compacted","payload":{}}`))
	if len(events) != 1 || events[0].Type != "compaction" {
		t.Fatalf("compacted event = %#v, want Type=compaction", events)
	}
}

func TestCodexCompactionPreservesSummaryForCollapsedClients(t *testing.T) {
	parser := newParser("codex")
	events := parser.parse([]byte(`{"timestamp":"2026-08-16T10:00:00Z","type":"compacted","payload":{"compaction_id":"cmp-1","summary":"Keep this context summary"}}`))
	if len(events) != 1 || events[0].Type != "compaction" {
		t.Fatalf("compacted event = %#v, want one compaction event", events)
	}
	if got := events[0].Payload["compactionId"]; got != "cmp-1" {
		t.Fatalf("compaction id = %v, want cmp-1", got)
	}
	if got := events[0].Payload["summary"]; got != "Keep this context summary" {
		t.Fatalf("summary = %v, want preserved provider summary", got)
	}

	messageEvents := parser.parse([]byte(`{"timestamp":"2026-08-16T10:00:01Z","type":"response_item","payload":{"type":"message","id":"m-1","role":"user","content":[{"type":"input_text","text":"# Resuming from a compaction\n\nRestored context details"}]}}`))
	if len(messageEvents) != 1 || messageEvents[0].Type != "compaction" {
		t.Fatalf("message compaction = %#v, want one compaction event", messageEvents)
	}
	if got := messageEvents[0].Payload["summary"]; got != "# Resuming from a compaction\n\nRestored context details" {
		t.Fatalf("message summary = %v, want original context summary", got)
	}
}

func TestCanonicalCompactionPreservesInjectedSummary(t *testing.T) {
	event := api.AgentEvent{
		Provider: "unknown",
		ID:       "cmp-legacy",
		Type:     "user",
		Role:     "user",
		Content:  "<CONTEXT_SUMMARY>\nKeep this context\n</CONTEXT_SUMMARY>",
	}
	events := (&baseParser{}).observe([]api.AgentEvent{event})
	if len(events) != 1 || events[0].Type != "compaction" {
		t.Fatalf("canonical compaction = %#v", events)
	}
	if got := events[0].Payload["summary"]; got != "Keep this context" {
		t.Fatalf("summary = %v, want wrapper-free context", got)
	}
}

func TestClaudeMarkupIsSystemInstructions(t *testing.T) {
	parser := newParser("claude")
	events := parser.parse([]byte(`{"type":"user","uuid":"markup-1","message":{"role":"user","content":[{"type":"text","text":"<system-reminder>Use the project rules</system-reminder>"}]}}`))
	if len(events) != 1 || events[0].Type != "system_instructions" || events[0].Role != "system" {
		t.Fatalf("markup event = %#v, want system_instructions", events)
	}
}

func TestClaudeAskUserQuestionProjectsToRFC0010Question(t *testing.T) {
	parser := newParser("claude")
	events := parser.parse([]byte(`{"type":"assistant","uuid":"a1","timestamp":"2026-08-16T10:00:00Z","message":{"role":"assistant","content":[{"type":"tool_use","id":"toolu_q1","name":"AskUserQuestion","input":{"questions":[{"question":"Which database?","header":"DB","options":[{"label":"Postgres","description":"sql"},{"label":"MySQL","description":"sql too"}],"multiSelect":false}]}}]}}`))
	if len(events) != 1 || events[0].Type != "question" {
		t.Fatalf("events = %#v, want single question event", events)
	}
	if events[0].Payload == nil {
		t.Fatal("question event has no payload")
	}
	if events[0].Payload["requestId"] != "toolu_q1" {
		t.Errorf("requestId = %v, want toolu_q1", events[0].Payload["requestId"])
	}
	if events[0].Payload["title"] != "Question" {
		t.Errorf("title = %v, want Question", events[0].Payload["title"])
	}
	if events[0].Payload["state"] != "pending" {
		t.Errorf("state = %v, want pending", events[0].Payload["state"])
	}
	if events[0].Payload["questions"] == nil {
		t.Error("payload.questions missing")
	}
	if questions, ok := events[0].Payload["questions"].([]any); !ok || len(questions) != 1 {
		t.Fatalf("payload.questions = %v, want exactly one question", events[0].Payload["questions"])
	} else {
		q0, ok := questions[0].(map[string]any)
		if !ok {
			t.Fatalf("payload.questions[0] is not an object: %T", questions[0])
		}
		if q0["id"] != "q0" {
			t.Errorf("questions[0].id = %v, want q0", q0["id"])
		}
		if q0["prompt"] != "Which database?" {
			t.Errorf("questions[0].prompt = %v, want Which database?", q0["prompt"])
		}
		if q0["selection"] != "single" {
			t.Errorf("questions[0].selection = %v, want single", q0["selection"])
		}
		options, ok := q0["options"].([]any)
		if !ok || len(options) != 2 {
			t.Fatalf("questions[0].options = %v, want two options", q0["options"])
		}
		first, ok := options[0].(map[string]any)
		if !ok {
			t.Fatalf("options[0] is not an object: %T", options[0])
		}
		if first["id"] != "Postgres" || first["label"] != "Postgres" || first["description"] != "sql" {
			t.Errorf("options[0] = %v, want id/label Postgres and description sql", first)
		}
	}
}

func TestClaudeAskUserQuestionMultiSelect(t *testing.T) {
	parser := newParser("claude")
	events := parser.parse([]byte(`{"type":"assistant","uuid":"a1","timestamp":"2026-08-16T10:00:00Z","message":{"role":"assistant","content":[{"type":"tool_use","id":"toolu_q2","name":"AskUserQuestion","input":{"questions":[{"question":"Pick many","options":[{"label":"A"},{"label":"B"}],"multiSelect":true}]}}]}}`))
	if len(events) != 1 || events[0].Type != "question" {
		t.Fatalf("events = %#v, want single question event", events)
	}
	questions, ok := events[0].Payload["questions"].([]any)
	if !ok || len(questions) != 1 {
		t.Fatalf("payload.questions = %v, want one question", events[0].Payload["questions"])
	}
	q0, ok := questions[0].(map[string]any)
	if !ok {
		t.Fatalf("questions[0] is not an object: %T", questions[0])
	}
	if q0["selection"] != "multiple" {
		t.Errorf("selection = %v, want multiple", q0["selection"])
	}
	if q0["prompt"] != "Pick many" {
		t.Errorf("prompt = %v, want Pick many", q0["prompt"])
	}
}

func TestClaudePermissionRequestProjectsToRFC0010Permission(t *testing.T) {
	parser := newParser("claude")
	events := parser.parse([]byte(`{"type":"assistant","uuid":"a1","timestamp":"2026-08-16T10:00:00Z","message":{"role":"assistant","content":[{"type":"tool_use","id":"toolu_p1","name":"PermissionRequest","input":{"tool":"Bash","behavior":"allow","updated_input":{"command":"ls"}}}]}}`))
	if len(events) != 1 || events[0].Type != "permission" {
		t.Fatalf("events = %#v, want single permission event", events)
	}
	if events[0].Payload == nil {
		t.Fatal("permission event has no payload")
	}
	if events[0].Payload["requestId"] != "toolu_p1" {
		t.Errorf("requestId = %v, want toolu_p1", events[0].Payload["requestId"])
	}
	if events[0].Payload["action"] != "Bash" {
		t.Errorf("action = %v, want Bash", events[0].Payload["action"])
	}
	if events[0].Payload["description"] != "Claude requests permission to run Bash" {
		t.Errorf("description = %v, want a sanitized tool summary", events[0].Payload["description"])
	}
	options, ok := events[0].Payload["options"].([]any)
	if !ok || len(options) == 0 {
		t.Fatalf("payload.options = %v, want decision options", events[0].Payload["options"])
	}
	if first, ok := options[0].(map[string]any); !ok || first["id"] != "allow" {
		t.Errorf("options[0] = %v, want allow decision", options[0])
	}
	if events[0].Payload["state"] != "pending" {
		t.Errorf("state = %v, want pending", events[0].Payload["state"])
	}
}

func TestClaudePermissionModeDoesNotBecomePermissionInteraction(t *testing.T) {
	parser := newParser("claude")
	events := parser.parse([]byte(`{"type":"permission-mode","permissionMode":"bypassPermissions","sessionId":"claude-1"}`))
	if len(events) != 0 {
		t.Fatalf("permission-mode events = %#v, want no interaction", events)
	}
}

func TestClaudeQuestionResolvesOnAnswer(t *testing.T) {
	parser := newParser("claude")
	pending := parser.parse([]byte(`{"type":"assistant","uuid":"a1","timestamp":"2026-08-16T10:00:00Z","message":{"role":"assistant","content":[{"type":"tool_use","id":"toolu_q1","name":"AskUserQuestion","input":{"questions":[{"question":"Which database?","options":[{"label":"Postgres"}]}]}}]}}`))
	if len(pending) != 1 || pending[0].Type != "question" || pending[0].Payload["state"] != "pending" {
		t.Fatalf("pending = %#v, want single pending question", pending)
	}
	resolved := parser.parse([]byte(`{"type":"user","uuid":"u1","timestamp":"2026-08-16T10:00:01Z","message":{"role":"user","content":[{"type":"tool_result","tool_use_id":"toolu_q1","content":"Postgres"}]}}`))
	if len(resolved) != 1 || resolved[0].Type != "question" {
		t.Fatalf("resolved = %#v, want single resolved question", resolved)
	}
	if resolved[0].ID != "toolu_q1" {
		t.Errorf("resolved id = %v, want toolu_q1", resolved[0].ID)
	}
	if resolved[0].Payload["state"] != "resolved" {
		t.Errorf("resolved state = %v, want resolved", resolved[0].Payload["state"])
	}
	if resolved[0].Payload["requestId"] != "toolu_q1" {
		t.Errorf("resolved requestId = %v, want toolu_q1", resolved[0].Payload["requestId"])
	}
}

func TestClaudePermissionRejectedOnError(t *testing.T) {
	parser := newParser("claude")
	parser.parse([]byte(`{"type":"assistant","uuid":"a1","timestamp":"2026-08-16T10:00:00Z","message":{"role":"assistant","content":[{"type":"tool_use","id":"toolu_p1","name":"PermissionRequest","input":{"tool":"Bash","behavior":"allow"}}]}}`))
	events := parser.parse([]byte(`{"type":"user","uuid":"u1","timestamp":"2026-08-16T10:00:01Z","message":{"role":"user","content":[{"type":"tool_result","tool_use_id":"toolu_p1","content":"denied","is_error":true}]}}`))
	if len(events) != 1 || events[0].Type != "permission" {
		t.Fatalf("events = %#v, want single permission event", events)
	}
	if events[0].Payload["state"] != "cancelled" {
		t.Errorf("state = %v, want cancelled", events[0].Payload["state"])
	}
}

func TestClaudeTodoWriteProjectsToTodo(t *testing.T) {
	parser := newParser("claude")
	events := parser.parse([]byte(`{"type":"assistant","uuid":"a1","timestamp":"2026-08-16T10:00:00Z","message":{"role":"assistant","content":[{"type":"tool_use","id":"toolu_t1","name":"TodoWrite","input":{"todos":[{"content":"Investigate","status":"in_progress","activeForm":"Investigating"},{"content":"Fix","status":"pending","activeForm":"Fixing"}]}}]}}`))
	if len(events) != 1 || events[0].Type != "todo" {
		t.Fatalf("events = %#v, want single todo event", events)
	}
	if events[0].ID != "claude-todos" {
		t.Errorf("id = %v, want claude-todos", events[0].ID)
	}
	if events[0].Payload["todoId"] != "claude-todos" {
		t.Errorf("todoId = %v, want claude-todos", events[0].Payload["todoId"])
	}
	if events[0].Payload["state"] != "in_progress" {
		t.Errorf("state = %v, want in_progress", events[0].Payload["state"])
	}
	items, ok := events[0].Payload["items"].([]any)
	if !ok || len(items) != 2 {
		t.Fatalf("items = %v, want two items", events[0].Payload["items"])
	}
	first, ok := items[0].(map[string]any)
	if !ok {
		t.Fatalf("items[0] is not an object: %T", items[0])
	}
	if first["label"] != "Investigate" || first["state"] != "in_progress" {
		t.Errorf("items[0] = %v, want label Investigate state in_progress", first)
	}
}

func TestClaudeTodoWriteToolResultIsSuppressed(t *testing.T) {
	parser := newParser("claude")
	parser.parse([]byte(`{"type":"assistant","uuid":"a1","timestamp":"2026-08-16T10:00:00Z","message":{"role":"assistant","content":[{"type":"tool_use","id":"toolu_t1","name":"TodoWrite","input":{"todos":[{"content":"Investigate","status":"in_progress"}]}}]}}`))
	events := parser.parse([]byte(`{"type":"user","uuid":"u1","timestamp":"2026-08-16T10:00:01Z","message":{"role":"user","content":[{"type":"tool_result","tool_use_id":"toolu_t1","content":"success"}]}}`))
	if len(events) != 0 {
		t.Fatalf("events = %#v, want no events for TodoWrite result", events)
	}
}

func TestStructuredPlanAliasesNormalizeForNonCodexProviders(t *testing.T) {
	line := []byte(`{"type":"plan.updated","id":"plan-claude","status":"running","content":[{"type":"output_text","text":"Inspect and render"}],"steps":[{"step":"Inspect parser","status":"done"},{"task":"Render card","done":false}]}`)
	for _, provider := range []string{"claude", "pi", "qoder"} {
		events := newParser(provider).Parse(line)
		if len(events) != 1 || events[0].Type != "plan" {
			t.Fatalf("%s plan events = %#v, want one plan", provider, events)
		}
		event := events[0]
		if event.ID != "plan-claude" || event.Payload["planId"] != "plan-claude" {
			t.Fatalf("%s plan identity = %#v", provider, event)
		}
		if event.Content != "Inspect and render" || event.Payload["summary"] != "Inspect and render" {
			t.Fatalf("%s plan summary = %#v", provider, event)
		}
		items, ok := event.Payload["items"].([]map[string]any)
		if !ok || len(items) != 2 || items[0]["state"] != "completed" || items[1]["state"] != "pending" {
			t.Fatalf("%s plan items = %#v", provider, event.Payload["items"])
		}
		if event.Payload["state"] != "in_progress" {
			t.Fatalf("%s plan state = %#v", provider, event.Payload["state"])
		}
	}
}

func TestPiCustomStructuredPlanAndPlanToolNormalize(t *testing.T) {
	parser := newParser("pi")
	custom := []byte(`{"type":"custom","id":"custom-plan","customType":"plan","data":{"summary":"Custom plan","items":[{"id":"one","content":"First step","completed":true}]}}`)
	events := parser.Parse(custom)
	if len(events) != 1 || events[0].Type != "plan" || events[0].Payload["summary"] != "Custom plan" {
		t.Fatalf("custom Pi plan = %#v", events)
	}
	tool := []byte(`{"type":"message","id":"m-plan","message":{"role":"assistant","content":[{"type":"toolCall","id":"call-plan","name":"update_plan","arguments":{"plan":[{"step":"Run tests","status":"pending"}]}}]}}`)
	events = parser.Parse(tool)
	if len(events) != 1 || events[0].Type != "plan" {
		t.Fatalf("Pi update_plan = %#v", events)
	}
	if events[0].Payload["planId"] != "pi-plan" {
		t.Fatalf("Pi update_plan identity = %#v", events[0].Payload)
	}
	result := []byte(`{"type":"toolResult","id":"r-plan","timestamp":"2026-08-16T10:00:01Z","message":{"role":"toolResult","toolCallId":"call-plan","toolName":"update_plan","content":"success"}}`)
	if events := parser.Parse(result); len(events) != 0 {
		t.Fatalf("Pi update_plan result = %#v, want no bookkeeping event", events)
	}
}

func TestStructuredPlanNestedDataUsesStablePlanIdentity(t *testing.T) {
	line := []byte(`{"type":"plan.updated","id":"event-17","data":{"planId":"plan-17","summary":"Nested plan","steps":[{"title":"Nested step","status":"pending"}]}}`)
	for _, provider := range []string{"claude", "pi", "qoder", "antigravity"} {
		events := newParser(provider).Parse(line)
		if len(events) != 1 || events[0].Type != "plan" {
			t.Fatalf("%s nested plan = %#v, want one plan", provider, events)
		}
		if events[0].ID != "plan-17" || events[0].Payload["planId"] != "plan-17" {
			t.Fatalf("%s nested identity = %#v", provider, events[0])
		}
		if events[0].Content != "Nested plan" || events[0].Payload["summary"] != "Nested plan" {
			t.Fatalf("%s nested summary = %#v", provider, events[0])
		}
	}
}

func TestClaudeSidechainAssistantProjectsToSubagent(t *testing.T) {
	parser := newParser("claude")
	events := parser.parse([]byte(`{"type":"assistant","uuid":"sub-1","timestamp":"2026-08-16T10:00:00Z","isSidechain":true,"message":{"role":"assistant","content":[{"type":"text","text":"subagent finished"},{"type":"tool_use","id":"toolu_1","name":"Bash","input":{"command":"ls"}}]}}`))
	if len(events) != 2 {
		t.Fatalf("events = %#v, want 2 (subagent + tool_call)", events)
	}
	if events[0].Type != "subagent" {
		t.Fatalf("first event = %#v, want Type=subagent", events[0])
	}
	if events[0].Payload["subagentId"] != "sub-1" {
		t.Errorf("subagentId = %v, want sub-1", events[0].Payload["subagentId"])
	}
	if events[0].Payload["summary"] != "subagent finished" {
		t.Errorf("summary = %v, want subagent finished", events[0].Payload["summary"])
	}
	if events[0].Payload["label"] != "Subagent" {
		t.Errorf("label = %v, want Subagent", events[0].Payload["label"])
	}
	if events[0].Payload["state"] != "completed" {
		t.Errorf("state = %v, want completed", events[0].Payload["state"])
	}
	if events[1].Type != "tool_call" || events[1].ToolName != "shell" {
		t.Fatalf("second event = %#v, want tool_call shell", events[1])
	}
}

// TestAgentEventProtocolAcrossProviders is the cross-provider regression
// check that the parser contract is uniform: every event the UI sees must
// use a canonical Type, every tool_call / tool_output must carry the same
// canonical ToolName, and no protocol-noise event (hooks, empty cards,
// usage placeholders) ever leaks into the stream.
func TestAgentEventProtocolAcrossProviders(t *testing.T) {
	allowedTypes := map[string]struct{}{
		"user": {}, "assistant": {}, "reasoning": {},
		"tool_call": {}, "tool_output": {},
		"error": {}, "compaction": {}, "usage": {},
		"system": {}, "system_instructions": {},
		"question": {}, "permission": {}, "plan": {}, "todo": {},
		"activity": {}, "plugin": {}, "subagent": {}, "attachment": {}, "config": {},
	}

	type fixture struct {
		name     string
		provider string
		lines    []string
	}
	fixtures := []fixture{
		{
			name:     "claude turn",
			provider: "claude",
			lines: []string{
				`{"type":"user","uuid":"u1","timestamp":"2026-08-16T10:00:00Z","message":{"role":"user","content":"hi"}}`,
				`{"type":"assistant","uuid":"a1","timestamp":"2026-08-16T10:00:01Z","message":{"role":"assistant","content":[{"type":"text","text":"hello"},{"type":"tool_use","id":"toolu_1","name":"Bash","input":{"command":"ls"}}]}}`,
				`{"type":"user","uuid":"u2","timestamp":"2026-08-16T10:00:02Z","message":{"role":"user","content":[{"type":"tool_result","tool_use_id":"toolu_1","content":"file.txt"}]}}`,
				`{"type":"attachment","uuid":"a2","timestamp":"2026-08-16T10:00:03Z","attachment":{"type":"hook_success","hookName":"x"}}`,
				`{"type":"attachment","uuid":"a3","timestamp":"2026-08-16T10:00:04Z","attachment":{"type":"file","content":""}}`,
			},
		},
		{
			name:     "codex turn",
			provider: "codex",
			lines: []string{
				`{"timestamp":"2026-08-16T10:00:00Z","type":"response_item","payload":{"type":"message","role":"user","content":[{"type":"input_text","text":"hi"}]}}`,
				`{"timestamp":"2026-08-16T10:00:01Z","type":"response_item","payload":{"type":"function_call","call_id":"c1","name":"Bash","arguments":"{\"command\":\"ls\"}"}}`,
				`{"timestamp":"2026-08-16T10:00:02Z","type":"response_item","payload":{"type":"function_call_output","call_id":"c1","output":"file.txt"}}`,
				`{"timestamp":"2026-08-16T10:00:03Z","type":"compacted","payload":{}}`,
				`{"timestamp":"2026-08-16T10:00:04Z","type":"event_msg","payload":{"type":"token_count","info":{"last_token_usage":{"input_tokens":1,"output_tokens":1,"total_tokens":2}}}}`,
			},
		},
		{
			name:     "opencode turn",
			provider: "opencode",
			lines: []string{
				`{"messageID":"m1","role":"user","parts":[{"id":"p1","type":"text","text":"hi"}]}`,
				`{"messageID":"m2","role":"assistant","modelID":"claude","parts":[{"id":"p2","type":"text","text":"hello"},{"id":"p3","type":"tool","callID":"c1","tool":"bash","state":{"status":"running","input":{"command":"ls"}}}]}`,
			},
		},
	}

	for _, fx := range fixtures {
		t.Run(fx.name, func(t *testing.T) {
			path := filepath.Join(t.TempDir(), fx.provider+".jsonl")
			writeLines(t, path, fx.lines...)
			events, _, err := readNew(path, 0, newParser(fx.provider))
			if err != nil {
				t.Fatal(err)
			}
			// Every Type must be in the canonical vocabulary.
			for _, event := range events {
				if _, ok := allowedTypes[event.Type]; !ok {
					t.Errorf("event Type %q is not in canonical vocabulary", event.Type)
				}
			}
			// tool_call and tool_output sharing a callID must share a
			// canonical ToolName. Codex/claude: matched by codexCallTool /
			// claudeCallTool. opencode: same callID in the same envelope.
			seen := map[string]string{}
			for _, event := range events {
				if event.CallID == "" {
					continue
				}
				if event.Type == "tool_call" || event.Type == "tool_output" {
					if other, exists := seen[event.CallID]; exists && other != event.ToolName {
						t.Errorf("call %q: tool_call ToolName=%q, tool_output ToolName=%q", event.CallID, other, event.ToolName)
					}
					seen[event.CallID] = event.ToolName
				}
			}
			// No empty-content event except the structured kinds that don't
			// need text.
			for _, event := range events {
				if strings.TrimSpace(event.Content) == "" &&
					strings.TrimSpace(event.Output) == "" &&
					strings.TrimSpace(event.Error) == "" &&
					event.Usage == nil &&
					event.ToolInput == nil &&
					event.Type != "tool_call" && event.Type != "tool_output" &&
					event.Type != "question" && event.Type != "permission" &&
					event.Type != "plan" && event.Type != "todo" &&
					event.Type != "activity" && event.Type != "plugin" &&
					event.Type != "subagent" && event.Type != "compaction" &&
					event.Type != "config" {
					t.Errorf("event %s/%s slipped through with no payload: %#v", event.Provider, event.Type, event)
				}
			}
		})
	}
}

func TestCodexUpdatePlanAndSpawnAgent(t *testing.T) {
	p := newParser("codex")

	planLine := []byte(`{"timestamp":"2025-09-24T06:05:37Z","type":"response_item","payload":{"type":"function_call","name":"update_plan","call_id":"call_1","arguments":"{\"plan\":[{\"step\":\"Inspect repo structure\",\"status\":\"in_progress\"},{\"step\":\"Check scripts\",\"status\":\"pending\"}]}"}}`)
	events := p.Parse(planLine)
	if len(events) != 1 {
		t.Fatalf("expected 1 event, got %d", len(events))
	}
	if events[0].Type != "plan" {
		t.Errorf("expected type plan, got %s", events[0].Type)
	}
	items, ok := events[0].Payload["items"].([]map[string]any)
	if !ok || len(items) != 2 {
		t.Fatalf("expected 2 plan items, got %#v", events[0].Payload["items"])
	}
	if items[0]["title"] != "Inspect repo structure" || items[0]["state"] != "in_progress" {
		t.Errorf("unexpected first item: %#v", items[0])
	}

	// The spawn call records presentation metadata; the durable child identity
	// arrives in the result, which is where the subagent row is emitted.
	spawnLine := []byte(`{"timestamp":"2025-09-24T06:05:38Z","type":"response_item","payload":{"type":"function_call","name":"spawn_agent","call_id":"call_spawn_1","arguments":"{\"agent_type\":\"CodeReviewer\",\"prompt\":\"Review changed files\"}"}}`)
	if events = p.Parse(spawnLine); len(events) != 0 {
		t.Fatalf("spawn call emitted %d events, want 0", len(events))
	}

	spawnResult := []byte(`{"timestamp":"2025-09-24T06:05:39Z","type":"response_item","payload":{"type":"function_call_output","call_id":"call_spawn_1","output":"{\"agent_id\":\"019f385d-1533-7122-be0d-f9a4cfd73ab9\",\"nickname\":\"Gibbs\"}"}}`)
	events = p.Parse(spawnResult)
	if len(events) != 1 {
		t.Fatalf("expected 1 event, got %d", len(events))
	}
	if events[0].Type != "subagent" {
		t.Errorf("expected type subagent, got %s", events[0].Type)
	}
	if events[0].Payload["subagentId"] != "019f385d-1533-7122-be0d-f9a4cfd73ab9" {
		t.Errorf("unexpected subagentId: %#v", events[0].Payload["subagentId"])
	}
	if events[0].Payload["parentCallId"] != "call_spawn_1" {
		t.Errorf("unexpected parentCallId: %#v", events[0].Payload["parentCallId"])
	}
	if events[0].Payload["label"] != "Gibbs" || events[0].Payload["summary"] != "Review changed files" {
		t.Errorf("unexpected subagent payload: %#v", events[0].Payload)
	}
}

func TestAntigravityPlanAndSubagent(t *testing.T) {
	p := newParser("antigravity")

	planLine := []byte(`{"step_index":2,"source":"PLANNER_RESPONSE","type":"PLAN","status":"in_progress","created_at":"2025-09-02T11:41:00Z","content":"Inspect the iOS session stream","tool_calls":[]}`)
	events := p.Parse(planLine)
	if len(events) != 1 {
		t.Fatalf("expected 1 event, got %d", len(events))
	}
	if events[0].Type != "plan" {
		t.Errorf("expected type plan, got %s", events[0].Type)
	}
	if events[0].Payload["summary"] != "Inspect the iOS session stream" {
		t.Errorf("expected summary %q, got %q", "Inspect the iOS session stream", events[0].Payload["summary"])
	}

	subagentLine := []byte(`{"step_index":3,"source":"MODEL","type":"PLANNER_RESPONSE","created_at":"2025-09-02T11:42:00Z","content":"","tool_calls":[{"name":"invoke_subagent","args":{"Subagents":[{"Role":"Tester","Prompt":"Run test suite"}]}}]}`)
	events = p.Parse(subagentLine)
	if len(events) != 1 {
		t.Fatalf("expected 1 event, got %d", len(events))
	}
	if events[0].Type != "subagent" {
		t.Errorf("expected type subagent, got %s", events[0].Type)
	}
	if events[0].Payload["label"] != "Tester" || events[0].Payload["summary"] != "Run test suite" {
		t.Errorf("unexpected subagent payload: %#v", events[0].Payload)
	}
}

func TestQoderSidechainSubagent(t *testing.T) {
	p := newParser("qoder")

	sidechainLine := []byte(`{"type":"assistant","uuid":"q-sidechain-1","isSidechain":true,"timestamp":"2025-09-02T11:41:00Z","sessionId":"s1","message":{"role":"assistant","content":[{"type":"text","text":"Explored repo and found entrypoint."}]}}`)
	events := p.Parse(sidechainLine)
	if len(events) != 1 {
		t.Fatalf("expected 1 event, got %d", len(events))
	}
	if events[0].Type != "subagent" {
		t.Errorf("expected type subagent, got %s", events[0].Type)
	}
	if events[0].Payload["summary"] != "Explored repo and found entrypoint." {
		t.Errorf("expected summary %q, got %q", "Explored repo and found entrypoint.", events[0].Payload["summary"])
	}
}

func TestCodexQuestionAttentionAndResolution(t *testing.T) {
	p := newParser("codex")
	qLine := []byte(`{"timestamp":"2026-08-16T10:00:00Z","type":"response_item","payload":{"type":"function_call","call_id":"call_q1","name":"request_user_input","arguments":"{\"questions\":[{\"id\":\"q1\",\"header\":\"Confirm\",\"question\":\"Do you want to proceed?\",\"options\":[{\"label\":\"yes\",\"description\":\"continue\"},{\"label\":\"no\"}]}]}"}}`)
	events := p.Parse(qLine)
	if len(events) != 1 || events[0].Type != "question" {
		t.Fatalf("expected question event, got %#v", events)
	}
	if events[0].Payload["state"] != "pending" {
		t.Fatalf("expected state pending, got %v", events[0].Payload["state"])
	}
	questions, ok := events[0].Payload["questions"].([]any)
	if !ok || len(questions) != 1 {
		t.Fatalf("expected one question schema, got %v", events[0].Payload["questions"])
	}
	if question, ok := questions[0].(map[string]any); !ok || question["allowCustom"] != true {
		t.Fatalf("expected Codex question to expose optional notes, got %v", questions[0])
	}
	status := p.Status()
	if status.Activity != api.AgentActivityBlocked || status.Attention == nil || status.Attention.Reason != "question" || status.Attention.RequestID != "call_q1" {
		t.Fatalf("expected blocked attention on question, got %#v", status)
	}

	ansLine := []byte(`{"timestamp":"2026-08-16T10:00:05Z","type":"response_item","payload":{"type":"function_call_output","call_id":"call_q1","output":"{\"answers\":{\"q1\":{\"answers\":[\"yes\"]}}}"}}`)
	events = p.Parse(ansLine)
	if len(events) != 1 || events[0].Type != "question" {
		t.Fatalf("expected resolved question event, got %#v", events)
	}
	if events[0].Payload["state"] != "resolved" {
		t.Fatalf("expected state resolved, got %v", events[0].Payload["state"])
	}
	response, ok := events[0].Payload["response"].(map[string]any)
	if !ok {
		t.Fatalf("expected resolved response payload, got %v", events[0].Payload["response"])
	}
	answers, ok := response["answers"].(map[string]any)
	if !ok || answers["q1"] == nil {
		t.Fatalf("expected decoded answer for q1, got %v", response["answers"])
	}
	status = p.Status()
	if status.Activity == api.AgentActivityBlocked || status.Attention != nil {
		t.Fatalf("expected attention cleared after answering, got %#v", status)
	}
}

func TestCodexUnavailableRequestUserInputIsToolFailure(t *testing.T) {
	p := newParser("codex")
	qLine := []byte(`{"timestamp":"2026-08-16T10:00:00Z","type":"response_item","payload":{"type":"function_call","call_id":"call-unavailable","name":"request_user_input","arguments":"{\"questions\":[{\"id\":\"q1\",\"question\":\"Continue?\",\"options\":[{\"label\":\"yes\"}]}]}"}}`)
	if events := p.Parse(qLine); len(events) != 1 || events[0].Type != "question" {
		t.Fatalf("expected pending question event, got %#v", events)
	}
	outputLine := []byte(`{"timestamp":"2026-08-16T10:00:01Z","type":"response_item","payload":{"type":"function_call_output","call_id":"call-unavailable","output":"request_user_input is unavailable in Default mode"}}`)
	events := p.Parse(outputLine)
	if len(events) != 1 || events[0].Type != "tool_output" {
		t.Fatalf("expected diagnostic tool output, got %#v", events)
	}
	if events[0].ToolStatus != "error" || !strings.Contains(events[0].Error, "request_user_input is unavailable") {
		t.Fatalf("unexpected diagnostic event: %#v", events[0])
	}
	status := p.Status()
	if status.Attention != nil {
		t.Fatalf("expected unavailable interaction attention to be cleared, got %#v", status.Attention)
	}
}

func TestCodexThreadGoalUpdatedIsProjected(t *testing.T) {
	p := newParser("codex")
	events := p.Parse([]byte(`{"timestamp":"2026-08-29T17:42:02.437Z","type":"event_msg","payload":{"type":"thread_goal_updated","threadId":"thread-1","turnId":"turn-1","goal":{"threadId":"thread-1","objective":"Ship the mobile polish","status":"active","tokenBudget":12000,"tokensUsed":42,"timeUsedSeconds":9}}}`))
	if len(events) != 1 {
		t.Fatalf("goal events = %#v", events)
	}
	event := events[0]
	if event.Type != "goal" || event.ID != "thread-1" {
		t.Fatalf("goal event identity = %#v", event)
	}
	if event.Payload["objective"] != "Ship the mobile polish" || event.Payload["state"] != "active" {
		t.Fatalf("goal payload = %#v", event.Payload)
	}
	if event.Payload["tokenBudget"] != int64(12000) || event.Payload["tokensUsed"] != int64(42) {
		t.Fatalf("goal accounting = %#v", event.Payload)
	}
}

func TestCodexThreadGoalClearedIsProjected(t *testing.T) {
	p := newParser("codex")
	events := p.Parse([]byte(`{"timestamp":"2026-08-29T17:42:02.437Z","type":"event_msg","payload":{"type":"thread_goal_cleared","threadId":"thread-1"}}`))
	if len(events) != 1 || events[0].Type != "goal" || events[0].Payload["state"] != "cleared" {
		t.Fatalf("cleared goal events = %#v", events)
	}
}

func TestCodexGoalOutputFromCustomToolCallSupportsCamelCaseAndNestedShape(t *testing.T) {
	p := newParser("codex")
	call := []byte(`{"timestamp":"2026-08-29T17:42:02.437Z","type":"response_item","payload":{"type":"custom_tool_call","id":"item-goal","call_id":"call-goal","name":"create_goal","input":"{}"}}`)
	if events := p.Parse(call); len(events) != 1 || events[0].Type != "tool_call" {
		t.Fatalf("goal tool call = %#v", events)
	}
	output := []byte(`{"timestamp":"2026-08-29T17:42:02.438Z","type":"response_item","payload":{"type":"custom_tool_call_output","call_id":"call-goal","output":"{\"goal\":{\"threadId\":\"thread-2\",\"objective\":\"Review the iOS capsule\",\"status\":\"usageLimited\",\"tokenBudget\":8000,\"tokensUsed\":120,\"timeUsedSeconds\":7}}"}}`)
	events := p.Parse(output)
	if len(events) != 1 || events[0].Type != "goal" || events[0].ID != "thread-2" {
		t.Fatalf("goal output = %#v", events)
	}
	event := events[0]
	if event.Payload["state"] != "usage_limited" || event.Payload["status"] != "usage_limited" {
		t.Fatalf("goal status = %#v", event.Payload)
	}
	if event.Payload["tokenBudget"] != int64(8000) || event.Payload["tokensUsed"] != int64(120) {
		t.Fatalf("goal accounting = %#v", event.Payload)
	}
}

func TestCodexGoalOutputUsesFallbackThreadAndTopLevelCamelCase(t *testing.T) {
	p := newParser("codex")
	p.Parse([]byte(`{"timestamp":"2026-08-29T17:42:02.437Z","type":"session_meta","payload":{"id":"thread-fallback"}}`))
	call := []byte(`{"timestamp":"2026-08-29T17:42:02.438Z","type":"response_item","payload":{"type":"function_call","call_id":"call-goal","name":"get_goal","arguments":"{}"}}`)
	if events := p.Parse(call); len(events) != 1 || events[0].Type != "tool_call" {
		t.Fatalf("goal tool call = %#v", events)
	}
	output := []byte(`{"timestamp":"2026-08-29T17:42:02.439Z","type":"response_item","payload":{"type":"function_call_output","call_id":"call-goal","output":"{\"objective\":\"Keep the release green\",\"status\":\"budgetLimited\",\"tokensUsed\":300,\"timeUsedSeconds\":12}"}}`)
	events := p.Parse(output)
	if len(events) != 1 || events[0].Type != "goal" || events[0].ID != "thread-fallback" {
		t.Fatalf("fallback goal output = %#v", events)
	}
	if events[0].Payload["state"] != "budget_limited" {
		t.Fatalf("fallback goal status = %#v", events[0].Payload)
	}
}

func TestCodexGoalOutputFromExecWrapperIsProjected(t *testing.T) {
	p := newParser("codex")
	p.Parse([]byte(`{"timestamp":"2026-09-06T17:34:38.794Z","type":"session_meta","payload":{"id":"thread-exec"}}`))
	call := []byte(`{"timestamp":"2026-09-06T17:34:38.795Z","type":"response_item","payload":{"type":"custom_tool_call","call_id":"call-exec-goal","name":"exec","input":"const r = await tools.get_goal({});\ntext(r);\n"}}`)
	if events := p.Parse(call); len(events) != 1 || events[0].Type != "tool_call" {
		t.Fatalf("exec goal tool call = %#v", events)
	}
	output := []byte(`{"timestamp":"2026-09-06T17:34:38.796Z","type":"response_item","payload":{"type":"custom_tool_call_output","call_id":"call-exec-goal","output":[{"type":"input_text","text":"Script completed\n"},{"type":"input_text","text":"{\"goal\":{\"threadId\":\"thread-exec\",\"objective\":\"Inspect the Goal capsule\",\"status\":\"active\",\"tokensUsed\":12}}"}]}}`)
	events := p.Parse(output)
	if len(events) != 1 || events[0].Type != "goal" || events[0].ID != "thread-exec" {
		t.Fatalf("exec goal output = %#v", events)
	}
	if events[0].Payload["objective"] != "Inspect the Goal capsule" {
		t.Fatalf("exec goal payload = %#v", events[0].Payload)
	}
}

func TestCodexArbitraryToolOutputIsNotProjectedAsGoal(t *testing.T) {
	p := newParser("codex")
	call := []byte(`{"timestamp":"2026-08-29T17:42:02.437Z","type":"response_item","payload":{"type":"function_call","call_id":"call-json","name":"run_report","arguments":"{}"}}`)
	if events := p.Parse(call); len(events) != 1 || events[0].Type != "tool_call" {
		t.Fatalf("report tool call = %#v", events)
	}
	output := []byte(`{"timestamp":"2026-08-29T17:42:02.438Z","type":"response_item","payload":{"type":"function_call_output","call_id":"call-json","output":"{\"objective\":\"not a goal\",\"status\":\"active\"}"}}`)
	events := p.Parse(output)
	if len(events) != 1 || events[0].Type != "tool_output" {
		t.Fatalf("arbitrary object output = %#v", events)
	}
}

func TestCodexPlanStateCalculation(t *testing.T) {
	p := newParser("codex")
	inProgLine := []byte(`{"timestamp":"2026-08-16T10:00:00Z","type":"response_item","payload":{"type":"function_call","name":"update_plan","arguments":"{\"plan\":[{\"step\":\"Step 1\",\"status\":\"completed\"},{\"step\":\"Step 2\",\"status\":\"in_progress\"}]}"}}`)
	events := p.Parse(inProgLine)
	if len(events) != 1 || events[0].Type != "plan" {
		t.Fatalf("expected plan event, got %#v", events)
	}
	if events[0].Payload["state"] != "in_progress" {
		t.Fatalf("expected state in_progress, got %v", events[0].Payload["state"])
	}

	doneLine := []byte(`{"timestamp":"2026-08-16T10:00:10Z","type":"response_item","payload":{"type":"function_call","name":"update_plan","arguments":"{\"plan\":[{\"step\":\"Step 1\",\"status\":\"completed\"},{\"step\":\"Step 2\",\"status\":\"completed\"}]}"}}`)
	events = p.Parse(doneLine)
	if len(events) != 1 || events[0].Type != "plan" {
		t.Fatalf("expected plan event, got %#v", events)
	}
	if events[0].Payload["state"] != "completed" {
		t.Fatalf("expected state completed, got %v", events[0].Payload["state"])
	}
}

func TestQoderQuestionAttentionAndResolution(t *testing.T) {
	p := newParser("qoder")
	qLine := []byte(`{"type":"assistant","uuid":"a-q1","timestamp":"2026-08-16T10:00:00Z","message":{"role":"assistant","content":[{"type":"tool_use","id":"tool_q1","name":"AskUserQuestion","input":{"questions":[{"question":"Which port?","options":[{"label":"8080"}]}]}}]}}`)
	events := p.Parse(qLine)
	if len(events) != 1 || events[0].Type != "question" {
		t.Fatalf("expected question event, got %#v", events)
	}
	if events[0].Payload["state"] != "pending" {
		t.Fatalf("expected state pending, got %v", events[0].Payload["state"])
	}
	status := p.Status()
	if status.Activity != api.AgentActivityBlocked || status.Attention == nil || status.Attention.Reason != "question" || status.Attention.RequestID != "tool_q1" {
		t.Fatalf("expected blocked attention on question, got %#v", status)
	}

	ansLine := []byte(`{"type":"user","uuid":"u-a1","timestamp":"2026-08-16T10:00:05Z","message":{"role":"user","content":[{"type":"tool_result","tool_use_id":"tool_q1","content":"8080","is_error":false}]}}`)
	events = p.Parse(ansLine)
	if len(events) != 1 || events[0].Type != "question" {
		t.Fatalf("expected resolved question event, got %#v", events)
	}
	if events[0].Payload["state"] != "resolved" {
		t.Fatalf("expected state resolved, got %v", events[0].Payload["state"])
	}
	status = p.Status()
	if status.Activity == api.AgentActivityBlocked || status.Attention != nil {
		t.Fatalf("expected attention cleared after answering, got %#v", status)
	}
}

func TestQoderRuntimeConfigAndPlanAttachment(t *testing.T) {
	p := newParser("qoder")
	cfgLine := []byte(`{"type":"runtime-config","sessionId":"s1","model":"claude-3-7-sonnet","reasoningEffort":"high","timestamp":1788350322619}`)
	events := p.Parse(cfgLine)
	if len(events) != 1 || events[0].Type != "config" {
		t.Fatalf("expected config event, got %#v", events)
	}
	if events[0].Payload["model"] != "claude-3-7-sonnet" || events[0].Payload["reasoningEffort"] != "high" {
		t.Fatalf("unexpected config payload: %#v", events[0].Payload)
	}

	attLine := []byte(`{"type":"attachment","uuid":"att-plan-1","timestamp":"2026-08-16T10:00:01Z","attachment":{"type":"plan","planFilePath":".qoder/plans/setup.md"}}`)
	events = p.Parse(attLine)
	if len(events) != 1 || events[0].Type != "plan" {
		t.Fatalf("expected plan event, got %#v", events)
	}
	if events[0].Payload["file"] != ".qoder/plans/setup.md" {
		t.Fatalf("unexpected plan payload: %#v", events[0].Payload)
	}
	if events[0].Content != ".qoder/plans/setup.md" || events[0].Payload["summary"] != ".qoder/plans/setup.md" {
		t.Fatalf("plan attachment summary = %#v", events[0])
	}
}

func TestQoderPlanAndTodoToolResultsAreSuppressed(t *testing.T) {
	p := newParser("qoder")
	planCall := []byte(`{"type":"assistant","uuid":"a-plan","timestamp":"2026-08-16T10:00:00Z","message":{"role":"assistant","content":[{"type":"tool_use","id":"tool-plan","name":"update_plan","input":{"plan":[{"step":"Inspect","status":"in_progress"}]}}]}}`)
	if events := p.Parse(planCall); len(events) != 1 || events[0].Type != "plan" {
		t.Fatalf("plan call = %#v, want one plan event", events)
	}
	planResult := []byte(`{"type":"user","uuid":"u-plan","timestamp":"2026-08-16T10:00:01Z","message":{"role":"user","content":[{"type":"tool_result","tool_use_id":"tool-plan","content":"success"}]}}`)
	if events := p.Parse(planResult); len(events) != 0 {
		t.Fatalf("plan result = %#v, want no bookkeeping event", events)
	}

	todoCall := []byte(`{"type":"assistant","uuid":"a-todo","timestamp":"2026-08-16T10:00:02Z","message":{"role":"assistant","content":[{"type":"tool_use","id":"tool-todo","name":"TodoWrite","input":{"todos":[{"content":"Inspect","status":"pending"}]}}]}}`)
	if events := p.Parse(todoCall); len(events) != 1 || events[0].Type != "todo" {
		t.Fatalf("todo call = %#v, want one todo event", events)
	}
	todoResult := []byte(`{"type":"user","uuid":"u-todo","timestamp":"2026-08-16T10:00:03Z","message":{"role":"user","content":[{"type":"tool_result","tool_use_id":"tool-todo","content":"success"}]}}`)
	if events := p.Parse(todoResult); len(events) != 0 {
		t.Fatalf("todo result = %#v, want no bookkeeping event", events)
	}
}

func TestOpenCodeQuestionTodoAndSubagent(t *testing.T) {
	p := newParser("opencode")
	// Question pending
	qPending := []byte(`{"messageID":"m1","role":"assistant","parts":[{"id":"p_q1","type":"tool","callID":"call_q1","tool":"question","state":{"status":"running","input":{"questions":[{"question":"Deploy now?","options":[{"label":"yes"},{"label":"no"}]}]}}}]}`)
	events := p.Parse(qPending)
	if len(events) != 1 || events[0].Type != "question" {
		t.Fatalf("expected question event, got %#v", events)
	}
	status := p.Status()
	if status.Activity != api.AgentActivityBlocked || status.Attention == nil || status.Attention.Reason != "question" || status.Attention.RequestID != "call_q1" {
		t.Fatalf("expected blocked attention on opencode question, got %#v", status)
	}

	// Question completed
	qDone := []byte(`{"messageID":"m1","role":"assistant","parts":[{"id":"p_q1","type":"tool","callID":"call_q1","tool":"question","state":{"status":"completed","output":"yes"}}]}`)
	events = p.Parse(qDone)
	if len(events) != 1 || events[0].Type != "question" || events[0].Payload["state"] != "resolved" {
		t.Fatalf("expected resolved question event, got %#v", events)
	}
	status = p.Status()
	if status.Activity == api.AgentActivityBlocked || status.Attention != nil {
		t.Fatalf("expected attention cleared after opencode question resolved, got %#v", status)
	}

	// Todowrite
	todoLine := []byte(`{"messageID":"m2","role":"assistant","parts":[{"id":"p_td","type":"tool","callID":"call_td","tool":"todowrite","state":{"status":"completed","input":{"todos":[{"content":"step 1","status":"completed"},{"content":"step 2","status":"pending"}]}}}]}`)
	events = p.Parse(todoLine)
	if len(events) != 1 || events[0].Type != "todo" {
		t.Fatalf("expected todo event, got %#v", events)
	}
	if events[0].Payload["state"] != "in_progress" {
		t.Fatalf("expected todo state in_progress, got %v", events[0].Payload["state"])
	}

	// Update plan
	planLine := []byte(`{"messageID":"m-plan","role":"assistant","parts":[{"id":"p_plan","type":"tool","callID":"call_plan","tool":"update_plan","state":{"status":"completed","input":{"plan":[{"step":"Inspect","status":"pending"}]}}}]}`)
	events = p.Parse(planLine)
	if len(events) != 1 || events[0].Type != "plan" || events[0].Payload["planId"] != "opencode-plan" {
		t.Fatalf("expected normalized OpenCode plan, got %#v", events)
	}
	planUpdate := []byte(`{"messageID":"m-plan","role":"assistant","parts":[{"id":"p_plan","type":"tool","callID":"call_plan","tool":"update_plan","state":{"status":"completed","input":{"plan":[{"step":"Inspect","status":"completed"},{"step":"Render","status":"in_progress"}]}}}]}`)
	events = p.Parse(planUpdate)
	if len(events) != 1 || events[0].Type != "plan" {
		t.Fatalf("expected changed OpenCode plan snapshot, got %#v", events)
	}
	items, ok := events[0].Payload["items"].([]map[string]any)
	if !ok || len(items) != 2 || items[0]["state"] != "completed" {
		t.Fatalf("unexpected changed OpenCode plan payload: %#v", events[0].Payload)
	}

	// Subagent (call_omo_agent)
	subLine := []byte(`{"messageID":"m3","role":"assistant","parts":[{"id":"p_sub","type":"tool","callID":"call_sub1","tool":"call_omo_agent","state":{"status":"running","input":{"subagent_type":"explore","prompt":"Search auth logic"}}}]}`)
	events = p.Parse(subLine)
	if len(events) != 1 || events[0].Type != "subagent" {
		t.Fatalf("expected subagent event, got %#v", events)
	}
	if events[0].Payload["state"] != "running" || events[0].Payload["label"] != "explore" {
		t.Fatalf("unexpected subagent payload: %#v", events[0].Payload)
	}
}

func TestPiConfigChangeAndCompaction(t *testing.T) {
	p := newParser("pi")
	modelLine := []byte(`{"type":"model_change","id":"mc-1","provider":"google","modelId":"gemini-2.5-pro","timestamp":"2026-08-16T10:00:00Z"}`)
	events := p.Parse(modelLine)
	if len(events) != 1 || events[0].Type != "config" {
		t.Fatalf("expected config event from model_change, got %#v", events)
	}
	if events[0].Payload["model"] != "google/gemini-2.5-pro" {
		t.Fatalf("unexpected model in payload: %#v", events[0].Payload)
	}

	thinkingLine := []byte(`{"type":"thinking_level_change","id":"tc-1","thinkingLevel":"high","timestamp":"2026-08-16T10:00:01Z"}`)
	events = p.Parse(thinkingLine)
	if len(events) != 1 || events[0].Type != "config" {
		t.Fatalf("expected config event from thinking_level_change, got %#v", events)
	}
	if events[0].Payload["reasoningEffort"] != "high" {
		t.Fatalf("unexpected reasoningEffort in payload: %#v", events[0].Payload)
	}

	compactionLine := []byte(`{"type":"compaction","id":"cmp-1","timestamp":"2026-08-16T10:00:02Z"}`)
	events = p.Parse(compactionLine)
	if len(events) != 1 || events[0].Type != "compaction" {
		t.Fatalf("expected compaction event, got %#v", events)
	}
}

func TestCanonicalProtocolProjectionForNewEvents(t *testing.T) {
	now := time.Now()
	// Test question -> interaction.requested
	qEvt := api.AgentEvent{
		Provider:  "codex",
		Type:      "question",
		ID:        "q-1",
		Payload:   map[string]any{"requestId": "q-1", "title": "Question"},
		Timestamp: now,
	}
	canonQ := api.CanonicalAgentEventFromObservation(qEvt, "stream-1", "exec-1", 1, now)
	if canonQ.Type != "interaction.requested" {
		t.Fatalf("expected interaction.requested, got %s", canonQ.Type)
	}

	// Test config -> config.updated with model and reasoningEffort preserved
	cfgEvt := api.AgentEvent{
		Provider:  "codex",
		Type:      "config",
		ID:        "cfg-1",
		Payload:   map[string]any{"model": "gpt-5", "reasoningEffort": "high"},
		Timestamp: now,
	}
	canonCfg := api.CanonicalAgentEventFromObservation(cfgEvt, "stream-1", "exec-1", 2, now)
	if canonCfg.Type != "config.updated" {
		t.Fatalf("expected config.updated, got %s", canonCfg.Type)
	}
	if canonCfg.Payload["model"] != "gpt-5" || canonCfg.Payload["reasoningEffort"] != "high" {
		t.Fatalf("unexpected canonical config payload: %#v", canonCfg.Payload)
	}

	// Test compaction -> compaction.updated
	cmpEvt := api.AgentEvent{
		Provider:  "pi",
		Type:      "compaction",
		ID:        "cmp-1",
		Payload:   map[string]any{"summary": "History compacted"},
		Timestamp: now,
	}
	canonCmp := api.CanonicalAgentEventFromObservation(cmpEvt, "stream-1", "exec-1", 3, now)
	if canonCmp.Type != "compaction.updated" {
		t.Fatalf("expected compaction.updated, got %s", canonCmp.Type)
	}
}

func TestRealDataCodexPlayback(t *testing.T) {
	home, err := os.UserHomeDir()
	if err != nil {
		t.Skip("no home dir")
	}
	sessionsRoot := filepath.Join(home, ".codex", "sessions")
	var targetFile string
	_ = filepath.WalkDir(sessionsRoot, func(path string, d os.DirEntry, err error) error {
		if err != nil || d.IsDir() || filepath.Ext(path) != ".jsonl" {
			return nil
		}
		targetFile = path
		return filepath.SkipAll
	})
	if targetFile == "" {
		t.Skip("no real codex sessions found")
	}

	f, err := os.Open(targetFile)
	if err != nil {
		t.Fatal(err)
	}
	defer f.Close()

	parser := newParser("codex")
	scanner := bufio.NewScanner(f)
	scanner.Buffer(make([]byte, 0, 64*1024), 16*1024*1024)
	var totalEvents int
	typeCounts := make(map[string]int)

	for scanner.Scan() {
		line := scanner.Bytes()
		events := parser.Parse(line)
		for _, e := range events {
			totalEvents++
			typeCounts[e.Type]++
			canon := api.CanonicalAgentEventFromObservation(e, "test-stream", "test-exec", uint64(totalEvents), time.Now())
			if canon.Type == "" {
				t.Fatalf("empty canonical type for event: %#v", e)
			}
		}
	}
	if err := scanner.Err(); err != nil {
		t.Fatal(err)
	}
	if totalEvents == 0 {
		t.Fatalf("expected events parsed from real codex session %s, got 0", targetFile)
	}
	t.Logf("Replayed Codex %s: %d total events, breakdown: %+v", filepath.Base(targetFile), totalEvents, typeCounts)
}

func TestRealDataQoderPlayback(t *testing.T) {
	home, err := os.UserHomeDir()
	if err != nil {
		t.Skip("no home dir")
	}
	projectsRoot := filepath.Join(home, ".qoder", "projects")
	var targetFile string
	_ = filepath.WalkDir(projectsRoot, func(path string, d os.DirEntry, err error) error {
		if err != nil || d.IsDir() || filepath.Ext(path) != ".jsonl" {
			return nil
		}
		targetFile = path
		return filepath.SkipAll
	})
	if targetFile == "" {
		t.Skip("no real qoder sessions found")
	}

	f, err := os.Open(targetFile)
	if err != nil {
		t.Fatal(err)
	}
	defer f.Close()

	parser := newParser("qoder")
	scanner := bufio.NewScanner(f)
	var totalEvents int
	typeCounts := make(map[string]int)

	for scanner.Scan() {
		line := scanner.Bytes()
		events := parser.Parse(line)
		for _, e := range events {
			totalEvents++
			typeCounts[e.Type]++
			canon := api.CanonicalAgentEventFromObservation(e, "test-stream", "test-exec", uint64(totalEvents), time.Now())
			if canon.Type == "" {
				t.Fatalf("empty canonical type for event: %#v", e)
			}
		}
	}
	if err := scanner.Err(); err != nil {
		t.Fatal(err)
	}
	if totalEvents == 0 {
		t.Fatalf("expected events parsed from real qoder session %s, got 0", targetFile)
	}
	t.Logf("Replayed Qoder %s: %d total events, breakdown: %+v", filepath.Base(targetFile), totalEvents, typeCounts)
}

func TestRealDataPiPlayback(t *testing.T) {
	home, err := os.UserHomeDir()
	if err != nil {
		t.Skip("no home dir")
	}
	sessionsRoot := filepath.Join(home, ".pi", "agent", "sessions")
	var targetFile string
	_ = filepath.WalkDir(sessionsRoot, func(path string, d os.DirEntry, err error) error {
		if err != nil || d.IsDir() || filepath.Ext(path) != ".jsonl" {
			return nil
		}
		targetFile = path
		return filepath.SkipAll
	})
	if targetFile == "" {
		t.Skip("no real pi sessions found")
	}

	f, err := os.Open(targetFile)
	if err != nil {
		t.Fatal(err)
	}
	defer f.Close()

	parser := newParser("pi")
	scanner := bufio.NewScanner(f)
	var totalEvents int
	typeCounts := make(map[string]int)

	for scanner.Scan() {
		line := scanner.Bytes()
		events := parser.Parse(line)
		for _, e := range events {
			totalEvents++
			typeCounts[e.Type]++
			canon := api.CanonicalAgentEventFromObservation(e, "test-stream", "test-exec", uint64(totalEvents), time.Now())
			if canon.Type == "" {
				t.Fatalf("empty canonical type for event: %#v", e)
			}
		}
	}
	if err := scanner.Err(); err != nil {
		t.Fatal(err)
	}
	if totalEvents == 0 {
		t.Fatalf("expected events parsed from real pi session %s, got 0", targetFile)
	}
	t.Logf("Replayed Pi %s: %d total events, breakdown: %+v", filepath.Base(targetFile), totalEvents, typeCounts)
}

func TestRealDataOpenCodePlayback(t *testing.T) {
	dbPath := OpenCodeDatabasePath("")
	if _, err := os.Stat(dbPath); err != nil {
		t.Skip("no real opencode.db found")
	}

	reader := sqliteOpenCodeReader{databasePath: dbPath}
	sessions, err := findSQLiteOpenCodeSessions(context.Background(), dbPath, "", time.Time{}, "")
	if err != nil || len(sessions) == 0 {
		t.Skip("no opencode sessions in db")
	}
	sessionID := sessions[0].ID

	messages, err := reader.ReadMessages(context.Background(), sessionID, 0)
	if err != nil {
		t.Fatal(err)
	}
	if len(messages) == 0 {
		t.Skip("session has no messages")
	}

	parser := newParser("opencode")
	var totalEvents int
	typeCounts := make(map[string]int)

	for _, msg := range messages {
		envelope, complete := openCodeEnvelopeFromSource(msg)
		if !complete || envelope.MessageID == "" {
			continue
		}
		data, err := json.Marshal(envelope)
		if err != nil {
			continue
		}
		events := parser.Parse(data)
		for _, e := range events {
			totalEvents++
			typeCounts[e.Type]++
			canon := api.CanonicalAgentEventFromObservation(e, "test-stream", "test-exec", uint64(totalEvents), time.Now())
			if canon.Type == "" {
				t.Fatalf("empty canonical type for event: %#v", e)
			}
		}
	}
	if totalEvents == 0 {
		t.Fatalf("expected events parsed from opencode session %s, got 0", sessionID)
	}
	t.Logf("Replayed OpenCode %s: %d total events, breakdown: %+v", sessionID, totalEvents, typeCounts)
}

func TestDiffAndDiagnosticsNormalization_Claude(t *testing.T) {
	parser := newParser("claude")
	line := `{"type":"tool_result","timestamp":"2026-09-06T10:00:00Z","tool_name":"edit","tool_output":{"filediff":{"file":"/test/app.go","additions":5,"deletions":2},"diff":"--- a/app.go\n+++ b/app.go\n@@ -1,3 +1,6 @@\n+line1\n+line2\n-old\n","diagnostics":{"/test/app.go":[{"range":{"start":{"line":10,"character":2},"end":{"line":10,"character":8}},"severity":1,"message":"syntax error","source":"compiler","code":"syntax"}]}}}`
	events := parser.Parse([]byte(line))
	if len(events) < 3 {
		t.Fatalf("expected tool_output, diff, and diagnostics events, got %d", len(events))
	}

	var foundDiff, foundDiag bool
	for _, e := range events {
		if e.Type == "diff" {
			foundDiff = true
			if e.Payload["file"] != "/test/app.go" || e.Payload["additions"] != 5 || e.Payload["deletions"] != 2 {
				t.Fatalf("unexpected diff payload: %+v", e.Payload)
			}
			canon := api.CanonicalAgentEventFromObservation(e, "stream-1", "exec-1", 1, time.Now())
			if canon.Type != "diff.updated" {
				t.Fatalf("canonical diff type = %q, want diff.updated", canon.Type)
			}
		}
		if e.Type == "diagnostics" {
			foundDiag = true
			diags, ok := e.Payload["diagnostics"].([]api.AgentDiagnostic)
			if !ok || len(diags) == 0 {
				t.Fatalf("expected diagnostics slice in payload, got %+v", e.Payload)
			}
			if diags[0].Severity != "error" || diags[0].Line != 10 || diags[0].Message != "syntax error" {
				t.Fatalf("unexpected diagnostic item: %+v", diags[0])
			}
			canon := api.CanonicalAgentEventFromObservation(e, "stream-1", "exec-1", 2, time.Now())
			if canon.Type != "diagnostics.updated" {
				t.Fatalf("canonical diagnostics type = %q, want diagnostics.updated", canon.Type)
			}
		}
	}
	if !foundDiff || !foundDiag {
		t.Fatalf("foundDiff=%v, foundDiag=%v, want both true", foundDiff, foundDiag)
	}
}

func TestDiffNormalization_Codex(t *testing.T) {
	parser := newParser("codex")
	line := `{"timestamp":"2026-09-06T10:00:00Z","type":"event_msg","payload":{"type":"patch_apply_end","call_id":"call_123","changes":{"/test/server.go":{"type":"update","unified_diff":"--- a/server.go\n+++ b/server.go\n@@ -1,2 +1,4 @@\n+import \"fmt\"\n+func Run() {}\n-func Old() {}\n"}}}}`
	events := parser.Parse([]byte(line))
	if len(events) != 1 || events[0].Type != "diff" {
		t.Fatalf("expected 1 diff event, got %+v", events)
	}
	diffEvent := events[0]
	if diffEvent.Payload["file"] != "/test/server.go" {
		t.Fatalf("unexpected file: %+v", diffEvent.Payload)
	}
	if diffEvent.Payload["additions"] != 2 || diffEvent.Payload["deletions"] != 1 {
		t.Fatalf("unexpected adds/dels: %+v", diffEvent.Payload)
	}
	canon := api.CanonicalAgentEventFromObservation(diffEvent, "stream-1", "exec-1", 1, time.Now())
	if canon.Type != "diff.updated" {
		t.Fatalf("canonical type = %q, want diff.updated", canon.Type)
	}
}

func TestDiffNormalization_Pi(t *testing.T) {
	parser := newParser("pi")
	line := `{"type":"message","id":"m1","timestamp":"2026-09-06T10:00:00Z","message":{"role":"toolResult","toolCallId":"c1","toolName":"edit","content":"ok","details":{"diff":"--- a/main.go\n+++ b/main.go\n+new line\n-old line\n"}}}`
	events := parser.Parse([]byte(line))
	if len(events) < 2 {
		t.Fatalf("expected tool_output and diff events, got %d", len(events))
	}
	var foundDiff bool
	for _, e := range events {
		if e.Type == "diff" {
			foundDiff = true
			if e.Payload["additions"] != 1 || e.Payload["deletions"] != 1 {
				t.Fatalf("unexpected diff payload: %+v", e.Payload)
			}
			canon := api.CanonicalAgentEventFromObservation(e, "stream-1", "exec-1", 1, time.Now())
			if canon.Type != "diff.updated" {
				t.Fatalf("canonical type = %q, want diff.updated", canon.Type)
			}
		}
	}
	if !foundDiff {
		t.Fatal("diff event not found in pi output")
	}
}

func TestQueueNormalization_Claude(t *testing.T) {
	parser := newParser("claude")
	parse := func(line string) []api.AgentEvent {
		t.Helper()
		return parser.Parse([]byte(line))
	}
	queueEvent := func(events []api.AgentEvent, action, queueID string) api.AgentEvent {
		t.Helper()
		if len(events) != 1 || events[0].Type != "queue" {
			t.Fatalf("expected 1 queue event, got %+v", events)
		}
		if events[0].Payload["action"] != action || events[0].Payload["queueId"] != queueID {
			t.Fatalf("payload = %+v, want action %q queueId %q", events[0].Payload, action, queueID)
		}
		return events[0]
	}

	first := queueEvent(parse(`{"type":"queue-operation","operation":"enqueue","timestamp":"2026-09-01T10:10:48.592Z","sessionId":"sess-123","content":"Please check line 10"}`), "enqueue", "claude-queue-1")
	if first.Payload["content"] != "Please check line 10" || first.Payload["state"] != "queued" {
		t.Fatalf("unexpected enqueue payload: %+v", first.Payload)
	}
	canon := api.CanonicalAgentEventFromObservation(first, "stream-1", "exec-1", 1, time.Now())
	if canon.Type != "queue.updated" {
		t.Fatalf("canonical type = %q, want queue.updated", canon.Type)
	}
	queueEvent(parse(`{"type":"queue-operation","operation":"enqueue","timestamp":"2026-09-01T10:10:50.000Z","sessionId":"sess-123","content":"Second"}`), "enqueue", "claude-queue-2")

	// A prompt absorbed mid-turn is removed by content, out of FIFO order.
	removed := queueEvent(parse(`{"type":"queue-operation","operation":"remove","reason":"absorbed_mid_turn","timestamp":"2026-09-01T10:12:07.407Z","sessionId":"sess-123","content":"Second"}`), "dequeue", "claude-queue-2")
	if removed.Payload["state"] != "dequeued" {
		t.Fatalf("unexpected remove payload: %+v", removed.Payload)
	}
	// A dequeue names nothing; it takes the front of the queue.
	queueEvent(parse(`{"type":"queue-operation","operation":"dequeue","timestamp":"2026-09-01T10:12:08.000Z","sessionId":"sess-123"}`), "dequeue", "claude-queue-1")
	if events := parse(`{"type":"queue-operation","operation":"dequeue","timestamp":"2026-09-01T10:12:09.000Z","sessionId":"sess-123"}`); len(events) != 0 {
		t.Fatalf("dequeue on an empty queue emitted %+v", events)
	}

	// Claude records delivery of a queued prompt after the dequeue/remove row;
	// it must not reopen the queue.
	if events := parse(`{"parentUuid":"p1","type":"attachment","uuid":"att-1","timestamp":"2026-09-01T10:12:10.000Z","attachment":{"type":"queued_command","prompt":"Second"}}`); len(events) != 0 {
		t.Fatalf("queued_command attachment emitted %+v", events)
	}
}

func TestQueueNormalization_Qoder(t *testing.T) {
	parser := newParser("qoder")
	line := `{"type":"attachment","uuid":"qatt-1","timestamp":"2026-09-01T10:10:48.592Z","attachment":{"type":"queued_command","prompt":"Qoder buffered command"}}`
	if events := parser.Parse([]byte(line)); len(events) != 0 {
		t.Fatalf("queued_command attachment emitted %+v", events)
	}
}

func TestQueuePolling_Codex(t *testing.T) {
	tempDir := t.TempDir()
	dbPath := filepath.Join(tempDir, "queue_1.sqlite")

	db, err := sql.Open("sqlite3", dbPath)
	if err != nil {
		t.Fatalf("open sqlite: %v", err)
	}
	defer db.Close()

	_, err = db.Exec(`CREATE TABLE queued_items (
		id TEXT PRIMARY KEY NOT NULL,
		thread_id TEXT NOT NULL,
		payload_json TEXT NOT NULL,
		queue_order INTEGER NOT NULL,
		created_at_ms INTEGER NOT NULL,
		updated_at_ms INTEGER NOT NULL
	);`)
	if err != nil {
		t.Fatalf("create table: %v", err)
	}

	threadID := "thread-test-123"
	_, err = db.Exec(
		"INSERT INTO queued_items (id, thread_id, payload_json, queue_order, created_at_ms, updated_at_ms) VALUES (?, ?, ?, ?, ?, ?)",
		"item-1", threadID, `[{"type":"text","text":"Please optimize the build script"}]`, 0, 1788581900000, 1788581900000,
	)
	if err != nil {
		t.Fatalf("insert queued item: %v", err)
	}

	p := newCodexParser(maxEventContent)
	p.SetThreadID(threadID)
	p.SetQueueDBPath(dbPath)

	// Poll 1: should observe enqueue
	events := p.PollEvents()
	if len(events) != 1 || events[0].Type != "queue" {
		t.Fatalf("expected 1 queue event on poll, got %+v", events)
	}
	if events[0].Payload["action"] != "enqueue" || events[0].Payload["content"] != "Please optimize the build script" {
		t.Fatalf("unexpected payload: %+v", events[0].Payload)
	}
	if events[0].Payload["state"] != "queued" || events[0].Payload["queueId"] != "item-1" {
		t.Fatalf("unexpected state/id: %+v", events[0].Payload)
	}
	if got := events[0].Timestamp.UnixMilli(); got != 1788581900000 {
		t.Fatalf("queue timestamp = %d, want created_at_ms", got)
	}

	canon := api.CanonicalAgentEventFromObservation(events[0], "stream-1", "exec-1", 1, time.Now())
	if canon.Type != "queue.updated" {
		t.Fatalf("canonical type = %q, want queue.updated", canon.Type)
	}

	// Poll 2: no changes, should return nil
	eventsEmpty := p.PollEvents()
	if len(eventsEmpty) != 0 {
		t.Fatalf("expected 0 events on unchanged poll, got %+v", eventsEmpty)
	}

	// Remove item (simulating Codex popping the message for execution)
	_, err = db.Exec("DELETE FROM queued_items WHERE id = ?", "item-1")
	if err != nil {
		t.Fatalf("delete queued item: %v", err)
	}

	// Poll 3: should observe dequeue
	eventsDequeue := p.PollEvents()
	if len(eventsDequeue) != 1 || eventsDequeue[0].Type != "queue" {
		t.Fatalf("expected 1 queue dequeue event, got %+v", eventsDequeue)
	}
	if eventsDequeue[0].Payload["action"] != "dequeue" || eventsDequeue[0].Payload["state"] != "dequeued" {
		t.Fatalf("unexpected dequeue payload: %+v", eventsDequeue[0].Payload)
	}
}

func TestCodexThreadIDFromTranscriptPath(t *testing.T) {
	const id = "019efdff-7955-7851-9d59-07134cc1db3b"
	if got := codexThreadIDFromTranscriptPath("/tmp/rollout-2026-06-25T16-57-18-" + id + ".jsonl"); got != id {
		t.Fatalf("thread ID = %q, want %q", got, id)
	}
	if got := codexThreadIDFromTranscriptPath("/tmp/rollout-fixture.jsonl"); got != "fixture" {
		t.Fatalf("fixture thread ID = %q, want fixture", got)
	}
	if got := codexThreadIDFromTranscriptPath("/tmp/transcript.jsonl"); got != "" {
		t.Fatalf("non-Codex path produced thread ID %q", got)
	}
}

func TestToolDetailNamesTheSkillAToolCallUses(t *testing.T) {
	event := api.AgentEvent{
		Type:      "tool_call",
		Provider:  "claude",
		ToolName:  "Skill",
		ToolInput: map[string]any{"skill": "platform-backend:observability-query", "args": "--prod"},
	}
	enrichToolSemantics(&event)
	if event.ToolKind != "skill" || event.ToolDetail != "platform-backend:observability-query" {
		t.Fatalf("kind=%q detail=%q", event.ToolKind, event.ToolDetail)
	}
	if got := api.CanonicalAgentEventFromObservation(event, "s", "s", 0, time.Now()).Payload["toolDetail"]; got != "platform-backend:observability-query" {
		t.Fatalf("canonical detail=%v", got)
	}
	event.ToolDetail = ""
	if got := api.CanonicalAgentEventFromObservation(event, "s", "s", 0, time.Now()).Payload["toolDetail"]; got != "platform-backend:observability-query" {
		t.Fatalf("canonical fallback detail=%v", got)
	}
}

func TestWatcherPokeReadsAtFastInterval(t *testing.T) {
	path := filepath.Join(t.TempDir(), "rollout-poke.jsonl")
	writeLines(t, path, `{"timestamp":"2026-08-16T10:00:00Z","type":"response_item","payload":{"type":"message","role":"assistant","content":[{"type":"output_text","text":"Hello"}]}}`)

	arrived := make(chan time.Time, 4)
	watcher := Start("session-1", "codex", path, func(events []api.AgentEvent, _ api.AgentStatus) {
		arrived <- time.Now()
	}, nil, nil)
	defer watcher.Close()
	if err := watcher.WaitReady(context.Background()); err != nil {
		t.Fatal(err)
	}
	<-arrived

	watcher.Poke()
	appended := time.Now()
	appendLine(t, path, `{"timestamp":"2026-08-16T10:00:01Z","type":"response_item","payload":{"type":"message","role":"user","content":[{"type":"input_text","text":"live"}]}}`)
	select {
	case at := <-arrived:
		// The idle interval is 500ms; after a poke the row must not wait for it.
		if delay := at.Sub(appended); delay >= 300*time.Millisecond {
			t.Fatalf("poked watcher delivered after %v", delay)
		}
	case <-time.After(3 * time.Second):
		t.Fatal("live event never arrived")
	}
}

// A provider's interruption marker only counts on a row a notice can arrive on.
// An Agent that quotes "<turn_aborted>" while explaining Codex, or whose tool
// output contains it, must keep working: rewriting model output into an
// interruption ended turns that were still running.
func TestAgentOutputQuotingAnInterruptionMarkerIsNotAnInterrupt(t *testing.T) {
	parser := newPiParser(1 << 20)
	parser.Parse([]byte(`{"type":"message","id":"u1","message":{"role":"user","content":[{"type":"text","text":"explain the abort path"}],"timestamp":1}}`))
	parser.DrainTurns()

	assistant := parser.Parse([]byte(`{"type":"message","id":"a1","message":{"role":"assistant","content":[{"type":"text","text":"Codex writes <turn_aborted> for an aborted turn."}],"stopReason":"toolUse","timestamp":2}}`))
	if len(assistant) != 1 || assistant[0].Type != "assistant" || assistant[0].StopReason != "" {
		t.Fatalf("assistant event = %#v, want untouched assistant text", assistant)
	}
	output := parser.Parse([]byte(`{"type":"message","id":"t1","message":{"role":"toolResult","toolCallId":"c1","toolName":"grep","content":[{"type":"text","text":"[Request interrupted by user]"}],"timestamp":3}}`))
	if len(output) != 1 || output[0].Type != "tool_output" || output[0].StopReason != "" {
		t.Fatalf("tool output event = %#v, want untouched tool output", output)
	}
	if got := parser.Activity(); got != api.AgentActivityWorking {
		t.Fatalf("activity = %q, want working: quoting a marker is not an interrupt", got)
	}
	for _, turn := range parser.DrainTurns() {
		if turn.Status != api.AgentTurnStarted {
			t.Fatalf("turns = %#v, want no terminal boundary", turn)
		}
	}
}

// The same marker on a provider notice row still ends the turn.
func TestProviderInterruptionNoticeStillEndsTheTurn(t *testing.T) {
	parser := newPiParser(1 << 20)
	parser.Parse([]byte(`{"type":"message","id":"u1","message":{"role":"user","content":[{"type":"text","text":"go"}],"timestamp":1}}`))
	parser.DrainTurns()
	// pi never writes this row itself; it stands in for the Codex synthetic user
	// message so the notice path is covered for every provider's canonicalizer.
	events := parser.observe([]api.AgentEvent{{
		Provider: "codex",
		Type:     "user",
		Role:     "user",
		Content:  "<turn_aborted>\nThe user interrupted the previous turn on purpose.",
	}})
	if len(events) != 1 || events[0].Type != "system" || events[0].StopReason != "interrupted" {
		t.Fatalf("notice events = %#v, want a system interruption", events)
	}
	if got := parser.Activity(); got != api.AgentActivityReady {
		t.Fatalf("activity = %q, want ready", got)
	}
}
