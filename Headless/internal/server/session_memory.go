package server

import (
	"context"
	"errors"
	"fmt"
	"io"
	"os"
	"path/filepath"
	"sort"
	"strconv"
	"strings"

	"github.com/abcdlsj/warren/Headless/internal/api"
)

// sessionHistoryMaxBytes bounds one stopped-Session output payload. The client
// message limit is far larger, but a stopped Tab only needs the last screen,
// and a bounded read keeps a long-lived Session from making a reopening cost
// megabytes.
const sessionHistoryMaxBytes = 2 << 20

// SessionHistory returns the runtime output the Host kept for one Session.
//
// An ended Session has no runtime to subscribe to, so its last output is read
// straight from the output segment Ghostline wrote while it was alive. The read
// starts at the segment's byte zero because a terminal renderer cannot begin
// halfway through an ANSI sequence; Truncated reports the bound instead of
// handing the client a suffix it would draw wrong. This is a fallback, not a
// checkpoint: BestEffort says so.
//
// A Session whose output found nothing readable still answers, with an empty
// payload, because a stopped Tab is useful without it — its Resume or Restart
// action does not depend on the screen.
func (s *Service) SessionHistory(_ context.Context, sessionID string) (api.SessionHistoryResult, error) {
	session, ok := s.durableSession(sessionID)
	if !ok {
		return api.SessionHistoryResult{}, fmt.Errorf("session not found: %s", sessionID)
	}
	result := api.SessionHistoryResult{
		Session:    session.ID,
		Lifecycle:  session.Lifecycle,
		BestEffort: true,
	}
	if session.Lifecycle == "ended" {
		result.EndReason = api.SessionEndReason(session.EndReason)
		result.EndedAt = session.EndedAt
	}
	segment := s.latestOutputSegment(session.Runtime)
	if segment == "" {
		return result, nil
	}
	payload, truncated, err := readOutputSegment(segment, sessionHistoryMaxBytes)
	if err != nil {
		s.logWarn("read stopped session output", "session", session.ID, "error", err)
		return result, nil
	}
	result.Payload = payload
	result.Bytes = len(payload)
	result.Truncated = truncated
	return result, nil
}

// durableSession finds a Session whatever its lifecycle. The ordinary Session
// lookup answers only for running Sessions, which is exactly what a stopped Tab
// must be able to see past.
func (s *Service) durableSession(sessionID string) (api.Session, bool) {
	for _, session := range s.Store.Snapshot().Sessions {
		if session.ID == sessionID {
			return session, true
		}
	}
	return api.Session{}, false
}

// latestOutputSegment names the most recent output segment Ghostline wrote for
// one runtime, or "" when it kept none.
//
// Ghostline gives every Session its own directory named after the runtime and
// appends numbered segments inside it. Only regular files are considered: the
// path is derived from Host state, but a symlink planted there must not become
// a way to read anything else.
func (s *Service) latestOutputSegment(runtimeName string) string {
	root := strings.TrimSpace(s.OutputDir)
	if root == "" || strings.TrimSpace(runtimeName) == "" {
		return ""
	}
	entries, err := os.ReadDir(root)
	if err != nil {
		return ""
	}
	type segment struct {
		path       string
		modifiedAt int64
		generation uint64
	}
	var segments []segment
	prefix := runtimeName + "-"
	for _, entry := range entries {
		if !entry.IsDir() || !strings.HasPrefix(entry.Name(), prefix) {
			continue
		}
		info, err := entry.Info()
		if err != nil {
			continue
		}
		files, err := os.ReadDir(filepath.Join(root, entry.Name()))
		if err != nil {
			continue
		}
		for _, file := range files {
			if !file.Type().IsRegular() {
				continue
			}
			number := strings.TrimSuffix(file.Name(), ".out")
			if number == file.Name() {
				continue
			}
			generation, err := strconv.ParseUint(number, 10, 64)
			if err != nil {
				continue
			}
			segments = append(segments, segment{
				path:       filepath.Join(root, entry.Name(), file.Name()),
				modifiedAt: info.ModTime().UnixNano(),
				generation: generation,
			})
		}
	}
	if len(segments) == 0 {
		return ""
	}
	sort.Slice(segments, func(left, right int) bool {
		if segments[left].modifiedAt != segments[right].modifiedAt {
			return segments[left].modifiedAt < segments[right].modifiedAt
		}
		return segments[left].generation < segments[right].generation
	})
	return segments[len(segments)-1].path
}

