package server

import (
	"bytes"
	"fmt"
	"net/url"
	"strconv"
	"strings"
	"time"

	"github.com/abcdlsj/warren/Headless/internal/api"
)

const (
	shellTimelineMaxRecords     = 50
	shellTimelineMaxOutputBytes = 64 * 1024
	shellTimelineMaxInputBytes  = 4096
	shellTimelineMaxOSCBytes    = 8192
)

type shellScanState uint8

const (
	shellScanNormal shellScanState = iota
	shellScanESC
	shellScanOSC
	shellScanOSCESC
)

type shellCommandEntry struct {
	id              string
	command         string
	directory       string
	exitCode        *int
	startedAt       time.Time
	finishedAt      *time.Time
	durationMs      *int64
	running         bool
	rawOutput       []byte
	totalBytes      int
	outputTruncated bool
}

func (e *shellCommandEntry) appendOutput(p []byte) {
	if len(p) == 0 {
		return
	}
	e.totalBytes += len(p)
	if len(p) >= shellTimelineMaxOutputBytes {
		e.rawOutput = append(e.rawOutput[:0], p[len(p)-shellTimelineMaxOutputBytes:]...)
		e.outputTruncated = true
		return
	}
	if len(e.rawOutput)+len(p) <= shellTimelineMaxOutputBytes {
		e.rawOutput = append(e.rawOutput, p...)
		return
	}
	overflow := len(e.rawOutput) + len(p) - shellTimelineMaxOutputBytes
	copy(e.rawOutput, e.rawOutput[overflow:])
	e.rawOutput = append(e.rawOutput[:len(e.rawOutput)-overflow], p...)
	e.outputTruncated = true
}

func (e *shellCommandEntry) toRecord() api.ShellCommandRecord {
	record := api.ShellCommandRecord{
		ID:              e.id,
		Command:         e.command,
		Directory:       e.directory,
		StartedAt:       e.startedAt,
		Running:         e.running,
		OutputBytes:     e.totalBytes,
		OutputTruncated: e.outputTruncated,
	}
	if e.exitCode != nil {
		code := *e.exitCode
		record.ExitCode = &code
	}
	if e.finishedAt != nil {
		at := *e.finishedAt
		record.FinishedAt = &at
	}
	if e.durationMs != nil {
		ms := *e.durationMs
		record.DurationMs = &ms
	}
	return record
}

// shellTimeline tracks OSC 133 command execution boundaries, timing, and a
// bounded per-command output ring for one terminal Session.
//
// Callers serialize access through the owning outputSession's mutex; the type
// holds no lock of its own.
type shellTimeline struct {
	state           shellScanState
	oscBuf          []byte
	seen            bool
	atPrompt        bool
	inInput         bool
	inputBuf        []byte
	pendingCommand  string
	currentDir      string
	nextSeq         uint64
	active          *shellCommandEntry
	history         []*shellCommandEntry
	lastCommand     string
	lastExitCode    *int
	lastExitAt      *time.Time
	lastDurationMs  *int64
}

func newShellTimeline() *shellTimeline {
	return &shellTimeline{}
}

func (o *outputSession) observeShellTimeline(data []byte, now time.Time) bool {
	if o.shellTimeline == nil {
		o.shellTimeline = newShellTimeline()
	}
	return o.shellTimeline.observe(data, now)
}