// readOutputSegment reads one segment from its first byte, up to limit. It
// reports whether the segment was longer than the limit.
func readOutputSegment(path string, limit int64) ([]byte, bool, error) {
	file, err := os.Open(path)
	if err != nil {
		return nil, false, err
	}
	defer func() { _ = file.Close() }()
	info, err := file.Stat()
	if err != nil {
		return nil, false, err
	}
	if !info.Mode().IsRegular() {
		return nil, false, errors.New("output segment is not a regular file")
	}
	size := info.Size()
	read := size
	if read > limit {
		read = limit
	}
	payload := make([]byte, read)
	if _, err := io.ReadFull(file, payload); err != nil && !errors.Is(err, io.ErrUnexpectedEOF) {
		return nil, false, err
	}
	return payload, size > limit, nil
}

// ResumeSession continues an ended Agent Session's provider conversation in a
// new running Session.
//
// The ended record is kept as history and marked superseded: a resume never
// revives a runtime generation, never sends the old screen its input, and never
// lets the superseded stopped Tab return after its continuation ends or closes.
// The new Session keeps the conversation binding, the workspace, the title, and
// the pin, and records what it continued.
func (s *Service) ResumeSession(ctx context.Context, sessionID string) (api.Session, error) {
	session, ok := s.durableSession(sessionID)
	if !ok {
		return api.Session{}, fmt.Errorf("session not found: %s", sessionID)
	}
	if session.Lifecycle == "running" {
		return api.Session{}, fmt.Errorf("session %s is still running", sessionID)
	}
	if successor := strings.TrimSpace(session.SupersededBySessionID); successor != "" {
		return api.Session{}, fmt.Errorf("session %s was already continued by %s", sessionID, successor)
	}
	if session.Kind == sessionKindBrowser || isACPSession(session) {
		return api.Session{}, fmt.Errorf("session %s has no terminal Agent conversation to resume", sessionID)
	}
	conversationID := strings.TrimSpace(session.AgentSessionID)
	if conversationID == "" {
		return api.Session{}, fmt.Errorf("session %s has no Agent conversation to resume", sessionID)
	}
	if session.WorkspaceID == "" {
		return api.Session{}, fmt.Errorf("session %s has no workspace to resume in", sessionID)
	}
	command, kind, err := resumeCommand(session, conversationID)
	if err != nil {
		return api.Session{}, err
	}
	// One running Session owns a provider conversation at a time. Two writers on
	// one transcript are not recoverable, so this is refused rather than merged.
	// The check below answers the ordinary case; createSessionWith repeats it
	// inside the state transaction, which is what closes the window between two
	// resumes that pass this loop at the same moment.
	for _, other := range s.Store.Snapshot().Sessions {
		if other.ID == session.ID || other.Lifecycle != "running" {
			continue
		}
		if strings.EqualFold(strings.TrimSpace(other.AgentSessionID), conversationID) {
			return api.Session{}, fmt.Errorf("another Session already continues this conversation: %s", other.ID)
		}
	}
	request := sessionCreateRequest{
		workspaceID:          session.WorkspaceID,
		command:              command,
		kind:                 kind,
		title:                session.CustomTitle,
		resumeAgentSessionID: conversationID,
		resumedFromSessionID: session.ID,
		pinned:               session.Pinned,
	}
	var created api.Session
	if lock := s.lockWorkspaceForSession(session.WorkspaceID); lock != nil {
		created, err = s.createSessionWith(ctx, request)
		lock.RUnlock()
	} else {
		created, err = s.createSessionWith(ctx, request)
	}
	if err != nil {
		return api.Session{}, err
	}
	s.logInfo("session resumed", "session", created.ID, "continued", session.ID, "provider", kind)
	return created, nil
}