func (t *shellTimeline) observe(data []byte, now time.Time) bool {
	if len(data) == 0 {
		return false
	}
	if now.IsZero() {
		now = time.Now().UTC()
	}
	changed := false
	i := 0
	for i < len(data) {
		switch t.state {
		case shellScanNormal:
			nextESC := bytes.IndexByte(data[i:], 0x1b)
			if nextESC < 0 {
				t.emitBytes(data[i:])
				return changed
			}
			if nextESC > 0 {
				t.emitBytes(data[i : i+nextESC])
			}
			i += nextESC + 1
			t.state = shellScanESC

		case shellScanESC:
			b := data[i]
			i++
			if b == ']' {
				t.oscBuf = t.oscBuf[:0]
				t.state = shellScanOSC
			} else {
				t.emitBytes([]byte{0x1b, b})
				t.state = shellScanNormal
			}

		case shellScanOSC:
			b := data[i]
			i++
			switch {
			case b == 0x07:
				if t.handleOSC(t.oscBuf, now) {
					changed = true
				}
				t.oscBuf = t.oscBuf[:0]
				t.state = shellScanNormal
			case b == 0x1b:
				t.state = shellScanOSCESC
			case b < 0x20:
				t.oscBuf = t.oscBuf[:0]
				t.state = shellScanNormal
			default:
				if len(t.oscBuf) < shellTimelineMaxOSCBytes {
					t.oscBuf = append(t.oscBuf, b)
				} else {
					t.oscBuf = t.oscBuf[:0]
					t.state = shellScanNormal
				}
			}

		case shellScanOSCESC:
			b := data[i]
			i++
			switch b {
			case '\\':
				if t.handleOSC(t.oscBuf, now) {
					changed = true
				}
				t.oscBuf = t.oscBuf[:0]
				t.state = shellScanNormal
			case ']':
				t.oscBuf = t.oscBuf[:0]
				t.state = shellScanOSC
			default:
				t.oscBuf = t.oscBuf[:0]
				t.emitBytes([]byte{0x1b, b})
				t.state = shellScanNormal
			}
		}
	}
	return changed
}

func (t *shellTimeline) emitBytes(p []byte) {
	if len(p) == 0 {
		return
	}
	if t.active != nil {
		t.active.appendOutput(p)
		return
	}
	if t.inInput {
		remaining := shellTimelineMaxInputBytes - len(t.inputBuf)
		if remaining > 0 {
			if len(p) > remaining {
				p = p[:remaining]
			}
			t.inputBuf = append(t.inputBuf, p...)
		}
	}
}

func (t *shellTimeline) handleOSC(body []byte, now time.Time) bool {
	prefix, rest, found := bytes.Cut(body, []byte(";"))
	if !found {
		return false
	}
	switch string(prefix) {
	case "7":
		if dir := parseOSC7Directory(string(rest)); dir != "" {
			t.currentDir = dir
		}
		return false
	case "633":
		return t.handleOSC633(string(rest))
	case "133":
		return t.handleOSC133(string(rest), now)
	default:
		return false
	}
}

func (t *shellTimeline) handleOSC633(rest string) bool {
	if strings.HasPrefix(rest, "E;") {
		cmd := strings.TrimSpace(strings.SplitN(rest[2:], ";", 2)[0])
		if cmd != "" {
			t.pendingCommand = unescapeOSC633(cmd)
		}
	}
	return false
}

func (t *shellTimeline) handleOSC133(rest string, now time.Time) bool {
	if rest == "" {
		return false
	}
	marker, extra, _ := strings.Cut(rest, ";")
	switch marker {
	case "A":
		wasSeen := t.seen
		wasPrompt := t.atPrompt
		t.seen = true
		t.atPrompt = true
		t.inInput = false
		t.inputBuf = t.inputBuf[:0]
		t.pendingCommand = ""
		if t.active != nil {
			// A new prompt started without a preceding 133;D (for example after
			// a shell reset); close the dangling entry without an exit code.
			t.finishActive(nil, now)
			return true
		}
		return !wasSeen || !wasPrompt

	case "B":
		wasSeen := t.seen
		wasPrompt := t.atPrompt
		t.seen = true
		t.atPrompt = true
		t.inInput = true
		t.inputBuf = t.inputBuf[:0]
		return !wasSeen || !wasPrompt

	case "C":
		t.seen = true
		t.atPrompt = false
		t.inInput = false
		if t.active != nil {
			t.finishActive(nil, now)
		}
		cmd := parseOSC133Command(extra)
		if cmd == "" {
			cmd = strings.TrimSpace(t.pendingCommand)
		}
		if cmd == "" {
			cmd = cleanTypedCommand(t.inputBuf)
		}
		t.inputBuf = t.inputBuf[:0]
		t.pendingCommand = ""
		t.nextSeq++
		t.active = &shellCommandEntry{
			id:        fmt.Sprintf("cmd-%d", t.nextSeq),
			command:   cmd,
			directory: t.currentDir,
			startedAt: now,
			running:   true,
		}
		return true

	case "D":
		t.seen = true
		t.atPrompt = true
		t.inInput = false
		t.inputBuf = t.inputBuf[:0]
		exitCode := parseOSC133ExitCode(extra)
		if t.active != nil {
			t.finishActive(exitCode, now)
			return true
		}
		// 133;D without a matching 133;C (for example, shell was already running
		// when Host attached). Record exit status & timestamp so shell state
		// stays accurate.
		at := now
		t.lastExitAt = &at
		if exitCode != nil {
			code := *exitCode
			t.lastExitCode = &code
		}
		return true
	}
	return false
}