// RestartSession starts a stopped shell or custom Session again in the same
// workspace and atomically retires the stopped record so it cannot linger
// beside or return after its replacement.
func (s *Service) RestartSession(ctx context.Context, sessionID string) (api.Session, error) {
	session, ok := s.durableSession(sessionID)
	if !ok {
		return api.Session{}, fmt.Errorf("session not found: %s", sessionID)
	}
	if session.Lifecycle == "running" {
		return api.Session{}, fmt.Errorf("session %s is still running", sessionID)
	}
	if successor := strings.TrimSpace(session.SupersededBySessionID); successor != "" {
		return api.Session{}, fmt.Errorf("session %s was already restarted by %s", sessionID, successor)
	}
	if session.Kind == sessionKindBrowser || isACPSession(session) {
		return api.Session{}, fmt.Errorf("session %s cannot be restarted", sessionID)
	}
	kind := normalizeProviderKind(session.Kind)
	if kind == "" {
		kind = "shell"
	}
	if kind != "shell" && kind != "custom" {
		return api.Session{}, fmt.Errorf("restarting a %s session is not supported", kind)
	}
	if session.WorkspaceID == "" {
		return api.Session{}, fmt.Errorf("session %s has no workspace to restart in", sessionID)
	}
	request := sessionCreateRequest{
		workspaceID:          session.WorkspaceID,
		command:              session.Command,
		kind:                 kind,
		title:                session.CustomTitle,
		resumedFromSessionID: session.ID,
		pinned:               session.Pinned,
	}
	var created api.Session
	var err error
	if lock := s.lockWorkspaceForSession(session.WorkspaceID); lock != nil {
		created, err = s.createSessionWith(ctx, request)
		lock.RUnlock()
	} else {
		created, err = s.createSessionWith(ctx, request)
	}
	if err != nil {
		return api.Session{}, err
	}
	s.logInfo("session restarted", "session", created.ID, "replaced", session.ID, "kind", kind)
	return created, nil
}

// retireSupersededSessions backfills SupersededBySessionID for any ended
// Session already continued or restarted by a newer Session in state. This
// migrates states written before supersededBy existed so closing or ending a
// successor can never resurrect an older stopped Tab.
func retireSupersededSessions(state *api.State) bool {
	if state == nil || len(state.Sessions) == 0 {
		return false
	}
	indexByID := make(map[string]int, len(state.Sessions))
	for index := range state.Sessions {
		indexByID[state.Sessions[index].ID] = index
	}
	changed := false
	for index := range state.Sessions {
		successor := state.Sessions[index]
		if targetID := strings.TrimSpace(successor.ResumedFromSessionID); targetID != "" && targetID != successor.ID {
			if targetIndex, ok := indexByID[targetID]; ok {
				target := &state.Sessions[targetIndex]
				if target.Lifecycle == "ended" && strings.TrimSpace(target.SupersededBySessionID) == "" {
					target.SupersededBySessionID = successor.ID
					changed = true
				}
			}
		}
		if successor.Lifecycle == "running" {
			conversationID := strings.TrimSpace(successor.AgentSessionID)
			if conversationID == "" {
				continue
			}
			for candidateIndex := range state.Sessions {
				candidate := &state.Sessions[candidateIndex]
				if candidate.ID == successor.ID || candidate.Lifecycle != "ended" || strings.TrimSpace(candidate.SupersededBySessionID) != "" {
					continue
				}
				if strings.EqualFold(strings.TrimSpace(candidate.AgentSessionID), conversationID) {
					candidate.SupersededBySessionID = successor.ID
					changed = true
				}
			}
		}
	}
	return changed
}