func (t *shellTimeline) finishActive(exitCode *int, now time.Time) {
	entry := t.active
	t.active = nil
	if entry == nil {
		return
	}
	entry.running = false
	finished := now
	entry.finishedAt = &finished
	dur := finished.Sub(entry.startedAt).Milliseconds()
	if dur < 0 {
		dur = 0
	}
	entry.durationMs = &dur
	if exitCode != nil {
		code := *exitCode
		entry.exitCode = &code
		t.lastExitCode = &code
	} else {
		t.lastExitCode = nil
	}
	t.lastExitAt = &finished
	t.lastDurationMs = &dur
	if entry.command != "" {
		t.lastCommand = entry.command
	}
	t.history = append(t.history, entry)
	if len(t.history) > shellTimelineMaxRecords {
		copy(t.history, t.history[len(t.history)-shellTimelineMaxRecords:])
		t.history = t.history[:shellTimelineMaxRecords]
	}
}

func (t *shellTimeline) enrichCommandNames(runningCmd, lastCmd, dir string) {
	if t.active != nil {
		if runningCmd != "" {
			t.active.command = runningCmd
		}
		if t.active.directory == "" && dir != "" {
			t.active.directory = dir
		}
	}
	if len(t.history) > 0 {
		latest := t.history[len(t.history)-1]
		if lastCmd != "" && latest.command == "" {
			latest.command = lastCmd
		}
		if dir != "" && latest.directory == "" {
			latest.directory = dir
		}
		if lastCmd != "" {
			t.lastCommand = lastCmd
		}
	}
}

// mergeShellTimeline enriches a Session's roster Shell projection with
// Host-tracked OSC 133 timing (StartedAt, LastDurationMs) and falls back to the
// Host's own scanner when runtime metadata has not yet reported OSC 133.
func (s *Service) mergeShellTimeline(sessionID string, existing *api.SessionShell, directory string) *api.SessionShell {
	s.outputMu.Lock()
	outputSession := s.outputs[sessionID]
	s.outputMu.Unlock()
	if outputSession == nil {
		return existing
	}
	outputSession.mu.Lock()
	defer outputSession.mu.Unlock()
	t := outputSession.shellTimeline
	if t == nil || !t.seen {
		return existing
	}
	if existing != nil {
		t.enrichCommandNames(existing.RunningCommand, existing.LastCommand, directory)
	} else if directory != "" {
		t.enrichCommandNames("", "", directory)
	}
	merged := existing
	if merged == nil {
		merged = &api.SessionShell{
			AtPrompt: t.atPrompt,
		}
	}
	if t.active != nil {
		started := t.active.startedAt
		merged.StartedAt = &started
		if merged.RunningCommand == "" {
			merged.RunningCommand = t.active.command
		}
	}
	if merged.LastCommand == "" && t.lastCommand != "" {
		merged.LastCommand = t.lastCommand
	}
	if merged.LastExitCode == nil && t.lastExitCode != nil {
		code := *t.lastExitCode
		merged.LastExitCode = &code
	}
	if merged.LastExitAt == nil && t.lastExitAt != nil {
		at := *t.lastExitAt
		merged.LastExitAt = &at
	}
	if t.lastDurationMs != nil {
		ms := *t.lastDurationMs
		merged.LastDurationMs = &ms
	}
	return merged
}

// sessionShellState returns the effective OSC 133 shell state for one running
// session by combining Ghostline metadata and the Host's OSC 133 timeline.
func (s *Service) sessionShellState(sessionID string) *api.SessionShell {
	var existing *api.SessionShell
	var directory string
	if s.metadataCache != nil {
		if metadata, ok := s.metadataCache.get(sessionID); ok {
			existing = sessionShellMetadata(metadata.Shell)
			directory = metadata.Directory
		}
	}
	return s.mergeShellTimeline(sessionID, existing, directory)
}