// retireSupersededAncestors marks any unretired ended ancestor chain (and ended
// records of the same conversation) superseded by session before session ends
// or is deleted.
func retireSupersededAncestors(state *api.State, session api.Session) bool {
	if state == nil || len(state.Sessions) == 0 {
		return false
	}
	indexByID := make(map[string]int, len(state.Sessions))
	for index := range state.Sessions {
		indexByID[state.Sessions[index].ID] = index
	}
	changed := false
	seen := map[string]struct{}{session.ID: {}}
	currentID := strings.TrimSpace(session.ResumedFromSessionID)
	successorID := session.ID
	for currentID != "" {
		if _, visited := seen[currentID]; visited {
			break
		}
		seen[currentID] = struct{}{}
		targetIndex, ok := indexByID[currentID]
		if !ok {
			break
		}
		target := &state.Sessions[targetIndex]
		if target.Lifecycle == "ended" && strings.TrimSpace(target.SupersededBySessionID) == "" {
			target.SupersededBySessionID = successorID
			changed = true
		}
		successorID = target.ID
		currentID = strings.TrimSpace(target.ResumedFromSessionID)
	}
	if conversationID := strings.TrimSpace(session.AgentSessionID); conversationID != "" && strings.TrimSpace(session.ResumedFromSessionID) != "" {
		for index := range state.Sessions {
			candidate := &state.Sessions[index]
			if candidate.ID == session.ID || candidate.Lifecycle != "ended" || strings.TrimSpace(candidate.SupersededBySessionID) != "" {
				continue
			}
			if strings.EqualFold(strings.TrimSpace(candidate.AgentSessionID), conversationID) {
				candidate.SupersededBySessionID = session.ID
				changed = true
			}
		}
	}
	return changed
}

// resumeTarget is how one provider's TUI continues a named conversation.
type resumeTarget struct {
	executable string
	// arguments is a printf template whose single verb is the conversation ID.
	arguments string
}

// resumeTargets lists the provider TUIs Warren can continue. It deliberately
// holds only providers whose CLI takes a conversation ID on the command line:
// a provider Warren cannot name a conversation for has no resume, and guessing
// one from the old command would replay an arbitrary shell string.
var resumeTargets = map[string]resumeTarget{
	"claude":   {executable: "claude", arguments: "--resume %s"},
	"codex":    {executable: "codex", arguments: "resume %s"},
	"opencode": {executable: "opencode", arguments: "--session %s"},
	"pi":       {executable: "pi", arguments: "--session %s"},
}

// resumeCommand builds the display command that continues one conversation and
// reports the provider family it belongs to.
//
// The executable is preserved from the original launch when it is the provider
// under a user-chosen name (`codex-opgo`), because that name is how the Session
// was started. Nothing else of the old command is reused: the initial prompt and
// any continuation flags belong to the launch that already happened.
func resumeCommand(session api.Session, conversationID string) (string, string, error) {
	provider := agentProviderForKind(session.Kind)
	if provider == "" {
		// A shell or custom Session can be promoted to an Agent after launch;
		// its provider is then the durable binding rather than its kind.
		provider = agentProviderForKind(session.AgentProvider)
	}
	target, ok := resumeTargets[provider]
	if !ok {
		return "", "", fmt.Errorf("resuming a %s conversation is not supported", provider)
	}
	if !acpConversationIDPattern.MatchString(conversationID) {
		return "", "", fmt.Errorf("conversation ID %q cannot be resumed", conversationID)
	}
	executable := target.executable
	if name := launchExecutable(session.Command); name != "" && strings.HasPrefix(name, provider) {
		executable = name
	}
	return executable + " " + fmt.Sprintf(target.arguments, conversationID), provider, nil
}

// launchExecutable is the program word of a launch command, or "" when the
// command starts with shell syntax instead of a program.
func launchExecutable(command string) string {
	fields := strings.Fields(strings.TrimSpace(command))
	if len(fields) == 0 {
		return ""
	}
	word := fields[0]
	if strings.ContainsAny(word, "|&;<>()$`\\\"'") {
		return ""
	}
	name := filepath.Base(word)
	if name == "" || strings.HasPrefix(name, "-") {
		return ""
	}
	return name
}