// ShellCommands returns the recent OSC 133 command timeline for one Session,
// ordered from most recent to oldest.
func (s *Service) ShellCommands(sessionID string, limit int) (api.ShellCommandsListResult, error) {
	sessionID = strings.TrimSpace(sessionID)
	if sessionID == "" {
		return api.ShellCommandsListResult{}, fmt.Errorf("session is required")
	}
	if _, ok := s.Session(sessionID); !ok {
		return api.ShellCommandsListResult{}, fmt.Errorf("session not found: %s", sessionID)
	}
	// Refresh command names from Ghostline metadata if available.
	_ = s.sessionShellState(sessionID)

	s.outputMu.Lock()
	outputSession := s.outputs[sessionID]
	s.outputMu.Unlock()
	result := api.ShellCommandsListResult{
		Session:  sessionID,
		Commands: []api.ShellCommandRecord{},
	}
	if outputSession == nil {
		return result, nil
	}
	outputSession.mu.Lock()
	defer outputSession.mu.Unlock()
	t := outputSession.shellTimeline
	if t == nil {
		return result, nil
	}
	if limit <= 0 || limit > shellTimelineMaxRecords+1 {
		limit = shellTimelineMaxRecords + 1
	}
	if t.active != nil {
		result.Commands = append(result.Commands, t.active.toRecord())
	}
	for i := len(t.history) - 1; i >= 0 && len(result.Commands) < limit; i-- {
		result.Commands = append(result.Commands, t.history[i].toRecord())
	}
	return result, nil
}

// ShellCommandOutput returns the sanitized plain-text output captured for a
// specific command ID, or for the most recently completed command (falling back
// to the active command) when commandID is empty.
func (s *Service) ShellCommandOutput(sessionID, commandID string) (api.ShellCommandOutputResult, error) {
	sessionID = strings.TrimSpace(sessionID)
	commandID = strings.TrimSpace(commandID)
	if sessionID == "" {
		return api.ShellCommandOutputResult{}, fmt.Errorf("session is required")
	}
	if _, ok := s.Session(sessionID); !ok {
		return api.ShellCommandOutputResult{}, fmt.Errorf("session not found: %s", sessionID)
	}
	_ = s.sessionShellState(sessionID)

	s.outputMu.Lock()
	outputSession := s.outputs[sessionID]
	s.outputMu.Unlock()
	if outputSession == nil {
		return api.ShellCommandOutputResult{}, fmt.Errorf("no command output recorded for session: %s", sessionID)
	}
	outputSession.mu.Lock()
	defer outputSession.mu.Unlock()
	t := outputSession.shellTimeline
	if t == nil {
		return api.ShellCommandOutputResult{}, fmt.Errorf("no command output recorded for session: %s", sessionID)
	}
	var entry *shellCommandEntry
	if commandID == "" {
		if len(t.history) > 0 {
			entry = t.history[len(t.history)-1]
		} else if t.active != nil {
			entry = t.active
		}
	} else {
		if t.active != nil && t.active.id == commandID {
			entry = t.active
		} else {
			for i := len(t.history) - 1; i >= 0; i-- {
				if t.history[i].id == commandID {
					entry = t.history[i]
					break
				}
			}
		}
	}
	if entry == nil {
		if commandID == "" {
			return api.ShellCommandOutputResult{}, fmt.Errorf("no command output recorded for session: %s", sessionID)
		}
		return api.ShellCommandOutputResult{}, fmt.Errorf("command not found: %s", commandID)
	}
	return api.ShellCommandOutputResult{
		Session: sessionID,
		Record:  entry.toRecord(),
		Output:  sanitizeCommandOutput(entry.rawOutput),
	}, nil
}

func parseOSC133ExitCode(extra string) *int {
	if extra == "" {
		return nil
	}
	first, _, _ := strings.Cut(extra, ";")
	first = strings.TrimSpace(first)
	if first == "" {
		return nil
	}
	code, err := strconv.Atoi(first)
	if err != nil {
		return nil
	}
	return &code
}

func parseOSC133Command(extra string) string {
	extra = strings.TrimSpace(extra)
	if extra == "" {
		return ""
	}
	for _, part := range strings.Split(extra, ";") {
		if value, ok := strings.CutPrefix(part, "cmdline_url="); ok {
			if decoded, err := url.QueryUnescape(value); err == nil {
				return strings.TrimSpace(decoded)
			}
			return strings.TrimSpace(value)
		}
		if value, ok := strings.CutPrefix(part, "cmdline="); ok {
			return strings.TrimSpace(value)
		}
	}
	// If no key=value options are present, treat a plain parameter as the command.
	if !strings.Contains(extra, "=") {
		return extra
	}
	return ""
}

func parseOSC7Directory(raw string) string {
	parsed, err := url.Parse(strings.TrimSpace(raw))
	if err != nil || parsed.Scheme != "file" || parsed.Path == "" {
		return ""
	}
	return parsed.Path
}

func unescapeOSC633(value string) string {
	// VS Code's OSC 633;E escapes semicolons and backslashes as \x3b and \\.
	var b strings.Builder
	b.Grow(len(value))
	for i := 0; i < len(value); i++ {
		if value[i] == '\\' && i+1 < len(value) {
			switch value[i+1] {
			case '\\':
				b.WriteByte('\\')
				i++
				continue
			case 'n':
				b.WriteByte('\n')
				i++
				continue
			case 'x':
				if i+3 < len(value) {
					if v, err := strconv.ParseUint(value[i+2:i+4], 16, 8); err == nil {
						b.WriteByte(byte(v))
						i += 3
						continue
					}
				}
			}
		}
		b.WriteByte(value[i])
	}
	return strings.TrimSpace(b.String())
}

func cleanTypedCommand(raw []byte) string {
	if len(raw) == 0 {
		return ""
	}
	stripped := stripTerminalEscapes(raw)
	var out []byte
	for _, b := range stripped {
		switch b {
		case '\r', '\n':
			continue
		case 0x08, 0x7f:
			if len(out) > 0 {
				out = out[:len(out)-1]
			}
		default:
			if b >= 0x20 || b == '\t' {
				out = append(out, b)
			}
		}
	}
	return strings.TrimSpace(string(out))
}

func sanitizeCommandOutput(raw []byte) string {
	if len(raw) == 0 {
		return ""
	}
	stripped := stripTerminalEscapes(raw)
	// Normalize CRLF to LF and collapse standalone CR overwrites (e.g. spinners).
	normalized := bytes.ReplaceAll(stripped, []byte("\r\n"), []byte("\n"))
	lines := bytes.Split(normalized, []byte("\n"))
	cleaned := make([]string, 0, len(lines))
	for _, line := range lines {
		if idx := bytes.LastIndexByte(line, '\r'); idx >= 0 {
			line = line[idx+1:]
		}
		var buf []byte
		for _, b := range line {
			switch b {
			case 0x08:
				if len(buf) > 0 {
					buf = buf[:len(buf)-1]
				}
			case '\t':
				buf = append(buf, '\t')
			default:
				if b >= 0x20 && b != 0x7f {
					buf = append(buf, b)
				}
			}
		}
		cleaned = append(cleaned, strings.TrimRight(string(buf), " \t"))
	}
	// Trim leading and trailing empty lines.
	start := 0
	for start < len(cleaned) && cleaned[start] == "" {
		start++
	}
	end := len(cleaned)
	for end > start && cleaned[end-1] == "" {
		end--
	}
	return strings.Join(cleaned[start:end], "\n")
}

// stripTerminalEscapes removes ANSI CSI, OSC, DCS/APC/PM/SOS, and short ESC
// sequences while preserving UTF-8 text and line breaks.
func stripTerminalEscapes(raw []byte) []byte {
	out := make([]byte, 0, len(raw))
	for i := 0; i < len(raw); {
		if raw[i] != 0x1b {
			out = append(out, raw[i])
			i++
			continue
		}
		if i+1 >= len(raw) {
			break
		}
		next := raw[i+1]
		switch next {
		case '[':
			// CSI: ESC [ <params 0x30-0x3F>* <intermediates 0x20-0x2F>* <final 0x40-0x7E>
			i += 2
			for i < len(raw) && !(raw[i] >= 0x40 && raw[i] <= 0x7e) {
				i++
			}
			if i < len(raw) {
				i++
			}
		case ']', 'P', 'X', '^', '_':
			// String sequence terminated by BEL or ST (ESC \).
			i += 2
			for i < len(raw) {
				if raw[i] == 0x07 {
					i++
					break
				}
				if raw[i] == 0x1b && i+1 < len(raw) && raw[i+1] == '\\' {
					i += 2
					break
				}
				i++
			}
		case '(', ')', '*', '+':
			// Character set designation: ESC ( <char>
			i += 3
		default:
			// 2-byte ESC sequence.
			i += 2
		}
	}
	return out
}
